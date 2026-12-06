# Skyrim Baked Opening

*You're finally awake. And absolutely baked.*

Bakes the position and trajectory of Skyrim's opening sequence to make it more stable, while preserving the original experience.

The project aims to replace fragile live movement and physical attachments with recorded choreography, leaving dialogue, skeletal animations, character appearances and other installed assets under the game's control wherever possible. The initial compatibility target is Helgen Reborn.

## Project status

Early development — recorder prototype implemented; Windows build and in-game validation pending. Playback implementation will be informed by a measured vanilla reference run. There is no playable release or verified compatibility claim yet.

## Goals

- Preserve the vanilla opening, rather than provide an alternate start.
- Reduce dependency on live physics and navigation during controlled cinematic movement.
- Preserve native dialogue, animation and player interaction.
- Allow mod authors to alter timing and choreography.
- Deliver one install-and-play mod, with a separate optional modder's toolkit.
- Publish source, reproducible build instructions and verification results as development progresses.

## Documentation

- [Project design](docs/DESIGN.md) — scope, architecture, compatibility limits and verification policy.
- [Recorder build and capture instructions](docs/RECORDER.md)
- [Development roadmap](docs/ROADMAP.md) — milestones and recorder-first acceptance criteria.

## License

Copyright (c) 2026 Bronson Carder. Project source is licensed under the GNU General Public License, version 3 or (at your option) any later version (GPL-3.0-or-later). See [LICENSE](LICENSE). Earlier MIT-licensed revisions remain available under their original terms; their notice is preserved in [LICENSES/MIT-legacy.txt](LICENSES/MIT-legacy.txt). Third-party dependencies retain their own licenses.
