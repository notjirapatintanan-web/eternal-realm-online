extends TestCase
## Phase 02 shared rules: content validation, navigation, combat, progression,
## inventory, loot. All pure logic (the future server runs the same code).

var db := ContentDB.load_dir()


func _rng(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r


func test_content_loads_without_errors() -> void:
	check(db.is_valid(), "content errors: %s" % str(db.errors))
	check(db.monsters.has("mon_corrupted_slime"), "slime exists")
	check(db.maps.has("map_greenwood_village") and db.maps.has("map_greenwood_outskirts"), "two maps")
	eq(db.exp_to_next(1), 32, "L1->2 from table")
	eq(db.exp_to_next(99), 0, "no EXP needed at max level")
	eq(db.max_level(), 99, "max level")


func test_content_validation_catches_broken_data() -> void:
	var dir := "user://test_content_broken"
	DirAccess.make_dir_recursive_absolute(dir + "/maps")
	for f in ["balance.json", "exp_table.json", "items.json", "classes.json", "drop_tables.json", "npcs.json"]:
		DirAccess.copy_absolute("res://data/content/" + f, dir + "/" + f)
	for f in DirAccess.get_files_at("res://data/content/maps"):
		DirAccess.copy_absolute("res://data/content/maps/" + f, dir + "/maps/" + f)
	var mons := JsonUtil.read_dict("res://data/content/monsters.json")
	var bad: Dictionary = (mons.monsters[0] as Dictionary).duplicate(true)
	bad["drop_table"] = "drop_missing"
	mons.monsters.append(bad)  # duplicate id AND (if it were unique) a broken reference
	var bad2: Dictionary = bad.duplicate(true)
	bad2["id"] = "mon_broken"
	bad2["ai"] = "berserk"
	mons.monsters.append(bad2)
	var f := FileAccess.open(dir + "/monsters.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(mons))
	f.close()
	var broken := ContentDB.load_dir(dir)
	var all := "\n".join(broken.errors)
	check(all.contains("duplicate id 'mon_corrupted_slime'"), "duplicate id reported: " + all)
	check(all.contains("drop_table 'drop_missing' not found"), "missing reference reported")
	check(all.contains("unknown ai 'berserk'"), "bad enum reported")


func test_nav_grid_paths_around_walls() -> void:
	var g := NavGrid.new(10, 10)
	g.block_rect(Rect2i(5, 0, 1, 8))   # wall x=5, open at y=8..9
	g.rebuild()
	check(not g.is_walkable_circle(Vector2(5.5, 3.0), 0.25), "inside wall blocked")
	check(not g.is_walkable_circle(Vector2(4.85, 3.0), 0.25), "circle touching wall blocked")
	check(g.is_walkable_circle(Vector2(4.6, 3.0), 0.25), "clear of wall walkable")
	check(not g.is_walkable_circle(Vector2(0.1, 3.0), 0.25), "map edge blocked")
	var path := g.find_path(Vector2(2.5, 2.5), Vector2(8.5, 2.5), 0.25)
	check(path.size() >= 2, "needs a detour: %s" % str(path))
	var prev := Vector2(2.5, 2.5)
	var ok := true
	for p in path:
		if not g.has_clear_line(prev, p, 0.25):
			ok = false
		prev = p
	check(ok, "every path segment is walkable")
	near(path[path.size() - 1].distance_to(Vector2(8.5, 2.5)), 0.0, 0.01, "ends at goal")
	var slid := g.move(Vector2(4.6, 3.0), Vector2(1.0, 0.5), 0.25)
	check(slid.x <= 4.75 + 0.001 and slid.y > 3.3, "slides along the wall: %s" % str(slid))
	var to_blocked := g.find_path(Vector2(2.5, 2.5), Vector2(5.5, 4.5), 0.25)
	check(not to_blocked.is_empty() and not g.is_blocked_cell(NavGrid.cell_of(to_blocked[to_blocked.size() - 1])), "blocked goal moves to nearest open cell")


func test_combat_rules() -> void:
	var c: Dictionary = db.balance.combat
	var lim: Dictionary = db.balance.stat_limits
	var a := StatBlock.new({"atk": 20, "hit": 10, "crit": 0, "crit_damage": 1.5, "aspd": 1.0}, lim)
	var d := StatBlock.new({"def": 0, "flee": 10, "max_hp": 50}, lim)
	near(CombatRules.hit_chance(a, d, c), 0.80, 1e-6, "equal hit/flee = base")
	var huge := StatBlock.new({"flee": 500}, lim)
	near(CombatRules.hit_chance(a, huge, c), float(c.hit_min), 1e-6, "hit clamps at minimum")
	near(CombatRules.expected_damage(a, StatBlock.new({"def": 100}, lim), c), 10.0, 1e-6, "def curve halves at def_constant")
	var r1 := CombatRules.resolve(a, d, c, _rng(7))
	var r2 := CombatRules.resolve(a, d, c, _rng(7))
	check(r1 == r2, "deterministic with same seed")
	var hits := 0
	var minimum := 1 << 30
	var maximum := 0
	var rng := _rng(42)
	for i in 4000:
		var r := CombatRules.resolve(a, d, c, rng)
		if r.result == CombatRules.HIT:
			hits += 1
			minimum = mini(minimum, int(r.damage))
			maximum = maxi(maximum, int(r.damage))
	near(hits / 4000.0, 0.80, 0.03, "observed hit rate")
	check(minimum >= 18 and maximum <= 22, "damage within +-10%%: %d..%d" % [minimum, maximum])
	var weak := StatBlock.new({"atk": 0, "hit": 999}, lim)
	eq(int(CombatRules.resolve(weak, d, c, _rng(1)).damage), 1, "minimum damage 1")
	var critter := StatBlock.new({"atk": 20, "hit": 0, "crit": 100, "crit_damage": 2.0}, lim)
	var rc := CombatRules.resolve(critter, StatBlock.new({"flee": 999}, lim), c, _rng(3))
	eq(rc.result, "crit", "crit ignores flee")
	check(int(rc.damage) >= 36, "crit multiplies damage")
	near(CombatRules.attack_interval(StatBlock.new({"aspd": 0.0}, lim)), 1.0 / float(lim.aspd[0]), 1e-6, "aspd clamped, no divide by zero")


func test_progression_levels_and_penalty() -> void:
	var r := Progression.add_exp(db, 1, 0, 31)
	eq(r.level, 1, "31 exp stays L1")
	r = Progression.add_exp(db, 1, 31, 1)
	eq(r.level, 2, "32 exp reaches L2")
	eq(r.exp, 0, "exp resets")
	r = Progression.add_exp(db, 1, 0, db.exp_to_next(1) + db.exp_to_next(2) + 5)
	eq(r.level, 3, "multi level-up")
	eq(r.levels_gained, 2, "levels gained")
	eq(r.exp, 5, "remainder kept")
	r = Progression.add_exp(db, 98, 0, 99999999)
	eq(r.level, 99, "caps at 99")
	eq(r.exp, 0, "no exp at max")
	eq(Progression.apply_death_penalty(db, 5, 3, 0.5), 0, "penalty never below 0")
	var cls: Dictionary = db.classes.cls_novice
	var s1 := StatBlock.for_class(cls, 1, db.balance.stat_limits)
	var s10 := StatBlock.for_class(cls, 10, db.balance.stat_limits)
	check(s10.get_int("max_hp") > s1.get_int("max_hp"), "HP grows with level")


func test_inventory_rules() -> void:
	var inv := Inventory.new(db, 4)
	eq(inv.add("itm_red_potion", 60), 0, "60 potions fit in 2 stacks")
	eq(inv.count("itm_red_potion"), 60, "count")
	eq(inv.free_slots(), 2, "two stacks used")
	eq(inv.add("itm_slime_gel", 300), 102, "overflow returned (2 slots x 99)")
	eq(inv.add("itm_unknown", 1), 1, "unknown item rejected")
	inv = Inventory.new(db, 6)
	inv.add("itm_red_potion", 10)
	eq(inv.split(0, 4), "", "split ok")
	eq(int(inv.get_slot(0).qty), 6, "split source")
	eq(int(inv.get_slot(1).qty), 4, "split target")
	check(inv.get_slot(0).uid != inv.get_slot(1).uid, "split creates a new uid")
	eq(inv.move(1, 0), "", "merge back")
	eq(int(inv.get_slot(0).qty), 10, "merged")
	check(inv.get_slot(1).is_empty(), "source emptied")
	inv.add("itm_sturdy_iron_sword", 1)
	var sword_slot := 1
	eq(inv.equip(sword_slot, 1), "level_too_low", "required level enforced")
	eq(inv.equip(sword_slot, 3), "", "equip at level 3")
	eq(float(inv.equipment_bonus().atk), 11.0, "bonus from equipped sword")
	eq(inv.equip(0, 3), "not_equipment", "potion not equipable")
	inv.add("itm_slime_gel", 99 * 5)
	eq(inv.unequip("main_hand"), "inventory_full", "unequip needs a free slot")
	var inv2 := Inventory.new(db, 6)
	inv2.add("itm_traveler_boots", 1, "rare")
	eq(inv2.equip(0, 1), "", "equip rare boots")
	eq(float(inv2.equipment_bonus().flee), roundf(3 * 1.3), "rarity multiplier")
	var s := Inventory.new(db, 6)
	s.add("itm_slime_gel", 5)
	s.add("itm_red_potion", 2)
	s.add("itm_slime_gel", 99)
	s.slots[4] = {"uid": s.new_uid(), "id": "itm_slime_gel", "qty": 3, "rarity": "common", "bound": false}
	s.sort()
	eq(str(s.get_slot(0).id), "itm_red_potion", "consumables before materials")
	eq(s.count("itm_slime_gel"), 107, "sort keeps quantities")
	eq(int(s.get_slot(1).qty), 99, "sort merges stacks")


func test_inventory_save_roundtrip_and_validation() -> void:
	var inv := Inventory.new(db, 8)
	inv.add("itm_red_potion", 7)
	inv.add("itm_padded_leather_gloves", 1, "epic")
	inv.equip(1, 1)
	var d := inv.to_dict()
	var back := Inventory.new(db, 8)
	var errs: Array = []
	back.load_dict(JSON.parse_string(JSON.stringify(d)), errs)
	check(errs.is_empty(), "clean load: %s" % str(errs))
	eq(back.count("itm_red_potion"), 7, "potions restored")
	eq(str(back.equipment.gloves.rarity), "epic", "equipped rarity restored")
	check(back.next_uid > int(back.equipment.gloves.uid), "uid counter ahead of every uid")
	# Tampered save: duplicated uid, impossible stack, unknown item, wrong slot.
	var bad := d.duplicate(true)
	bad.slots.append({"slot": 5, "uid": int(d.slots[0].uid), "id": "itm_red_potion", "qty": 7})
	bad.slots.append({"slot": 6, "uid": 900, "id": "itm_red_potion", "qty": 5000})
	bad.slots.append({"slot": 7, "uid": 901, "id": "itm_hacked", "qty": 1})
	bad.equipment["boots"] = {"uid": 902, "id": "itm_red_potion", "qty": 1}
	var t := Inventory.new(db, 8)
	var e2: Array = []
	t.load_dict(bad, e2)
	eq(t.count("itm_red_potion"), 7, "duplicated / impossible stacks dropped")
	check(not t.equipment.has("boots"), "potion cannot sit in boots slot")
	eq(e2.size(), 4, "four problems reported: %s" % str(e2))


func test_loot_rarity_distribution_and_separate_rolls() -> void:
	var rng := _rng(2024)
	var counts := {}
	var n := 200000
	for i in n:
		var r := LootRoller.roll_rarity(db, rng)
		counts[r] = int(counts.get(r, 0)) + 1
	var w: Dictionary = db.balance.rarity.weights
	near(float(counts.get("common", 0)) / n, float(w.common) / 100.0, 0.005, "common rate")
	near(float(counts.get("uncommon", 0)) / n, float(w.uncommon) / 100.0, 0.005, "uncommon rate")
	near(float(counts.get("rare", 0)) / n, float(w.rare) / 100.0, 0.003, "rare rate")
	near(float(counts.get("epic", 0)) / n, float(w.epic) / 100.0, 0.002, "epic rate")
	var kills := 20000
	var equip_drops := 0
	var gel := 0
	for i in kills:
		for d in LootRoller.roll(db, "drop_corrupted_slime", rng):
			if db.is_equipment(str(d.id)):
				equip_drops += 1
			elif d.id == "itm_slime_gel":
				gel += 1
	near(float(equip_drops) / kills, 0.06, 0.006, "equipment drop chance independent of rarity")
	near(float(gel) / kills, 0.55, 0.015, "gel chance")
	var none := 0
	for i in 2000:
		none += LootRoller.roll(db, "drop_corrupted_slime", rng, 0.0).size()
	eq(none, 0, "drop rate 0 drops nothing")
