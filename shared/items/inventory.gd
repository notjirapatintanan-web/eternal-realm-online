class_name Inventory
extends RefCounted
## Grid inventory + equipment for one character. Pure data; every operation is
## validated here so the server runs the same rules (client UI only asks).
##
## Item instance = {"uid": int, "id": String, "qty": int, "rarity": String, "bound": bool}
## uid is unique per item instance (stackables keep the uid of the first stack).

var db: ContentDB
var slots: Array = []                 ## size = capacity; null or item instance
var equipment: Dictionary = {}        ## equip_slot -> item instance
var next_uid := 1


func _init(p_db: ContentDB, slot_count: int = 40) -> void:
	db = p_db
	slots.resize(maxi(1, slot_count))
	slots.fill(null)


func capacity() -> int:
	return slots.size()


func new_uid() -> int:
	next_uid += 1
	return next_uid - 1


func get_slot(i: int) -> Dictionary:
	if i < 0 or i >= slots.size() or slots[i] == null:
		return {}
	return slots[i]


func first_empty() -> int:
	for i in slots.size():
		if slots[i] == null:
			return i
	return -1


func free_slots() -> int:
	var n := 0
	for s in slots:
		if s == null:
			n += 1
	return n


func count(item_id: String) -> int:
	var n := 0
	for s in slots:
		if s != null and s.id == item_id:
			n += int(s.qty)
	return n


## How many of item_id could be added right now.
func room_for(item_id: String, rarity: String = "common") -> int:
	var lim := db.stack_limit(item_id)
	var n := 0
	for s in slots:
		if s == null:
			n += lim
		elif lim > 1 and s.id == item_id and s.rarity == rarity:
			n += lim - int(s.qty)
	return n


## Adds items; returns how many could NOT be added (0 = all added).
func add(item_id: String, qty: int, rarity: String = "common", bound: bool = false) -> int:
	if not db.items.has(item_id) or qty <= 0:
		return maxi(0, qty)
	var lim := db.stack_limit(item_id)
	var left := qty
	if lim > 1:
		for s in slots:
			if left == 0:
				break
			if s != null and s.id == item_id and s.rarity == rarity and int(s.qty) < lim:
				var put := mini(left, lim - int(s.qty))
				s.qty = int(s.qty) + put
				left -= put
	while left > 0:
		var i := first_empty()
		if i < 0:
			break
		var put := mini(left, lim)
		slots[i] = {"uid": new_uid(), "id": item_id, "qty": put, "rarity": rarity, "bound": bound or bool(db.item(item_id).get("bound", false))}
		left -= put
	return left


## Removes up to qty from slot i. Returns the removed part (empty if invalid).
func remove_at(i: int, qty: int) -> Dictionary:
	var s := get_slot(i)
	if s.is_empty() or qty <= 0:
		return {}
	var take := mini(qty, int(s.qty))
	var out := s.duplicate()
	out.qty = take
	s.qty = int(s.qty) - take
	if int(s.qty) <= 0:
		slots[i] = null
	return out


## Drag & drop: move to empty slot, merge equal stacks, or swap.
func move(from: int, to: int) -> String:
	if from == to:
		return ""
	if get_slot(from).is_empty() or to < 0 or to >= slots.size():
		return "invalid_slot"
	var a: Dictionary = slots[from]
	var b: Variant = slots[to]
	if b == null:
		slots[to] = a
		slots[from] = null
		return ""
	var lim := db.stack_limit(a.id)
	if lim > 1 and b.id == a.id and b.rarity == a.rarity:
		var put := mini(int(a.qty), lim - int(b.qty))
		b.qty = int(b.qty) + put
		a.qty = int(a.qty) - put
		if int(a.qty) <= 0:
			slots[from] = null
		return ""
	slots[to] = a
	slots[from] = b
	return ""


## Splits qty off slot i into the first empty slot.
func split(i: int, qty: int) -> String:
	var s := get_slot(i)
	if s.is_empty() or qty <= 0 or qty >= int(s.qty):
		return "invalid_amount"
	var e := first_empty()
	if e < 0:
		return "inventory_full"
	s.qty = int(s.qty) - qty
	slots[e] = {"uid": new_uid(), "id": s.id, "qty": qty, "rarity": s.rarity, "bound": s.bound}
	return ""


const _TYPE_ORDER := ["weapon", "armor", "shield", "helmet", "gloves", "pants", "boots", "cape", "accessory", "consumable", "material", "quest", "card", "costume"]


## Sort by type, id, rarity; merges partial stacks.
func sort() -> void:
	var items: Array = []
	for s in slots:
		if s != null:
			items.append(s)
	items.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var tx := _TYPE_ORDER.find(str(db.item(x.id).get("type", "")))
		var ty := _TYPE_ORDER.find(str(db.item(y.id).get("type", "")))
		if tx != ty:
			return tx < ty
		if x.id != y.id:
			return str(x.id) < str(y.id)
		return int(x.uid) < int(y.uid))
	slots.fill(null)
	var n := 0
	for it in items:
		var lim := db.stack_limit(it.id)
		if lim > 1 and n > 0 and slots[n - 1].id == it.id and slots[n - 1].rarity == it.rarity and int(slots[n - 1].qty) < lim:
			var prev: Dictionary = slots[n - 1]
			var put := mini(int(it.qty), lim - int(prev.qty))
			prev.qty = int(prev.qty) + put
			it.qty = int(it.qty) - put
			if int(it.qty) <= 0:
				continue
		slots[n] = it
		n += 1


