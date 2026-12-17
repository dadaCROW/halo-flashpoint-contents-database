# List Builder (test build)

Paste an export from the official Halo Flashpoint list builder into the mod and it builds the team.

Phase 1: models (one per Character Tray) and Special Orders (up to 3).
Weapon lines under each model pick the right ModelCard variant, for example
`SPARTAN MK VII` + `MA40 Assault Rifle` gives `Spartan MK VII (MA40 Assault Rifle)`.
Extra Weapons and Extra Items are read but not spawned yet.

- `global_list_builder.lua`: goes in the Global script, above the LOAD section. `createGlobalUI()` appends `hfLBPanelsXml()`.
- `character_tray_hooks.lua`: appended to the end of every Character Tray script.

The test save's Contents Database loads from this branch (`list-builder-test`). The entries are identical to `main`.

## Corner buttons and CTI chips (phase 1b)

- Each corner has a LIST BUILDER button just below its "Point Team" total. The button sits on the invisible points display objects (Blue 64a0f8, Red b1c8bd, Green 691fbb, Pink cae9f3) and only opens for that seat's colour.
- The table starts with 4 Cortana (CTI) chips per corner and no pre-placed Character Trays.
- Build Team turns exactly as many chips as the list has models into Character Trays (spawned from each chip's embedded tray JSON), then loads one model per tray and puts the Special Orders on the first tray. Unused chips stay as chips.
- Clear My Trays empties each tray, removes it, and puts a fresh CTI chip back from the infinite CTI bag (623776).
- `cti_chip_tail.lua`: the CTI chip script after the embedded tray JSON. It adds `hfLBGetTrayJSON()` and makes a hand-clicked chip spawn its tray facing the same way as the chip.
- Slot positions, the fill order and the button offset are set at the top of `global_list_builder.lua` (`HF_LB_SLOTS`, `HF_LB_CORNERS`, `HF_LB_BTN_OFFSET`).
