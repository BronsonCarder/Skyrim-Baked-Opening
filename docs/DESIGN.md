# Project design

Status: proposed architecture; no runtime or compatibility claims have been validated yet.

## Purpose

Skyrim Baked Opening (SBO) aims to preserve the original opening of Skyrim while removing avoidable dependence on live physics, pathfinding and movement timing. The initial motivation is compatibility with Helgen Reborn, but the solution should address the underlying fragility rather than require a separate navmesh patch for every conflicting mod.

"Baked" means recorded choreography: positions, orientations, trajectories, attachments and timing. It does not mean prerecorded video, baked skeletal animations or bundled replacement game assets.

## Requirements

- Preserve the vanilla opening by default, including dialogue, camera freedom where vanilla permits it, character creation and quest progression.
- Control only the movement and attachment that must be deterministic. Leave animation selection, facial animation, speech, lip sync, NPC appearance, equipment and asset rendering to the game and installed mods.
- Preserve the player's agency and return control to normal gameplay at appropriate boundaries.
- Support edited choreography and timing for mod authors without requiring them to rebuild the runtime. Do not force dialogue expansions to use the original timing.
- Ship one normal, install-and-play mod containing the runtime and default choreography. No MCM, profile selection or mandatory end-user configuration.
- Keep changes to quest records, scripts, navmeshes, meshes and native engine hooks as narrow as evidence permits.
- Publish source, build instructions, data format and test evidence as they become available. Separate observed results from hypotheses.

## Proposed implementation

### Recorder first

An observational SKSE development utility captures a successful, controlled vanilla reference run. It should not drive or correct gameplay. Measure reference transforms of carts, horses, drivers, passengers, player and other relevant scripted actors; capture relationships and state transitions where observable. Record a monotonic relative timestamp, relevant frame timing, reference identifiers, coordinate space, quest/scene milestones, attachment or furniture changes and animation state/events when available for diagnosis. Do not record bone poses as playback requirements, audio or visual assets.

Keep raw recordings separate from cleaned playback data. Retain run metadata (game runtime, recorder version, load order, baseline conditions), missing samples and diagnostics. Use stable form identity rather than assuming load-order-dependent runtime FormIDs are portable. Include explicit versioning and units; determine the sampling cadence from measured motion and capture overhead.

### Playback

Proposed runtime is an SKSE plugin plus data files, packaged together for users. The recorder informs the actual hook strategy. Investigate keyframed/non-dynamic cart movement, externally driven horse/actor transforms, and parent-relative positioning of seated or mounted actors. Preserve native animations and isolate any root-motion suppression to externally controlled movement. Verify attachment and physics behavior before choosing specific engine APIs.

Keep spatial paths and timing logically separate. Store editable named segments, event markers and attachment transitions. Default timing should reproduce the reference run. Native dialogue and quest events should remain authoritative unless a measured movement dependency requires a targeted replacement. Mod authors may deliberately retime segments, holds and events, with explicit synchronization conditions where needed; do not silently advance quest stages or truncate speech to enforce a clock.

Use interpolation and validation to reject malformed data; avoid teleporting actors every frame without investigating engine-side effects. Establish safe ownership and release of controlled references, including interruptions, unexpected state, loading and handoff to vanilla gameplay. Failures should be logged; recovery must be tested, not assumed.

### Compatibility boundaries

Asset independence is a goal, not immunity to arbitrary changes. A radically different cart mesh, seat layout, terrain or physical obstruction may still introduce visual clipping or require an adjusted path. Dialogue and animation mods should remain supported where their quest and animation semantics are compatible. Opening quest rewrites may require integration or be incompatible. Helgen Reborn is the first explicit compatibility target; do not claim its navmesh restoration is unnecessary until verified.

### Modder's toolkit

Eventually package the recorder, data conversion/validation utilities and documentation separately for authors. Use human-readable versioned choreography data (JSON is the initial preference, not a frozen schema). Standard mod-manager file overrides should suffice for distributing modified choreography. A graphical timeline editor, custom profile manager and general-purpose cinematic engine are out of initial scope.

## Verification policy

Prefer automated checks for transforms, interpolation, event order, valid attachments, timing edits, reference resolution and invalid data. Keep automated tests independent of the game where possible. Native engine integration and visual fidelity need targeted in-game tests. Each requested manual run should specify setup, procedure, expected behavior, output artifacts and the decision informed. Avoid redundant runs or revalidating established game functionality without a concrete project-side risk.

No specific Skyrim runtime version, hook library, data schema or numerical acceptance thresholds are locked yet. Establish these during recorder implementation and baseline analysis. No Bethesda assets should be redistributed without appropriate permission.