## Equips the item in slot i. The previous item (if any) goes back to slot i.
func equip(i: int, char_level: int) -> String:
	var s := get_slot(i)
	if s.is_empty():
		return "invalid_slot"
	var rec := db.item(s.id)
	var eq_slot := str(rec.get("equip_slot", ""))
	if eq_slot == "":
		return "not_equipment"
	if char_level < int(rec.get("required_level", 1)):
		return "level_too_low"
	var prev: Variant = equipment.get(eq_slot, null)
	equipment[eq_slot] = s
	slots[i] = prev
	return ""


func unequip(eq_slot: String) -> String:
	if not equipment.has(eq_slot):
		return "nothing_equipped"
	var e := first_empty()
	if e < 0:
		return "inventory_full"
	slots[e] = equipment[eq_slot]
	equipment.erase(eq_slot)
	return ""


## Sum of stat bonuses of everything equipped (rarity multiplier applied).
func equipment_bonus() -> Dictionary:
	var mult: Dictionary = db.balance.get("rarity", {}).get("stat_multiplier", {})
	var out := {}
	for k in equipment:
		var it: Dictionary = equipment[k]
		var m := float(mult.get(it.rarity, 1.0))
		var st: Dictionary = db.item(it.id).get("stats", {})
		for s in st:
			out[s] = float(out.get(s, 0.0)) + roundf(float(st[s]) * m)
	return out


## Stat bonus of one instance (for tooltips / comparison).
func item_bonus(it: Dictionary) -> Dictionary:
	var m := float(db.balance.get("rarity", {}).get("stat_multiplier", {}).get(it.get("rarity", "common"), 1.0))
	var out := {}
	var st: Dictionary = db.item(str(it.get("id", ""))).get("stats", {})
	for s in st:
		out[s] = roundf(float(st[s]) * m)
	return out


func to_dict() -> Dictionary:
	var s: Array = []
	for i in slots.size():
		if slots[i] != null:
			var it: Dictionary = (slots[i] as Dictionary).duplicate()
			it["slot"] = i
			s.append(it)
	var e := {}
	for k in equipment:
		e[k] = (equipment[k] as Dictionary).duplicate()
	return {"capacity": slots.size(), "slots": s, "equipment": e, "next_uid": next_uid}


## Loads and validates saved data. Invalid entries are dropped and reported.
func load_dict(d: Dictionary, errors: Array) -> void:
	slots.fill(null)
	equipment.clear()
	var seen := {}
	var rarities: Array = db.balance.get("rarity", {}).get("order", ["common"])
	for raw in d.get("slots", []):
		var it := _sanitize(raw, rarities, seen, errors)
		if it.is_empty():
			continue
		var i := int(raw.get("slot", -1))
		if i < 0 or i >= slots.size() or slots[i] != null:
			errors.append("inventory: bad slot %d for %s" % [i, it.id])
			continue
		slots[i] = it
	var eq: Dictionary = d.get("equipment", {})
	for k in eq:
		var it := _sanitize(eq[k], rarities, seen, errors)
		if it.is_empty():
			continue
		if str(db.item(it.id).get("equip_slot", "")) != str(k):
			errors.append("equipment: %s cannot be in slot %s" % [it.id, k])
			continue
		equipment[str(k)] = it
	next_uid = maxi(int(d.get("next_uid", 1)), _max_uid() + 1)


func _sanitize(raw: Variant, rarities: Array, seen: Dictionary, errors: Array) -> Dictionary:
	if not (raw is Dictionary):
		errors.append("inventory: entry is not an object")
		return {}
	var id := str(raw.get("id", ""))
	if not db.items.has(id):
		errors.append("inventory: unknown item '%s'" % id)
		return {}
	var uid := int(raw.get("uid", 0))
	if uid <= 0 or seen.has(uid):
		errors.append("inventory: duplicate or invalid uid %d (%s)" % [uid, id])
		return {}
	seen[uid] = true
	var qty := int(raw.get("qty", 0))
	if qty < 1 or qty > db.stack_limit(id):
		errors.append("inventory: bad quantity %d for %s" % [qty, id])
		return {}
	var rarity := str(raw.get("rarity", "common"))
	if not rarities.has(rarity):
		rarity = "common"
	return {"uid": uid, "id": id, "qty": qty, "rarity": rarity, "bound": bool(raw.get("bound", false))}


func _max_uid() -> int:
	var m := 0
	for s in slots:
		if s != null:
			m = maxi(m, int(s.uid))
	for k in equipment:
		m = maxi(m, int(equipment[k].uid))
	return m
