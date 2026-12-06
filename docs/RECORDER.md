# Recorder prototype (0.1.1)

Status: source implementation, not yet compiled or tested in Skyrim. The recorder is a development-only DLL, not the eventual player mod.

## Build

Target: Skyrim SE/AE Steam 1.7.104.0, SKSE 2.3.1 and Address Library containing versionlib-1-7-104-0.bin (format 5). The older 3.5.2 Conan dependency does not support this runtime. The recorder rejects other executables until explicitly validated.

Use Windows x64, Visual Studio 2022 with current C++ desktop workload and Windows SDK and PowerShell. The builder reuses the same pinned portable CMake 3.31.6 and Git discovery/MinGit fallback used by Ripple Advanced in the Functions repository. Tools are cached in `%LOCALAPPDATA%\StereoPlacementBuildTools`, so an existing VST tool cache is reused without requiring a system-wide CMake installation. Run `Build Recorder.cmd` from the extracted repository. It checks out CommonLibSSE-NG v10.1.0 from alandtse and its vcpkg baseline, builds using the cached dependencies, and packages the DLL and opt-in marker as `out/SBORecorder-0.1.1.zip` for Vortex. Build output is recorded in timestamped logs in build/. Extract the entire source ZIP to a writable folder before running. Successful builds close automatically; failures pause and display the outer launcher log path. The launcher creates a timestamped startup/status log before starting PowerShell. PowerShell displays build progress live in the console and records it in its own timestamped transcript. A PowerShell startup or parsing failure is visible in the console; the launcher log records the exit code. For failures, supply build/SBORecorder-Launcher-*.log and the matching SBORecorder-Build-*.log if present. No GitHub Actions are required; builds and tests run locally. The initial dependency install is network-dependent. No native build has been verified yet.

The maintained CommonLib dependency is GPL-3.0-or-later with exceptions. SBO project source is now licensed GPL-3.0-or-later. Earlier MIT grants remain valid; the original notice is preserved in LICENSES/MIT-legacy.txt. A combined linked binary must be distributed under applicable GPL terms with corresponding source and notices. Do not publicly release a binary before the combined distribution obligations are satisfied. Local development builds are not releases.

References:
- https://github.com/alandtse/CommonLibSSE-NG/tree/v10.1.0
- https://github.com/alandtse/CommonLibSSE-NG/blob/v10.1.0/EXCEPTIONS.md
- https://skse.silverlock.org/
- https://www.nexusmods.com/skyrimspecialedition/mods/32444

## Baseline procedure (once build is validated)

Create a separate clean Vortex profile. Purge/disable third-party deployment and verify the Data and game-root directories have no loose gameplay/asset overrides or additional injectors. Do not destroy the existing profile or force a game version change. Keep the official files, matching SKSE, Address Library and recorder only. Record the runtime and exact enabled official plugins and frame cap. Verify vanilla game settings; use a normal 60 FPS baseline rather than changing physics behavior for this experiment.

Install the recorder as a separate mod, with the DLL at Data/SKSE/Plugins/SBORecorder.dll. Create an empty Data/SKSE/Plugins/SBORecorder/record.enable file to arm it. Start Skyrim through SKSE, choose New Game (do not use a save or console skip), play the normal opening through character creation and the escape into the keep. Hold F10 briefly once safely inside the keep; quit normally. The recorder does not modify quest state or movement. It starts on SKSE's new-game message and records one run per process. It stops on F10, loading a save, 15 minutes or the row limit. F10 is a development stop key, not a player feature.

Locate the SBORecorder timestamped directory inside the SKSE log directory (typically Documents/My Games/Skyrim Special Edition/SKSE). Supply all four files as a ZIP, plus SKSE log and enabled plugins list. Remove the opt-in marker or disable the recorder after the run. If the opening breaks, stop and report what happened rather than repeating blindly.

Expected outcome: a successful vanilla opening, explicit completion marker, reference and root trajectories, MQ101 stage transitions, scene IDs, furniture/mount associations and timing diagnostics. The decision this informs is whether we can identify both carts/horses and seated actors from these observations or need narrower follow-up instrumentation. No repeat run until the first capture has been examined.

## Capture format

- metadata.txt: schema, runtime, interval, radius, time basis, stop reason and counters.
- frames.csv: one row per attempted main-thread sample, monotonic elapsed microseconds, observed quest stage, player readiness, emitted row count and sampling cost.
- references.csv: per-run catalog, runtime reference/base IDs, originating file and local IDs when available, base editor ID/name and actor flag. Dynamic identities are run-local. Supply the load-order list separately.
- samples.csv: nearby loaded references, cell/worldspace, current scene, occupied furniture and mount IDs where exposed, animation-driven state, engine position and angles, root world translation, row-major rotation matrix and scale. Zero IDs mean no observed association, not proof of absence. Angles are raw engine radians; verify conventions during analysis.

A timer requests main-thread tasks at 20 Hz (provisional); no task backlog is allowed. Actual intervals and sampling cost are measured. The scan includes all loaded nearby references, not just actors, so unknown cart objects are not excluded by a hardcoded type filter. The player is sampled explicitly. Radius tests use both reference and root positions. Static background references are intentionally included for discovery; disk volume and overhead are experimental limits. There is no bone pose capture.

Current limitations: sampled scene IDs and quest stages are observations, not exact event hooks. Animation events, cart rigid-body and child-node transforms, attachment marker indices, explicit loading/pause markers and automatic load-order capture are not implemented. The root transform may not reflect individual physics bodies. The first game-side run must confirm that the new-game message precedes the required motion, the selected radius captures both carts, and sampling overhead is acceptable. F10 completion is necessary for the analyzer to mark a capture complete. No compatibility claim yet.

## Analyze

```powershell
python tools/analyze.py "path/to/capture" > report.json
python -m unittest discover -s tests
```

The analyzer checks schema, time ordering, per-frame counts, reference identity, finite transforms and completion; it reports timing and movement rankings to help identify tracks. It cannot establish visual fidelity or exact attachment semantics. Do not convert these raw captures to a playback profile until the baseline is reviewed.
