class_name ContentDB
extends RefCounted
## Game content (monsters, items, drops, classes, NPCs, maps, EXP, balance) loaded
## from data/content/*.json and cross-validated. Pure data: no rendering, no
## scene tree, so the game server loads the same files with the same checks.

const DEFAULT_DIR := "res://data/content"

var balance: Dictionary = {}
var exp_table: Dictionary = {}
var equipment_slots: Array[String] = []
var classes: Dictionary = {}       ## id -> record
var monsters: Dictionary = {}
var items: Dictionary = {}
var drop_tables: Dictionary = {}
var npcs: Dictionary = {}
var shops: Dictionary = {}        ## id -> {name, stock: [{item, price}]}
var maps: Dictionary = {}          ## id -> raw map record
var errors: Array[String] = []
var warnings: Array[String] = []

const ITEM_TYPES := ["weapon", "armor", "shield", "helmet", "gloves", "pants", "boots", "cape", "accessory", "consumable", "material", "quest", "card", "costume"]
const AI_TYPES := ["passive", "aggressive"]
const NPC_SERVICES := ["heal_full", "shop", "teleport"]
const PLANNED_SERVICES := ["refine", "repair", "storage", "class_change", "rest", "quests", "guild"]


static func load_dir(dir: String = DEFAULT_DIR) -> ContentDB:
	var db := ContentDB.new()
	db._load(dir)
	return db


## Localised text from {"en": .., "th": ..} (or a plain string).
static func text(v: Variant, locale: String = "") -> String:
	if v is Dictionary:
		var d: Dictionary = v
		var loc := locale if locale != "" else TranslationServer.get_locale().substr(0, 2)
		if d.has(loc):
			return str(d[loc])
		return str(d.get("en", ""))
	return str(v) if v != null else ""


func is_valid() -> bool:
	return errors.is_empty()


func item(id: String) -> Dictionary:
	return items.get(id, {})


func monster(id: String) -> Dictionary:
	return monsters.get(id, {})


func is_equipment(id: String) -> bool:
	return str(item(id).get("equip_slot", "")) != ""


func stack_limit(id: String) -> int:
	return maxi(1, int(item(id).get("stack", 1)))


func max_level() -> int:
	return int(exp_table.get("max_base_level", 99))


func exp_to_next(level: int) -> int:
	var t: Array = exp_table.get("base_to_next", [])
	if level < 1 or level > t.size():
		return 0  # max level: no further EXP
	return int(t[level - 1])


func rate(key: String) -> float:
	return float(balance.get("rates", {}).get(key, 1.0))


func b(section: String, key: String, default: Variant = null) -> Variant:
	return balance.get(section, {}).get(key, default)


# --- loading ---------------------------------------------------------------

func _load(dir: String) -> void:
	var raw_errors: Array = []
	balance = JsonUtil.read_dict(dir.path_join("balance.json"), raw_errors)
	exp_table = JsonUtil.read_dict(dir.path_join("exp_table.json"), raw_errors)
	var items_doc := JsonUtil.read_dict(dir.path_join("items.json"), raw_errors)
	for s in items_doc.get("equipment_slots", []):
		equipment_slots.append(str(s))
	_index(items_doc.get("items", []), items, "items.json")
	_index(JsonUtil.read_dict(dir.path_join("classes.json"), raw_errors).get("classes", []), classes, "classes.json")
	_index(JsonUtil.read_dict(dir.path_join("monsters.json"), raw_errors).get("monsters", []), monsters, "monsters.json")
	_index(JsonUtil.read_dict(dir.path_join("drop_tables.json"), raw_errors).get("drop_tables", []), drop_tables, "drop_tables.json")
	_index(JsonUtil.read_dict(dir.path_join("npcs.json"), raw_errors).get("npcs", []), npcs, "npcs.json")
	_index(JsonUtil.read_dict(dir.path_join("shops.json"), raw_errors).get("shops", []), shops, "shops.json")
	var maps_dir := dir.path_join("maps")
	var files := DirAccess.get_files_at(maps_dir)
	files.sort()
	for f in files:
		if f.ends_with(".json"):
			var m := JsonUtil.read_dict(maps_dir.path_join(f), raw_errors)
			if not m.is_empty():
				_index([m], maps, "maps/" + f)
	for e in raw_errors:
		errors.append(str(e))
	_validate()


