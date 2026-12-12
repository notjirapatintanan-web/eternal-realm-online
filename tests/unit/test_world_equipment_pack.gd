extends TestCase
## World & Equipment pack v0.1: icons bound to item IDs, monster ID registry
## (concept art is reference only), equipment layer metadata (prepared, no art).


func test_every_item_icon_exists_and_loads() -> void:
	var db := GameData.content
	var with_icon := 0
	for id: String in db.items:
		var p := str(db.items[id].get("icon", ""))
		if ResourceLoader.exists(p):
			with_icon += 1
			check(load(p) is Texture2D, "%s icon loads" % id)
	eq(with_icon, db.items.size() - 2, "all items except the coat and gloves have a pack icon")
	check(not ResourceLoader.exists(str(db.item("itm_worn_leather_coat").icon)), "coat icon really missing (placeholder shown)")


func test_icon_registry_matches_files_and_items() -> void:
	var reg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/icons/items/icon_registry.json"))
	eq((reg.icons as Array).size(), 24, "24 icons registered")
	for e: Dictionary in reg.icons:
		check(ResourceLoader.exists(str(e.path)), "%s file exists" % e.icon_id)
		for item_id in e.items:
			check(GameData.content.items.has(str(item_id)), "%s -> %s is a real item" % [e.icon_id, item_id])
			eq(str(GameData.content.item(str(item_id)).icon), str(e.path), "%s uses icon %s" % [item_id, e.icon_id])


func test_monster_registry() -> void:
	var reg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/monster_registry.json"))
	eq((reg.monsters as Array).size(), 10, "10 monster IDs registered")
	var seen := {}
	for m: Dictionary in reg.monsters:
		check(not seen.has(m.id), "%s unique" % m.id)
		seen[m.id] = true
		check(FileAccess.file_exists(ProjectSettings.globalize_path(str(m.concept))), "%s concept archived" % m.id)
		if m.status == "in_game":
			check(GameData.content.monsters.has(str(m.id)), "%s in monster database" % m.id)
			check(FileAccess.file_exists(str(m.sprite_manifest)), "%s sprite manifest" % m.id)
		else:
			eq(m.status, "concept_only", "%s concept only" % m.id)
			check(not GameData.content.monsters.has(str(m.id)), "%s not spawnable (no sprite)" % m.id)


func test_equipment_layers_metadata() -> void:
	var el: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/animation/equipment_layers.json"))
	var layers: Array = GameData.layer_order.layers
	for slot: String in GameData.content.equipment_slots:
		check(el.slots.has(slot), "slot %s mapped" % slot)
		var layer: Variant = el.slots[slot].layer
		check(layer == null or layers.has(layer), "slot %s layer %s exists in layer_order" % [slot, layer])
	for id: String in GameData.content.items:
		var v: Variant = GameData.content.items[id].get("visual_asset", null)
		check(v == null or str(v) == "built_in_full_body", "%s claims no layer art it does not have" % id)
