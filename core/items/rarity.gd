class_name Rarity
extends RefCounted
## The item rarity ladder (data/items/TSM_Rarity.json): Common, Uncommon, Rare, Epic,
## Legendary, Mythic and Ascended. Colours and order come from the data, with the
## built-in colours as a fallback, so an older data set still works.


static func _rules() -> Dictionary:
	return DataRegistry.get_config("rarity_rules")


## The rarities in order, weakest first.
static func order() -> Array:
	return _rules().get("order", ["common", "uncommon", "rare", "epic", "legendary", "mythic"])


## Position in the ladder (0 = Common), or -1 for a name that is not an item rarity
## (for example the enemy label "elite").
static func index_of(rarity: String) -> int:
	return order().find(rarity.strip_edges().to_lower())


static func is_known(rarity: String) -> bool:
	return index_of(rarity) >= 0


static func label(rarity: String) -> String:
	var key := rarity.strip_edges().to_lower()
	return str(_rules().get("labels", {}).get(key, rarity))


## The colour of a rarity name, or null-like grey for an unknown one.
static func color(rarity: String) -> Color:
	var key := rarity.strip_edges().to_lower()
	var hex := str(_rules().get("colors", {}).get(key, ""))
	return Color(hex) if hex != "" else Color("c8c8c8")