func _index(records: Array, into: Dictionary, src: String) -> void:
	for r in records:
		if not (r is Dictionary) or str(r.get("id", "")) == "":
			errors.append("%s: record without id" % src)
			continue
		var id := str(r["id"])
		if _id_used(id):
			errors.append("%s: duplicate id '%s'" % [src, id])
			continue
		into[id] = r


func _id_used(id: String) -> bool:
	for d in [items, classes, monsters, drop_tables, npcs, shops, maps]:
		if (d as Dictionary).has(id):
			return true
	return false


func _err(msg: String) -> void:
	errors.append(msg)


# --- validation ------------------------------------------------------------

func _validate() -> void:
	_validate_balance()
	_validate_exp()
	for id in items:
		_validate_item(id, items[id])
	for id in classes:
		_validate_class(id, classes[id])
	for id in monsters:
		_validate_monster(id, monsters[id])
	for id in drop_tables:
		_validate_drop_table(id, drop_tables[id])
	for id in shops:
		_validate_shop(id, shops[id])
	for id in npcs:
		_validate_npc(id, npcs[id])
	for id in maps:
		_validate_map(id, maps[id])


func _validate_balance() -> void:
	for section in ["combat", "regen", "death", "loot", "rarity", "inventory"]:
		if not balance.has(section):
			_err("balance.json: missing section '%s'" % section)
	var w: Dictionary = balance.get("rarity", {}).get("weights", {})
	var total := 0.0
	for k in w:
		if float(w[k]) < 0.0:
			_err("balance.json: negative rarity weight for %s" % k)
		total += float(w[k])
	if total <= 0.0:
		_err("balance.json: rarity weights sum to 0")
	for k in balance.get("rarity", {}).get("order", []):
		if not w.has(k):
			_err("balance.json: rarity '%s' has no weight" % k)
	if int(b("inventory", "slots", 0)) <= 0:
		_err("balance.json: inventory.slots must be > 0")
	var tick := int(balance.get("sim", {}).get("tick_rate", 30))
	if tick < 5 or tick > 120:
		_err("balance.json: sim.tick_rate out of range 5-120")


func _validate_exp() -> void:
	var t: Array = exp_table.get("base_to_next", [])
	if t.size() != max_level() - 1:
		_err("exp_table.json: expected %d entries, got %d" % [max_level() - 1, t.size()])
	var prev := 0
	for i in t.size():
		var v := int(t[i])
		if v <= 0 or v < prev:
			_err("exp_table.json: entry %d must be positive and non-decreasing" % (i + 1))
			break
		prev = v


func _validate_item(id: String, r: Dictionary) -> void:
	var t := str(r.get("type", ""))
	if not ITEM_TYPES.has(t):
		_err("item %s: unknown type '%s'" % [id, t])
	if int(r.get("stack", 1)) < 1:
		_err("item %s: stack must be >= 1" % id)
	var slot := str(r.get("equip_slot", ""))
	if slot != "":
		if not equipment_slots.has(slot):
			_err("item %s: unknown equip_slot '%s'" % [id, slot])
		if int(r.get("stack", 1)) != 1:
			_err("item %s: equipment must not stack" % id)
	if int(r.get("sell", 0)) < 0 or int(r.get("buy", 0)) < 0:
		_err("item %s: negative price" % id)
	if t == "consumable" and not r.has("use"):
		_err("item %s: consumable without 'use'" % id)


