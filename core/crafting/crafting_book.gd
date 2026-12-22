class_name CraftingBook
extends RefCounted
## Crafting as pure logic: recipes (data/crafting/TSM_Crafting_Recipes.json), what a
## character knows, the crafting level, and one crafting transaction. A craft is worked
## out completely first (materials, gold, the new item, XP) and returned as ONE set of
## changed fields; nothing changes until the caller saves them all together, and an
## invalid craft changes nothing.
##
## Saved on the character as "crafting": {"xp", "recipes" (learned from recipe items),
## "counts" (how many of each recipe were made)}. The crafting level is worked out from
## the XP, never stored, and it is kept through Rebirth.

const MESSAGES := {
	"UNKNOWN_RECIPE": "That recipe does not exist.",
	"LOCKED": "You have not learned that recipe.",
	"LEVEL_TOO_LOW": "Your crafting level is too low.",
	"MATERIALS_MISSING": "You do not have all the materials.",
	"NOT_ENOUGH_GOLD": "You do not have enough gold.",
	"INVENTORY_FULL": "Your bag is full.",
	"BAD_QUANTITY": "That quantity is not allowed.",
	"ALREADY_KNOWN": "You already know that recipe.",
	"NOT_A_RECIPE": "That does not teach a recipe.",
}


static func rules() -> Dictionary:
	return DataRegistry.get_config("crafting_recipes")


static func recipes() -> Array:
	return rules().get("recipes", [])


static func categories() -> Array:
	return rules().get("categories", [])


static func recipe(recipe_id: String) -> Dictionary:
	for entry in recipes():
		if str(entry["id"]) == recipe_id:
			return entry
	return {}


static func max_level() -> int:
	return int(rules().get("max_level", 10))


static func batch_max() -> int:
	return int(rules().get("batch_max", 10))


static func _fail(code: String) -> Dictionary:
	return {"ok": false, "error": code, "message": str(MESSAGES.get(code, "That did not work."))}


# ---------- what a character has done ----------

static func normalize_record(raw: Variant) -> Dictionary:
	var result := {"xp": 0, "recipes": [], "counts": {}}
	if raw is Dictionary:
		result["xp"] = maxi(0, int((raw as Dictionary).get("xp", 0)))
		for entry in (raw as Dictionary).get("recipes", []) if (raw as Dictionary).get("recipes") is Array else []:
			if recipe(str(entry)).size() > 0 and not (result["recipes"] as Array).has(str(entry)):
				result["recipes"].append(str(entry))
		var counts: Variant = (raw as Dictionary).get("counts")
		if counts is Dictionary:
			for key in counts:
				if recipe(str(key)).size() > 0:
					result["counts"][str(key)] = maxi(0, int(counts[key]))
	return result


static func record(character: Dictionary) -> Dictionary:
	return normalize_record(character.get("crafting"))


## The crafting level for an amount of XP (1 to 10).
static func level_for_xp(xp: int) -> int:
	var table: Array = rules().get("level_xp", [0])
	var level := 1
	for index in table.size():
		if xp >= int(table[index]):
			level = index + 1
	return mini(level, max_level())


static func level_of(character: Dictionary) -> int:
	return level_for_xp(int(record(character)["xp"]))


## XP needed to reach the next level, or -1 at the maximum.
static func xp_for_next_level(level: int) -> int:
	var table: Array = rules().get("level_xp", [0])
	return int(table[level]) if level < mini(table.size(), max_level()) else -1


# ---------- unlocking ----------

## The recipe a recipe item (a "Recipe: ..." scroll) teaches, or "".
static func recipe_for_item(item_id: String) -> String:
	for entry in recipes():
		var unlock: Dictionary = entry.get("unlock", {})
		if str(unlock.get("type", "")) == "recipe_item" and str(unlock.get("item", "")) == item_id:
			return str(entry["id"])
	return ""


static func is_known(character: Dictionary, entry: Dictionary) -> bool:
	var unlock: Dictionary = entry.get("unlock", {"type": "default"})
	match str(unlock.get("type", "default")):
		"recipe_item":
			return (record(character)["recipes"] as Array).has(str(entry["id"]))
		"rebirth":
			return int(character.get("rebirth", 0)) >= int(unlock.get("rank", 1))
	return true


