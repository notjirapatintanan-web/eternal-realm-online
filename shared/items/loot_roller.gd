class_name LootRoller
extends RefCounted
## Rolls a drop table (data/content/drop_tables.json). Item entries roll
## independently. Equipment uses two separate rolls (master spec section 18):
## first "does equipment drop at all" (equipment.chance), then the rarity from
## balance.rarity.weights. rates.drop multiplies chances (capped at 1).


## Returns Array of {"id", "qty", "rarity"}.
static func roll(db: ContentDB, table_id: String, rng: RandomNumberGenerator, drop_rate: float = -1.0) -> Array:
	var out: Array = []
	var t: Dictionary = db.drop_tables.get(table_id, {})
	if t.is_empty():
		return out
	var mult := drop_rate if drop_rate >= 0.0 else db.rate("drop")
	for e in t.get("items", []):
		if rng.randf() < minf(1.0, float(e.get("chance", 0.0)) * mult):
			var q: Array = e.get("qty", [1, 1])
			out.append({"id": str(e.item), "qty": rng.randi_range(int(q[0]), int(q[1])), "rarity": "common"})
	var eq: Dictionary = t.get("equipment", {})
	if not eq.is_empty() and rng.randf() < minf(1.0, float(eq.get("chance", 0.0)) * mult):
		var pick := pick_weighted(eq.get("pool", []), "weight", rng)
		if not pick.is_empty():
			out.append({"id": str(pick.item), "qty": 1, "rarity": roll_rarity(db, rng)})
	return out


static func roll_rarity(db: ContentDB, rng: RandomNumberGenerator) -> String:
	var r: Dictionary = db.balance.get("rarity", {})
	var order: Array = r.get("order", ["common"])
	var w: Dictionary = r.get("weights", {})
	var total := 0.0
	for k in order:
		total += maxf(0.0, float(w.get(k, 0.0)))
	if total <= 0.0:
		return str(order[0])
	var x := rng.randf() * total
	for k in order:
		x -= maxf(0.0, float(w.get(k, 0.0)))
		if x < 0.0:
			return str(k)
	return str(order[order.size() - 1])


static func pick_weighted(entries: Array, key: String, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for e in entries:
		total += maxf(0.0, float(e.get(key, 0.0)))
	if total <= 0.0:
		return {}
	var x := rng.randf() * total
	for e in entries:
		x -= maxf(0.0, float(e.get(key, 0.0)))
		if x < 0.0:
			return e
	return entries[entries.size() - 1]