func _validate_class(id: String, r: Dictionary) -> void:
	if not (r.get("base", null) is Dictionary):
		_err("class %s: missing base stats" % id)
	for s in r.get("starting_items", []):
		if not items.has(str(s.get("item", ""))):
			_err("class %s: starting item '%s' not found" % [id, s.get("item", "")])
	var map_id := str(r.get("starting_map", ""))
	if not maps.has(map_id):
		_err("class %s: starting_map '%s' not found" % [id, map_id])


func _validate_monster(id: String, r: Dictionary) -> void:
	if not (r.get("stats", null) is Dictionary) or int(r.stats.get("max_hp", 0)) <= 0:
		_err("monster %s: stats.max_hp must be > 0" % id)
	if not AI_TYPES.has(str(r.get("ai", ""))):
		_err("monster %s: unknown ai '%s'" % [id, r.get("ai", "")])
	if float(r.get("chase_range", 0)) <= float(r.get("aggro_range", 0)):
		_err("monster %s: chase_range must be larger than aggro_range" % id)
	if float(r.get("respawn_time", 0)) <= 0.0:
		_err("monster %s: respawn_time must be > 0" % id)
	if int(r.get("exp", -1)) < 0:
		_err("monster %s: exp must be >= 0" % id)
	var dt := str(r.get("drop_table", ""))
	if dt != "" and not drop_tables.has(dt):
		_err("monster %s: drop_table '%s' not found" % [id, dt])
	var g: Array = r.get("gold", [0, 0])
	if g.size() != 2 or int(g[0]) < 0 or int(g[1]) < int(g[0]):
		_err("monster %s: gold must be [min, max]" % id)
	if int(r.get("level", 1)) < 1 or int(r.get("level", 1)) > 999:
		_err("monster %s: level must be 1..999" % id)
	for k in ["detect_time", "hit_stun"]:
		if float(r.get(k, 0.0)) < 0.0 or float(r.get(k, 0.0)) > 5.0:
			_err("monster %s: %s must be 0..5 s" % [id, k])
	if r.has("attack_motion_time") or r.has("attack_hit_delay"):
		var mt := float(r.get("attack_motion_time", 0.0))
		var hd := float(r.get("attack_hit_delay", 0.0))
		if mt <= 0.0 or hd <= 0.0 or hd >= mt:
			_err("monster %s: needs 0 < attack_hit_delay < attack_motion_time" % id)


func _validate_drop_table(id: String, r: Dictionary) -> void:
	for e in r.get("items", []):
		var iid := str(e.get("item", ""))
		if not items.has(iid):
			_err("drop table %s: item '%s' not found" % [id, iid])
		var c := float(e.get("chance", -1))
		if c < 0.0 or c > 1.0:
			_err("drop table %s: chance for %s must be 0-1" % [id, iid])
		var q: Array = e.get("qty", [1, 1])
		if q.size() != 2 or int(q[0]) < 1 or int(q[1]) < int(q[0]):
			_err("drop table %s: qty for %s must be [min>=1, max>=min]" % [id, iid])
	var eq: Dictionary = r.get("equipment", {})
	if not eq.is_empty():
		var c := float(eq.get("chance", -1))
		if c < 0.0 or c > 1.0:
			_err("drop table %s: equipment.chance must be 0-1" % id)
		for p in eq.get("pool", []):
			var iid := str(p.get("item", ""))
			if not is_equipment(iid):
				_err("drop table %s: equipment pool item '%s' is not equipment" % [id, iid])


func _validate_shop(id: String, r: Dictionary) -> void:
	var stock: Array = r.get("stock", [])
	if stock.is_empty():
		_err("shop %s: empty stock" % id)
	for e in stock:
		var iid := str(e.get("item", ""))
		if not items.has(iid):
			_err("shop %s: unknown item '%s'" % [id, iid])
			continue
		var price := int(e.get("price", 0))
		if price <= 0:
			_err("shop %s: %s price must be > 0" % [id, iid])
		elif price <= int(items[iid].get("sell", 0)):
			_err("shop %s: %s price %d must be above its sell price %d" % [id, iid, price, int(items[iid].get("sell", 0))])


