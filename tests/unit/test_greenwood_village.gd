extends TestCase
## Greenwood Village G02: the playable map built from the owner's layout
## (05_Map_Layout.json) and the processed environment art (G01).

const MAP_ID := "map_greenwood_village"


func _db() -> ContentDB:
	return ContentDB.load_dir()


func _map() -> MapDef:
	return MapDef.from_dict(_db().maps[MAP_ID])


func _sim(seed_value: int = 11) -> WorldSim:
	var db := _db()
	var s := WorldSim.new(db, seed_value)
	s.load_character(WorldSim.new_character_data(db, "Tester"))
	return s


func _run(s: WorldSim, max_seconds: float, pred: Callable) -> void:
	for i in int(max_seconds / s.tick_dt):
		s.advance(s.tick_dt)
		s.take_events()
		if pred.call():
			return


func test_map_matches_owner_layout() -> void:
	var raw: Dictionary = _db().maps[MAP_ID]
	var m := _map()
	eq(m.width, 48, "48 wide")
	eq(m.height, 48, "48 high")
	eq(str(raw.get("layout_id", "")), "greenwood_village_001", "built from greenwood_village_001")
	eq(m.revision, 3, "map revision 3 (G03: houses 5x5, trees moved)")
	var layout: Dictionary = JsonUtil.read_dict("res://maps/greenwood_village/greenwood_village_001.layout.json", [])
	var lrows: Array = layout.get("collision_rows", [])
	var rows: Array = raw.get("collision_rows", [])
	eq(rows.size(), 48, "48 collision rows")
	# Allowed differences = cells named in layout_overrides.json (bridge edges,
	# resized houses' new footprints, moved trees' old + new cells).
	var ov: Dictionary = JsonUtil.read_dict("res://maps/greenwood_village/layout_overrides.json", [])
	var allowed := {}
	for c in ov.get("cells", []):
		var r: Array = c.rect
		for yy in range(int(r[1]), int(r[1]) + int(r[3])):
			for xx in range(int(r[0]), int(r[0]) + int(r[2])):
				allowed[Vector2i(xx, yy)] = true
	var lobj := {}
	for o in layout.get("objects", []):
		lobj[str(o.id)] = o.footprint
	var obj_ov: Dictionary = ov.get("objects", {})
	for oid in obj_ov:
		var nf: Array = obj_ov[oid].footprint
		var of: Dictionary = lobj[oid]
		for rr: Array in [nf, [of.x, of.y, of.width, of.height]]:
			for yy in range(int(rr[1]), int(rr[1]) + int(rr[3])):
				for xx in range(int(rr[0]), int(rr[0]) + int(rr[2])):
					allowed[Vector2i(xx, yy)] = true
	var diffs := 0
	var bad := 0
	for y in 48:
		for x in 48:
			if str(lrows[y])[x] != str(rows[y])[x]:
				diffs += 1
				bad += 0 if allowed.has(Vector2i(x, y)) else 1
	eq(bad, 0, "only documented override cells differ from the owner's layout")
	check(diffs >= 10, "bridge edges + documented object changes differ (%d cells)" % diffs)
	eq(m.spawn_point("default"), Vector2(24.5, 27.5), "player spawn from layout [24,27]")
	var ids: Array = []
	for o in m.objects:
		ids.append(str(o.id))
	for want in ["class_trainer", "ancient_shrine", "blacksmith", "potion_shop", "market", "merchant", "warehouse", "tavern", "village_well", "north_gate", "south_gate", "stone_bridge"]:
		check(ids.has(want), "object %s placed" % want)


func test_every_object_uses_processed_official_art() -> void:
	for o in _map().objects:
		var tex := str(o.get("texture", ""))
		check(tex.begins_with("res://assets/environments/greenwood_village/"), "%s art from the Greenwood pack" % o.id)
		check(not tex.contains("/source/"), "%s does not use the raw source sheet" % o.id)
		check(ResourceLoader.exists(tex), "%s texture exists" % o.id)
	var raw: Dictionary = _db().maps[MAP_ID]
	var gl: Dictionary = raw.get("ground_layer", {})
	check(ResourceLoader.exists(str(gl.get("atlas", ""))), "ground atlas exists")
	eq((gl.get("cells", []) as Array).size(), 48, "ground cells for every row")


func test_collision_buildings_water_bridge() -> void:
	var m := _map()
	for o in m.objects:
		if bool(o.get("blocks", false)):
			var fp := MapDef._rect(o.footprint)
			for y in range(int(fp.position.y), int(fp.end.y)):
				for x in range(int(fp.position.x), int(fp.end.x)):
					check(m.nav.is_blocked_cell(Vector2i(x, y)), "%s footprint cell %d,%d blocked" % [o.id, x, y])
	for x in 48:
		for y in range(35, 40):
			var on_deck := (x == 23 or x == 24)
			eq(m.nav.is_blocked_cell(Vector2i(x, y)), not on_deck, "river cell %d,%d %s" % [x, y, "walkable (bridge deck)" if on_deck else "blocked"])
	check(m.nav.is_blocked_cell(Vector2i(0, 10)) and m.nav.is_blocked_cell(Vector2i(47, 10)), "map border blocked")
	check(not m.nav.is_walkable_circle(Vector2(24.5, -0.1), 0.25), "cannot leave through the closed north gate")