## Why a recipe is locked, or "" when it is known.
static func lock_text(character: Dictionary, entry: Dictionary) -> String:
	if is_known(character, entry):
		return ""
	var unlock: Dictionary = entry.get("unlock", {})
	match str(unlock.get("type", "")):
		"recipe_item":
			return "Learn it from %s" % ItemDB.display_name(str(unlock.get("item", "")))
		"rebirth":
			return "Reach Rebirth %d" % int(unlock.get("rank", 1))
	return "Locked"


## Learns the recipe a recipe item teaches. Returns {"ok", "fields", "recipe_id"} or a failure.
static func learn(character: Dictionary, item_id: String) -> Dictionary:
	var recipe_id := recipe_for_item(item_id)
	if recipe_id == "":
		return _fail("NOT_A_RECIPE")
	if is_known(character, recipe(recipe_id)):
		return _fail("ALREADY_KNOWN")
	var removed := Inventory.remove(character.get("inventory", []), item_id, 1)
	if not removed["ok"]:
		return removed
	var saved := record(character)
	saved["recipes"].append(recipe_id)
	return {"ok": true, "recipe_id": recipe_id, "fields": {"inventory": removed["inventory"], "crafting": saved}}


# ---------- what a craft needs ----------

static func duration(entry: Dictionary, quantity: int) -> float:
	return float(entry.get("time_seconds", 2.0)) * float(maxi(1, quantity))


## Everything the screen shows for a recipe and a quantity.
static func status(character: Dictionary, recipe_id: String, quantity: int = 1) -> Dictionary:
	var entry := recipe(recipe_id)
	if entry.is_empty():
		return _fail("UNKNOWN_RECIPE")
	var bag: Array = character.get("inventory", [])
	var inputs: Array = []
	var materials_ok := true
	for input in entry["inputs"]:
		var need := int(input["qty"]) * quantity
		var have := Inventory.count(bag, str(input["item_id"]))
		inputs.append({"item_id": str(input["item_id"]), "need": need, "have": have, "ok": have >= need})
		if have < need:
			materials_ok = false
	var gold_need := int(entry["gold"]) * quantity
	var level_have := level_of(character)
	var known := is_known(character, entry)
	var problem := ""
	if quantity < 1 or quantity > batch_max():
		problem = "BAD_QUANTITY"
	elif not known:
		problem = "LOCKED"
	elif level_have < int(entry["crafting_level"]):
		problem = "LEVEL_TOO_LOW"
	elif not materials_ok:
		problem = "MATERIALS_MISSING"
	elif int(character.get("gold", 0)) < gold_need:
		problem = "NOT_ENOUGH_GOLD"
	return {"ok": true, "recipe": entry, "known": known, "lock_text": lock_text(character, entry), "inputs": inputs,
			"gold_need": gold_need, "gold_have": int(character.get("gold", 0)),
			"level_need": int(entry["crafting_level"]), "level_have": level_have,
			"output_id": str(entry["output"]["item_id"]), "output_qty": int(entry["output"]["qty"]) * quantity,
			"seconds": duration(entry, quantity), "xp": int(entry["xp"]) * quantity,
			"can_craft": problem == "", "problem": problem, "problem_text": str(MESSAGES.get(problem, ""))}