func _validate_npc(id: String, n: Dictionary) -> void:
	for s in n.get("services", []):
		if not NPC_SERVICES.has(str(s)):
			_err("npc %s: unknown service '%s'" % [id, s])
	var svc: Array = n.get("services", [])
	if svc.has("shop") and not shops.has(str(n.get("shop", ""))):
		_err("npc %s: shop '%s' not found" % [id, n.get("shop", "")])
	if svc.has("teleport"):
		var dests: Array = n.get("teleport", [])
		if dests.is_empty():
			_err("npc %s: teleport service without destinations" % id)
		for d in dests:
			if not bool(d.get("enabled", true)):
				continue
			var to := str(d.get("map", ""))
			if not maps.has(to):
				_err("npc %s: teleport %s to unknown map '%s'" % [id, d.get("id", "?"), to])
			elif not (maps[to].get("spawns", {}) as Dictionary).has(str(d.get("spawn", ""))):
				_err("npc %s: teleport %s spawn '%s' missing" % [id, d.get("id", "?"), d.get("spawn", "")])
			if int(d.get("cost", -1)) < 0:
				_err("npc %s: teleport %s cost must be >= 0" % [id, d.get("id", "?")])
	for p in n.get("planned_services", []):
		if not PLANNED_SERVICES.has(str(p.get("id", ""))):
			_err("npc %s: unknown planned service '%s'" % [id, p.get("id", "")])


func shop_price(shop_id: String, item_id: String) -> int:
	for e in shops.get(shop_id, {}).get("stock", []):
		if str(e.get("item", "")) == item_id:
			return int(e.get("price", 0))
	return 0


func sell_price(it: Dictionary) -> int:
	var rec := item(str(it.get("id", "")))
	if rec.is_empty() or not bool(rec.get("tradeable", true)) or bool(it.get("bound", false)) or str(rec.get("type", "")) == "quest":
		return 0
	var mult: Dictionary = b("economy", "sell_rarity_multiplier", {})
	return int(floor(float(rec.get("sell", 0)) * float(mult.get(str(it.get("rarity", "common")), 1.0))))


func _validate_map(id: String, r: Dictionary) -> void:
	var size: Array = r.get("size", [])
	if size.size() != 2 or int(size[0]) < 4 or int(size[1]) < 4:
		_err("map %s: size must be [w>=4, h>=4]" % id)
		return
	var w := int(size[0])
	var h := int(size[1])
	var spawns: Dictionary = r.get("spawns", {})
	if not spawns.has("default"):
		_err("map %s: needs a 'default' spawn" % id)
	for p in r.get("portals", []):
		var to := str(p.get("to_map", ""))
		if not maps.has(to):
			_err("map %s: portal %s leads to unknown map '%s'" % [id, p.get("id", "?"), to])
		elif not (maps[to].get("spawns", {}) as Dictionary).has(str(p.get("to_spawn", ""))):
			_err("map %s: portal %s target spawn '%s' missing in %s" % [id, p.get("id", "?"), p.get("to_spawn", ""), to])
	for n in r.get("npcs", []):
		if not npcs.has(str(n.get("npc", ""))):
			_err("map %s: npc '%s' not found" % [id, n.get("npc", "")])
	for s in r.get("monster_spawns", []):
		if not monsters.has(str(s.get("monster", ""))):
			_err("map %s: spawn %s monster '%s' not found" % [id, s.get("id", "?"), s.get("monster", "")])
		var a: Array = s.get("area", [])
		if a.size() != 4 or int(a[0]) < 0 or int(a[1]) < 0 or int(a[0]) + int(a[2]) > w or int(a[1]) + int(a[3]) > h:
			_err("map %s: spawn %s area outside the map" % [id, s.get("id", "?")])
	for sp in spawns:
		var p: Array = spawns[sp]
		if p.size() != 2 or float(p[0]) < 0 or float(p[1]) < 0 or float(p[0]) > w or float(p[1]) > h:
			_err("map %s: spawn '%s' outside the map" % [id, sp])
