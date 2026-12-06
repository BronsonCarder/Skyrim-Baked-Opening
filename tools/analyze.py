"""Validate recorder CSV structure; report observed tracks and timing, not playback fidelity."""
import argparse
import csv
import json
import math
from collections import Counter, defaultdict
from pathlib import Path
from statistics import median

NUMERIC = ["ref_x", "ref_y", "ref_z", "angle_x", "angle_y", "angle_z",
           "root_x", "root_y", "root_z", "r00", "r01", "r02", "r10",
           "r11", "r12", "r20", "r21", "r22", "scale"]


def read_rows(path):
    with path.open(encoding="utf-8", newline="") as stream:
        yield from csv.DictReader(stream)


def analyze(path):
    path = Path(path)
    errors = []
    metadata = dict(line.split("=", 1) for line in
                    (path / "metadata.txt").read_text().splitlines() if "=" in line)
    if metadata.get("schema") != "1":
        raise ValueError("unsupported schema")
    frames = {}
    previous = -1
    intervals, costs, stages = [], [], []
    last_stage = None
    for row in read_rows(path / "frames.csv"):
        i, t = int(row["frame"]), int(row["elapsed_us"])
        if i != len(frames) or t <= previous:
            errors.append(f"invalid frame/time: {i}")
        if previous >= 0:
            intervals.append((t - previous) / 1000)
        previous = t
        frames[i] = (t, int(row["row_count"]))
        costs.append(int(row["sample_cost_us"]) / 1000)
        stage = int(row["mq101_stage"])
        if stage != last_stage:
            stages.append({"frame": i, "stage": stage, "elapsed_us": t})
            last_stage = stage
    refs = {int(row["ref_id"]): row for row in read_rows(path / "references.csv")}
    counts, tracks = Counter(), defaultdict(lambda: {"samples": 0, "distance": 0.0})
    previous_pos, seen = {}, set()
    current_frame = -1
    for row in read_rows(path / "samples.csv"):
        i, ref = int(row["frame"]), int(row["ref_id"])
        if i != current_frame:
            if i < current_frame:
                errors.append(f"out of order sample: {i}")
            current_frame = i
            seen.clear()
        if ref in seen or ref not in refs or i not in frames:
            errors.append(f"invalid sample identity: {i}/{ref}")
        seen.add(ref)
        counts[i] += 1
        values = [float(row[k]) for k in NUMERIC]
        if not all(map(math.isfinite, values)):
            errors.append(f"nonfinite transform: {i}/{ref}")
            continue
        pos = tuple(float(row[k]) for k in ("root_x", "root_y", "root_z"))
        # Do not sum across unloaded gaps or coordinate-space transitions.
        space = (row["worldspace_id"], row["cell_id"] if row["worldspace_id"] == "0" else "")
        old = previous_pos.get(ref)
        track = tracks[ref]
        track["samples"] += 1
        if old and old[0] == i - 1 and old[1] == space:
            track["distance"] += math.dist(old[2], pos)
        previous_pos[ref] = (i, space, pos)
    for i, (_, expected) in frames.items():
        if counts[i] != expected:
            errors.append(f"row count mismatch: {i}")
    if not frames or not tracks:
        errors.append("empty capture")
    if metadata.get("end_reason") != "manual_stop":
        errors.append("capture not explicitly completed (see metadata)")
    if metadata.get("frames") != str(len(frames)) or metadata.get("rows") != str(sum(counts.values())):
        errors.append("footer count mismatch")
    ranked = sorted(
        ({"ref_id": ref, "editor_id": refs.get(ref, {}).get("editor_id", ""),
          "name": refs.get(ref, {}).get("name", ""), **track} for ref, track in tracks.items()),
        key=lambda x: x["distance"], reverse=True)
    return {"valid": not errors, "errors": errors[:100], "error_count": len(errors),
            "frames": len(frames), "references": len(refs),
            "median_interval_ms": median(intervals) if intervals else None,
            "max_interval_ms": max(intervals, default=None),
            "median_sample_cost_ms": median(costs) if costs else None,
            "max_sample_cost_ms": max(costs, default=None),
            "stage_changes": stages, "moving_tracks": ranked[:50]}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture", type=Path)
    args = parser.parse_args()
    try:
        result = analyze(args.capture)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        result = {"valid": False, "errors": [str(exc)]}
    print(json.dumps(result, indent=2, allow_nan=False))
    raise SystemExit(0 if result["valid"] else 1)