func test_reachability_of_markers() -> void:
	var m := _map()
	var raw: Dictionary = _db().maps[MAP_ID]
	var from := m.spawn_point("default")
	var targets: Array = []
	for n in raw.get("npc_markers", []):
		targets.append(MapDef._v2(n.tile) + Vector2(0.5, 0.5))
	for s in raw.get("monster_spawn_markers", []):
		targets.append(MapDef._v2(s.tile) + Vector2(0.5, 0.5))
	for p in raw.get("portal_markers", []):
		targets.append(MapDef._v2(p.tile) + Vector2(0.5, 0.5))
	targets.append(Vector2(23.5, 37.5))   # bridge
	targets.append(Vector2(23.5, 47.5))   # south entrance
	for t: Vector2 in targets:
		var path := m.nav.find_path(from, t, 0.25)
		check(not path.is_empty(), "path from spawn to %s" % t)
		if not path.is_empty():
			check(path[path.size() - 1].distance_to(t) < 1.6, "path ends next to %s (got %s)" % [t, path[path.size() - 1]])


func test_portals_disabled_and_legacy_link() -> void:
	var raw: Dictionary = _db().maps[MAP_ID]
	var markers: Array = raw.get("portal_markers", [])
	eq(markers.size(), 2, "two layout portals")
	for p in markers:
		check(not bool(p.enabled), "layout portal %s stays disabled" % p.id)
	var m := _map()
	eq(m.portals.size(), 1, "only the documented prototype link is a live portal")
	eq(str(m.portals[0].to_map), "map_greenwood_outskirts", "link keeps the slime field reachable")
	eq(m.portal_at(Vector2(35.5, 44.5)), {}, "mystic forest marker is not a portal")
	eq(m.portal_at(Vector2(24.5, 1.5)), {}, "forgotten mine marker is not a portal")


func test_safe_zones_by_position() -> void:
	var m := _map()
	check(m.is_safe_at(Vector2(24.5, 27.5)), "town square is safe")
	check(not m.is_safe_at(Vector2(10.5, 43.5)), "training ground is not safe")
	check(not m.is_safe_at(Vector2(30.5, 44.5)), "south bank outside the safe zone")


func test_walk_spawn_over_bridge_to_field() -> void:
	var s := _sim()
	s.cmd_move(Vector2(23.5, 47.7))
	var seen := {"inside": 0, "river_samples": 0, "on_deck": 0}   # dict: lambdas capture locals by value
	_run(s, 60.0, func() -> bool:
		if s.map.id != MAP_ID:
			return true
		if not s.map.nav.is_walkable_circle(s.player.pos, s.player.radius - 0.01):
			seen.inside += 1
		if s.player.pos.y > 35.0 and s.player.pos.y < 40.0:
			seen.river_samples += 1
			if s.player.pos.x > 23.0 and s.player.pos.x < 25.0:
				seen.on_deck += 1
		return false)
	eq(int(seen.inside), 0, "never inside a blocked cell")
	check(int(seen.river_samples) > 0, "walked across the river rows")
	eq(int(seen.on_deck), int(seen.river_samples), "every river-row sample was on the bridge deck")
	eq(s.map.id, "map_greenwood_outskirts", "South Entrance link -> Outskirts")
	s.cmd_move(Vector2(0.4, 12.0))
	_run(s, 30.0, func() -> bool: return s.map.id == MAP_ID)
	eq(s.map.id, MAP_ID, "back to the village")
	near(s.player.pos.distance_to(Vector2(23.5, 45.5)), 0.0, 0.01, "arrives at the South Entrance")


func test_old_save_position_dropped_after_layout_change() -> void:
	var db := _db()
	var data := WorldSim.new_character_data(db, "Old")
	data.character.map = MAP_ID
	data.character.pos = [11.5, 13.5]    # rev-1 (24x24) coordinates
	var s := WorldSim.new(db, 1)
	var errs := s.load_character(data)
	eq(s.player.pos, Vector2(24.5, 27.5), "old position replaced by the spawn")
	check(errs.size() == 1 and str(errs[0]).contains("layout changed"), "reported once: %s" % str(errs))
	var s2 := WorldSim.new(db, 1)
	s2.load_character(WorldSim.new_character_data(db, "New"))
	var round_trip: Dictionary = JSON.parse_string(JSON.stringify(s2.to_save()))
	eq(int(round_trip.character.map_rev), 3, "saves record the map revision")
	var s3 := WorldSim.new(db, 1)
	eq(s3.load_character(round_trip).size(), 0, "current saves load without warnings")


func test_env_prop_depth_relation() -> void:
	var p := EnvProp.new()
	check(p.setup({"id": "t", "texture": "res://assets/environments/greenwood_village/buildings/gv_bld_blacksmith.png",
		"footprint": [13, 12, 7, 5], "sort": "footprint", "scale": 2.0, "pivot": [147, 251]}), "prop set up")
	eq(p.relation_of(Vector2(16.5, 18.0)), 1, "south of the footprint = in front")
	eq(p.relation_of(Vector2(21.0, 14.0)), 1, "east of the footprint = in front")
	eq(p.relation_of(Vector2(16.5, 11.0)), -1, "north = behind")
	eq(p.relation_of(Vector2(12.0, 14.0)), -1, "west = behind")
	eq(p.relation_of(Vector2(40.0, 40.0)), 0, "far away = default sort")
	p.free()
