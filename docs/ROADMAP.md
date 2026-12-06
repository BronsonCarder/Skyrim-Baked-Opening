# Development roadmap

Status: planning. Phases are ordered by dependency; advance after the preceding exit criteria are met. The initial release is a faithful vanilla opening stability mod, not an alternate-start or cinematic editor.

| Phase | Work | Exit criteria |
| --- | --- | --- |
| 1. Recorder | Build a minimal SKSE recording utility, capture and inspect successful vanilla opening runs. | Reproducible recorder build; usable timestamped transforms, reference identities and observable milestones; documented capture procedure and overhead; no evidence of recorder interference. |
| 2. Cart and horse playback | Convert the baseline into deterministic trajectories; prototype playback for the carts and horses. | Automated path/interpolation checks; in-game playback follows the reference path without reliance on live cart towing or horse navigation for controlled motion; no unacceptable visual drift. |
| 3. Actor positioning | Preserve seating, mounted relationships, dismounts and scripted actor movement while retaining native animation. | Verified attachment, root-motion and handoff behavior; camera and player interaction remain intact. |
| 4. Scene synchronization | Integrate movement completion and event boundaries with native quest and scene logic; expose editable timing. | Vanilla progression and character creation work; timing edits can be exercised without skipping required events; malformed data is rejected safely. |
| 5. Remaining opening | Audit post-cart noninteractive choreography; extend controlled movement only where justified. | Execution/dragon entrance and transitions are validated as applicable; no unnecessary changes to interactive escape or later gameplay. |
| 6. Release validation | Test vanilla fidelity, stability, lifecycle, compatibility and package/build reproducibility. | Documented in-game and automated evidence, including Helgen Reborn and representative dialogue/animation/appearance mods; known limits published; install-and-play package. |
| 7. Modder's toolkit | Productize the recorder and conversion/validation tools; document timing and choreography format. | An author can make and validate a modified timing/path data file without recompiling the runtime. |

## Phase 1 — immediate work

1. Identify the target Skyrim SE/AE runtime, SKSE and build toolchain; inspect available engine interfaces and the MQ101 scene/reference structure before selecting capture hooks.
2. Scaffold the native plugin, logging, reproducible build and versioned capture format. Keep the recorder observational and opt-in; no gameplay record edits or playback code in this milestone.
3. Track carts, horses and relevant actors with stable identities, world transforms and timestamps; record parent/attachment state, quest stages and scene events wherever reliable. Flag unavailable information rather than invent it.
4. Add a capture analyzer and automated tests for monotonic time, valid numeric transforms, reference identity, missing samples, coordinate conversions, start/end markers and obvious discontinuities. Measure recorder overhead and dropped samples.
5. Prepare a narrowly defined baseline test on a known clean installation. Start a new game, follow vanilla through the agreed opening boundary, then supply the recording, metadata and log. Expected result: normal opening and analyzable capture; decision: whether the data is sufficient for cart playback and which additional instrumentation is needed. Additional reference runs only where needed to establish variability or address a specific gap.
6. Review the baseline before designing playback. Document measured timings, attachment behavior, path topology, event dependencies and any unknowns; revise subsequent phases if the evidence warrants it.

## Deferred

General-purpose cinematic sequencing, full GUI timeline editing, user-selectable profiles, broad opening quest rewrites and compatibility promises without test evidence.