## Works out one craft. Returns {"ok", "recipe_id", "quantity", "output_id", "output_qty", "xp_gained",
## "level_before", "level_after", "leveled_up", "fields": {"inventory", "gold", "crafting"}} or a failure.
## The character is not changed.
static func craft(character: Dictionary, recipe_id: String, quantity: int = 1) -> Dictionary:
	var info := status(character, recipe_id, quantity)
	if not info["ok"]:
		return info
	if not info["can_craft"]:
		return _fail(str(info["problem"]))
	var entry: Dictionary = info["recipe"]
	var inventory: Array = (character.get("inventory", []) as Array).duplicate(true)
	for input in info["inputs"]:
		var removed := Inventory.remove(inventory, str(input["item_id"]), int(input["need"]))
		if not removed["ok"]:
			return _fail("MATERIALS_MISSING")
		inventory = removed["inventory"]
	var output_id := str(info["output_id"])
	var total := int(info["output_qty"])
	if ItemDB.is_stackable(output_id):
		var added := Inventory.add(inventory, output_id, total)
		if not added["ok"]:
			return _fail("INVENTORY_FULL")
		inventory = added["inventory"]
	else:
		for i in total:                                  # gear is one entry each, with its own id
			var one := Inventory.add(inventory, output_id, 1)
			if not one["ok"]:
				return _fail("INVENTORY_FULL")
			inventory = one["inventory"]
	var saved := record(character)
	var level_before := level_for_xp(int(saved["xp"]))
	saved["xp"] = int(saved["xp"]) + int(info["xp"])
	saved["counts"][recipe_id] = int(saved["counts"].get(recipe_id, 0)) + quantity
	var level_after := level_for_xp(int(saved["xp"]))
	return {"ok": true, "recipe_id": recipe_id, "quantity": quantity, "output_id": output_id, "output_qty": total,
			"xp_gained": int(info["xp"]), "level_before": level_before, "level_after": level_after, "leveled_up": level_after > level_before,
			"fields": {"inventory": inventory, "gold": int(character.get("gold", 0)) - int(info["gold_need"]), "crafting": saved}}


# ---------- data check ----------

static func validate() -> Array:
	var errors: Array = []
	var data := rules()
	if (data.get("level_xp", []) as Array).size() != int(data.get("max_level", 0)):
		errors.append("level_xp needs one value for each crafting level (max_level)")
	var category_ids: Array = []
	for category in categories():
		category_ids.append(str(category["id"]))
	var seen := {}
	var scroll_used := {}
	for entry in recipes():
		var id := str(entry.get("id", ""))
		if id == "" or seen.has(id):
			errors.append("recipe id '%s' is missing or used twice" % id)
		seen[id] = true
		if not category_ids.has(str(entry.get("category", ""))):
			errors.append("%s: unknown category '%s'" % [id, str(entry.get("category", ""))])
		if (entry.get("inputs", []) as Array).is_empty():
			errors.append("%s: it needs at least one input" % id)
		for input in entry.get("inputs", []):
			var input_id := str(input["item_id"])
			if not ItemDB.exists(input_id):
				errors.append("%s: input '%s' does not exist" % [id, input_id])
			elif not ItemDB.is_stackable(input_id):
				errors.append("%s: input '%s' is gear (only stackable materials can be used up)" % [id, input_id])
			if int(input["qty"]) < 1:
				errors.append("%s: input quantities must be at least 1" % id)
			if input_id == str(entry["output"]["item_id"]):
				errors.append("%s: the output is also an input" % id)
		if not ItemDB.exists(str(entry.get("output", {}).get("item_id", ""))):
			errors.append("%s: output '%s' does not exist" % [id, str(entry.get("output", {}).get("item_id", ""))])
		if int(entry.get("output", {}).get("qty", 0)) < 1:
			errors.append("%s: output quantity must be at least 1" % id)
		if int(entry.get("gold", -1)) < 0 or int(entry.get("xp", -1)) < 0 or float(entry.get("time_seconds", -1)) < 0.0:
			errors.append("%s: gold, xp and time cannot be negative" % id)
		var level := int(entry.get("crafting_level", 0))
		if level < 1 or level > int(data.get("max_level", 10)):
			errors.append("%s: crafting_level must be 1 to %d" % [id, int(data.get("max_level", 10))])
		var unlock: Dictionary = entry.get("unlock", {})
		if not ["default", "recipe_item", "rebirth"].has(str(unlock.get("type", ""))):
			errors.append("%s: unlock type '%s' is not allowed" % [id, str(unlock.get("type", ""))])
		if str(unlock.get("type", "")) == "recipe_item":
			if not ItemDB.exists(str(unlock.get("item", ""))):
				errors.append("%s: recipe item '%s' does not exist" % [id, str(unlock.get("item", ""))])
			if scroll_used.has(str(unlock.get("item", ""))):
				errors.append("%s: recipe item '%s' already teaches another recipe" % [id, str(unlock.get("item", ""))])
			scroll_used[str(unlock.get("item", ""))] = true
	return errors
