#include <RE/Skyrim.h>
#include <SKSE/SKSE.h>
#include <Windows.h>
#include <atomic>
#include <chrono>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <iomanip>
#include <limits>
#include <locale>
#include <sstream>
#include <string>
#include <thread>
#include <unordered_set>

namespace {
using Clock = std::chrono::steady_clock;
using namespace std::chrono_literals;
namespace fs = std::filesystem;
constexpr auto interval = 50ms;
constexpr auto maxDuration = 15min;
constexpr float radius = 3500.0f;
constexpr std::uint64_t maxRows = 2000000;
constexpr RE::FormID mq101 = 0x0003372B;
const fs::path optIn = "Data/SKSE/Plugins/SBORecorder/record.enable";
std::atomic_bool active{false}, pending{false};
bool used = false;
Clock::time_point started;
std::ofstream samples, frames, refs, meta;
std::unordered_set<RE::FormID> catalogued;
std::uint64_t frame = 0, rows = 0;
std::string runtime;
std::jthread worker; // declared last: joined before other static state is destroyed

template<class T> RE::FormID id(const T* f) { return f ? f->GetFormID() : 0; }
std::string csv(const char* value) {
    std::string out = "\"";
    if (value) for (const char* p = value; *p; ++p) {
        if (*p == '"') out += '"';
        if (*p == '\r' || *p == '\n') out += ' '; else out += *p;
    }
    return out + '"';
}
void identity(std::ostream& out, const RE::TESForm* f) {
    const auto* file = f && !f->IsDynamicForm() ? f->GetFile(0) : nullptr;
    out << id(f) << ',' << csv(file ? file->fileName : "") << ',';
    if (file) out << f->GetLocalFormID();
}
void point(std::ostream& out, const RE::NiPoint3& p) {
    out << p.x << ',' << p.y << ',' << p.z;
}
bool withinRadius(const RE::NiPoint3& a, const RE::NiPoint3& b) {
    const auto dx=a.x-b.x, dy=a.y-b.y, dz=a.z-b.z;
    return dx*dx+dy*dy+dz*dz <= radius*radius;
}
void finish(const char* reason) {
    active.store(false);
    if (worker.joinable()) worker.request_stop();
    if (meta.is_open()) {
        meta << "end_reason=" << reason << "\nframes=" << frame << "\nrows=" << rows << '\n';
        meta.flush();
    }
    samples.close(); frames.close(); refs.close(); meta.close();
}
void sample() {
    if (!active.load()) return;
    const auto begin = Clock::now();
    const auto elapsed = std::chrono::duration_cast<std::chrono::microseconds>(begin-started).count();
    if (begin-started >= maxDuration || rows >= maxRows ||
        (GetAsyncKeyState(VK_F10) & 0x8000)) {
        finish(begin-started >= maxDuration ? "timeout" : rows >= maxRows ? "row_limit" : "manual_stop");
        return;
    }
    auto* player = RE::PlayerCharacter::GetSingleton();
    auto* tes = RE::TES::GetSingleton();
    auto* quest = RE::TESForm::LookupByID<RE::TESQuest>(mq101);
    const int stage = quest ? static_cast<int>(quest->GetCurrentStageID()) : -1;
    const bool ready = player && tes && player->GetParentCell() && player->Get3D();
    const auto firstRow = rows;
    std::unordered_set<RE::FormID> seen;
    if (ready) {
        const auto origin = player->Get3D()->world.translate;
        std::ostringstream batch;
        batch.imbue(std::locale::classic());
        batch << std::setprecision(std::numeric_limits<float>::max_digits10);
        auto record = [&](RE::TESObjectREFR* ref) {
            if (!ref || rows >= maxRows || ref->IsDeleted() || ref->IsDisabled()) return;
            const auto* node = ref->Get3D();
            if (!node || (ref != player && !withinRadius(ref->GetPosition(), origin) &&
                !withinRadius(node->world.translate, origin))) return;
            if (!seen.insert(id(ref)).second) return;
            auto* base = ref->GetBaseObject();
            auto* actor = ref->As<RE::Actor>();
            if (catalogued.insert(id(ref)).second) {
                identity(refs, ref); refs << ','; identity(refs, base);
                refs << ',' << (base ? static_cast<int>(base->GetFormType()) : -1)
                     << ',' << csv(base ? base->GetFormEditorID() : "")
                     << ',' << csv(base ? base->GetName() : "") << ',' << (actor ? 1 : 0) << '\n';
            }
            RE::FormID furniture = 0, mount = 0;
            int animationDriven = -1;
            if (actor) {
                auto seat = actor->GetOccupiedFurniture().get();
                furniture = id(seat.get());
                RE::NiPointer<RE::Actor> horse;
                if (actor->GetMount(horse)) mount = id(horse.get());
                animationDriven = actor->IsAnimationDriven() ? 1 : 0;
            }
            batch << frame << ',' << id(ref) << ',' << id(ref->GetParentCell()) << ','
                  << id(ref->GetWorldspace()) << ',' << id(actor ? actor->GetCurrentScene() : nullptr) << ','
                  << furniture << ',' << mount << ',' << animationDriven << ',';
            point(batch, ref->GetPosition()); batch << ',';
            point(batch, ref->GetAngle()); batch << ',';
            const auto& world = node->world;
            point(batch, world.translate);
            for (const auto& row : world.rotate.entry)
                for (float element : row) batch << ',' << element;
            batch << ',' << world.scale << '\n';
            ++rows;
        };
        record(player); // player may not appear in cell enumeration
        tes->ForEachReference([&](RE::TESObjectREFR* ref) {
            record(ref);
            return RE::BSContainer::ForEachResult::kContinue;
        });
        samples << batch.str();
    }
    const auto cost = std::chrono::duration_cast<std::chrono::microseconds>(Clock::now()-begin).count();
    frames << frame++ << ',' << elapsed << ',' << stage << ',' << (ready ? 1 : 0)
           << ',' << rows-firstRow << ',' << cost << '\n';
    if (frame % 20 == 0) { samples.flush(); frames.flush(); refs.flush(); }
    if (!samples || !frames || !refs) finish("io_error");
}
void start() {
    if (used || !fs::exists(optIn)) return;
    used = true;
    auto root = SKSE::log::log_directory();
    if (!root) return;
    auto path = *root / "SBORecorder" / std::to_string(
        std::chrono::system_clock::now().time_since_epoch().count());
    fs::create_directories(path);
    samples.open(path/"samples.csv"); frames.open(path/"frames.csv");
    refs.open(path/"references.csv"); meta.open(path/"metadata.txt");
    if (!samples || !frames || !refs || !meta) { finish("open_error"); return; }
    samples << "frame,ref_id,cell_id,worldspace_id,scene_id,furniture_id,mount_id,animation_driven,"
               "ref_x,ref_y,ref_z,angle_x,angle_y,angle_z,root_x,root_y,root_z,"
               "r00,r01,r02,r10,r11,r12,r20,r21,r22,scale\n";
    frames << "frame,elapsed_us,mq101_stage,player_ready,row_count,sample_cost_us\n";
    refs << "ref_id,source,local_id,base_id,base_source,base_local_id,base_type,editor_id,name,is_actor\n";
    meta << "schema=1\nrecorder=0.1.1\nruntime=" << runtime
         << "\nrequested_interval_ms=50\nradius_units=3500\nmax_rows=2000000\n"
            "clock=steady_clock_wall_time\nangles=engine_radians\n"
            "root_rotation=row_major_matrix\nstart_event=SKSE_kNewGame\n";
    meta.flush();
    started = Clock::now();
    active.store(true);
    // Only enqueue work from the timer thread; never touch game objects off the game thread.
    worker = std::jthread([](std::stop_token stop) {
        while (!stop.stop_requested() && active.load()) {
            if (!pending.exchange(true)) {
                SKSE::GetTaskInterface()->AddTask([] {
                    try { sample(); } catch (...) { finish("sample_exception"); }
                    pending.store(false);
                });
            }
            std::this_thread::sleep_for(interval);
        }
    });
}
void message(SKSE::MessagingInterface::Message* msg) {
    try {
        if (msg->type == SKSE::MessagingInterface::kNewGame) start();
        else if (msg->type == SKSE::MessagingInterface::kPreLoadGame && active.load())
            finish("load_game");
    } catch (...) { finish("message_exception"); }
}
}

SKSEPluginLoad(const SKSE::LoadInterface* skse) {
    if (skse->RuntimeVersion() != REL::Version{1, 7, 104, 0}) return false;
    SKSE::Init(skse);
    runtime = skse->RuntimeVersion().string();
    return SKSE::GetMessagingInterface()->RegisterListener(message);
}
