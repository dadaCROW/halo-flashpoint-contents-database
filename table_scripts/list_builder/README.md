# List Builder (test build)

Paste an export from the official Halo Flashpoint list builder into the mod and it builds the team.

Phase 1: models (one per Character Tray) and Special Orders (up to 3).
Weapon lines under each model pick the right ModelCard variant, for example
`SPARTAN MK VII` + `MA40 Assault Rifle` gives `Spartan MK VII (MA40 Assault Rifle)`.
Extra Weapons and Extra Items are read but not spawned yet.

- `global_list_builder.lua`: goes in the Global script, above the LOAD section. `createGlobalUI()` appends `hfLBPanelsXml()`.
- `character_tray_hooks.lua`: appended to the end of every Character Tray script.

The test save's Contents Database loads from this branch (`list-builder-test`). The entries are identical to `main`.
