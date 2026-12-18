# Expansion update notes

What this update added, where it lives, and what it does NOT do yet.

## New data folders (inside res://data/, nothing existing was moved)
- data/rebirth/ - TSM_Rebirth_Rules.json (ranks, titles, trials, materials, rewards, recommended builds)
- data/elements/ - TSM_Element_Additions.json (7 new elements + Moon alias; the original element file is not edited)
- data/items/ - TSM_Extra_Items.json (52 new items), TSM_Item_Extra_Additions.json, TSM_Item_Categories.json, TSM_Rarity.json, TSM_Unlockables.json
- data/enemies/ - TSM_Enemy_Additions.json (33 new enemies), TSM_Enemy_Balance.json, TSM_Difficulty_Classes.json
- data/skills/ - TSM_Shadow_Vision.json
- data/party/ - TSM_Party_Rules.json
- data/enhancement/, data/crafting/, data/gathering/ - data structures only (those systems are not built)

IMPORTANT for the Android export: the export filter must include the new sub-folders, for example `data/*, data/*/*, config/*.cfg`. A filter of only `data/*.json` will leave the new data out of the APK.

## How the new data is loaded
DataRegistry datasets accept `extra_paths`: extra files only ADD rows (a duplicate id is reported and the original kept). Items and enemies use it, so the original master item sheet and enemy sheet are untouched.

## Changed existing files (all small and additive)
autoload/data_registry.gd, autoload/event_bus.gd, autoload/session.gd, core/combat/damage_calculator.gd (skills of any chart element count; formula unchanged), core/combat/elemental_system.gd, core/items/item_db.gd (rarity check), core/items/inventory_view.gd (new tabs), core/loot/exp_rules.gd (party size), core/skills/skill_caster.gd (rebirth points in skill attributes), core/skills/skill_book.gd (skill points and special/ultimate unlocks survive a Rebirth), core/stats/character_stats.gd (rebirth points added once), entities/enemies/enemy.gd, entities/player/player_controller.gd, ui/hud/combat_hud.gd, ui/theme/tsm_theme.gd, ui/windows/character_window.gd, ui/windows/inventory_window.gd, data/TSM_Stat_Rules.json and data/TSM_Class_Data.json (the approved HP/MP/SP formulas), data/TSM_Shop_Rules.json (Rebirth Keeper), docs/firestore.rules (MUST be published again).

## Player resource formulas (approved)
HP = VIT x 20, MP = INT x 15 + WIS x 5, SP = 125 + DEX x 5 + WIS x 2, using total effective attributes. The class bar minimum of 100 is a separate game value.

## Not built (data or interface only)
Enhancement +30, crafting, gathering, tokens spending, revival scrolls, quest items; dungeon/boss access gates recorded by Rebirth rewards; live multiplayer parties (the party rules run locally and in tests; they need the online backend); server-side validation beyond the database rules.
