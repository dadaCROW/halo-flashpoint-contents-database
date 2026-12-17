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

## Full lists (phase 2)

Test list: `test_lists/odst_test_for_tts.txt`. It has 5 models, Special Orders, a Command Upgrade, Fireteam Upgrades, an Extra Weapon and Extra Items.

- **Up to 9 trays per player.** Slots 1-4 are the original four CTI chip spots. Slots 5-6 are a new row under them. Slots 7-9 are a third column, filled top to bottom. Spacing matches the original four: 11.01 between columns and 5.8 between rows. Column 3 is always on the side toward the middle of the table. On Red and Pink that is the player's left, because the dice tray sits on their right. Set this in `HF_LB_GRID` / `HF_LB_FILL`.
- **Clear-space check.** Before an extra tray spawns, the builder checks the tray's footprint (`HF_LB_TRAY_SIZE`). If anything is sitting there, nothing is built and the player is told what to move. Clear My Trays turns slots 1-4 back into chips and removes trays 5-9.
- **Fireteam Upgrades = Det Upgrades.** These lines match DetUpgrades and spawn in the player's Det Upgrade zones (max 3). Their `det=` tag sets the detachment. When a list has Fireteam Upgrades, each model card spawns with its `detpts` value for that detachment.
- **Command Upgrades** match the colour's Command bag by name. The note in the app's brackets is compared with the bag card's description, for example "Extra Command Die (a single round…)" matches "Extra Command Die (1-time Use)".
- **Extra Weapons / Extra Items** (including "x 2") spawn in a row just above the top row of trays (`HF_LB_LOOSE_GAP`). The player moves each one onto the right model.
- **More than 9 models:** the first 9 load. A warning names the rest and tells the player to take CTI chips from the Cortana Tactical Imprint Dispenser and add those models by hand.
- **Clear My Trays** also empties the paste box. The Notebook tab is left alone.
