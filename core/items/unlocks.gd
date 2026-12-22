class_name Unlocks
extends RefCounted
## Unlockables: titles, cosmetics, auras and access flags. They are not bag items;
## they are recorded on the character ("unlocks") and defined in
## data/items/TSM_Unlockables.json. A few of them also exist as bag items (a Title
## or Cosmetic item): using that item unlocks them.

const KINDS := ["titles", "cosmetics", "auras", "access"]


static func table(kind: String) -> Dictionary:
	return DataRegistry.get_config("unlockables").get(kind, {})


static func exists(kind: String, unlock_id: String) -> bool:
	return table(kind).has(unlock_id)


static func display_name(kind: String, unlock_id: String) -> String:
	return str(table(kind).get(unlock_id, {}).get("name", unlock_id))


## The unlockable a bag item gives: {"kind": "titles", "id": "title_shadow_hunter"}, or {}.
static func for_item(item_id: String) -> Dictionary:
	for kind in KINDS:
		var entries := table(kind)
		for unlock_id in entries:
			if str(entries[unlock_id].get("item_id", "")) == item_id:
				return {"kind": kind, "id": str(unlock_id)}
	return {}


static func default_record() -> Dictionary:
	return {"titles": [], "cosmetics": [], "auras": [], "access": [], "active_title": ""}


## Fills in what an older character record is missing (never removes anything).
static func normalize(raw: Variant) -> Dictionary:
	var record := default_record()
	if raw is Dictionary:
		for kind in KINDS:
			if (raw as Dictionary).get(kind) is Array:
				for entry in raw[kind]:
					if not record[kind].has(str(entry)):
						record[kind].append(str(entry))
		record["active_title"] = str((raw as Dictionary).get("active_title", ""))
	return record


static func is_unlocked(character: Dictionary, kind: String, unlock_id: String) -> bool:
	return (character.get("unlocks", {}).get(kind, []) as Array).has(unlock_id)


## Returns {"ok": true, "unlocks": new record, "new": bool} or a failure.
static func unlock(character: Dictionary, kind: String, unlock_id: String) -> Dictionary:
	if not KINDS.has(kind) or not exists(kind, unlock_id):
		return {"ok": false, "error": "UNKNOWN", "message": "Unknown unlockable."}
	var record := normalize(character.get("unlocks"))
	var is_new := not (record[kind] as Array).has(unlock_id)
	if is_new:
		record[kind].append(unlock_id)
	return {"ok": true, "unlocks": record, "new": is_new}
