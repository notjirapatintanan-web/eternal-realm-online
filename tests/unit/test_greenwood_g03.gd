extends TestCase
## Greenwood Village G03 (NPCs, shops, teleport, Training Ground slimes, closed
## portals, minimap data) and the engine-side asset fixes (water layer, ground
## variety, bridge front parapet, larger houses).

const MAP_ID := "map_greenwood_village"


func _db() -> ContentDB:
	return ContentDB.load_dir()


func _sim(seed_value: int = 21) -> WorldSim:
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


func _npc(s: WorldSim, def_id: String) -> SimEntity:
	for e: SimEntity in s.entities.values():
		if e.kind == SimEntity.NPC and e.def_id == def_id:
			return e
	return null


## Put the player on a walkable spot right next to an NPC.
func _stand_next_to(s: WorldSim, n: SimEntity) -> void:
	for off: Vector2 in [Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p := n.pos + off
		if s.map.nav.is_walkable_circle(p, s.player.radius):
			s.player.pos = p
			return


func _monsters(s: WorldSim) -> Array[SimEntity]:
	var out: Array[SimEntity] = []
	for e: SimEntity in s.entities.values():
		if e.kind == SimEntity.MONSTER:
			out.append(e)
	return out


func test_content_valid_and_all_roles_placed() -> void:
	var db := _db()
	eq(db.errors.size(), 0, "content has no errors: %s" % str(db.errors))
	var s := _sim()
	var layout: Dictionary = JsonUtil.read_dict("res://maps/greenwood_village/greenwood_village_001.layout.json", [])
	var roles := {}
	for e: SimEntity in s.entities.values():
		if e.kind == SimEntity.NPC:
			roles[str(db.npcs[e.def_id].get("role", ""))] = e
			var c := Vector2i(e.pos.floor())
			check(s.map.nav.is_blocked_cell(c), "%s occupies its cell" % e.def_id)
	for n in layout.get("npcs", []):
		check(roles.has(str(n.id)), "layout role %s has an NPC" % n.id)
		if roles.has(str(n.id)):
			var pos: Vector2 = (roles[str(n.id)] as SimEntity).pos
			eq(Vector2i(pos.floor()), Vector2i(int(n.tile[0]), int(n.tile[1])), "%s stands on its layout marker" % n.id)
	for id in db.npcs:
		var rec: Dictionary = db.npcs[id]
		check(not (rec.get("dialogue", []) as Array).is_empty(), "%s has dialogue" % id)
		check(rec.get("visual_asset") == null, "%s claims no NPC art (placeholder shown)" % id)


func test_shop_buy_rules() -> void:
	var s := _sim()
	var lysa := _npc(s, "npc_potion_merchant")
	check(lysa != null, "potion merchant placed")
	eq(s.cmd_shop_buy(lysa.id, "itm_red_potion", 1).error, "too_far", "trading needs the NPC in range")
	_stand_next_to(s, lysa)
	s.character.gold = 0
	eq(s.cmd_shop_buy(lysa.id, "itm_red_potion", 1).error, "not_enough_gold", "no gold, no potion")
	s.character.gold = 200
	var before := s.inventory.count("itm_red_potion")
	check(s.cmd_shop_buy(lysa.id, "itm_red_potion", 2).ok, "buy 2 red potions")
	eq(s.inventory.count("itm_red_potion"), before + 2, "+2 potions")
	eq(int(s.character.gold), 100, "200 - 2 x 50")
	eq(s.cmd_shop_buy(lysa.id, "itm_sturdy_iron_sword", 1).error, "not_sold_here", "item from another shop refused")
	eq(s.cmd_shop_buy(lysa.id, "itm_red_potion", 0).error, "invalid_amount", "qty 0 refused")
	eq(s.cmd_shop_buy(lysa.id, "itm_red_potion", 500).error, "invalid_amount", "qty over the trade limit refused")
	var bram := _npc(s, "npc_village_guide")
	_stand_next_to(s, bram)
	eq(s.cmd_shop_buy(bram.id, "itm_red_potion", 1).error, "unknown_service", "Old Bram is not a merchant")
	# Full bag: nothing is taken.
	var garrick := _npc(s, "npc_blacksmith")
	_stand_next_to(s, garrick)
	s.character.gold = 100000
	while s.inventory.first_empty() >= 0:
		s.inventory.add("itm_rusty_dagger", 1)
	var g0 := int(s.character.gold)
	eq(s.cmd_shop_buy(garrick.id, "itm_kite_shield", 1).error, "inventory_full", "full bag refused")
	eq(int(s.character.gold), g0, "gold unchanged after a refused buy")


func test_shop_sell_rules() -> void:
	var s := _sim()
	var odda := _npc(s, "npc_general_merchant")
	_stand_next_to(s, odda)
	s.character.gold = 0
	s.inventory.add("itm_slime_gel", 5)
	var gel := -1
	for i in s.inventory.capacity():
		if str(s.inventory.get_slot(i).get("id", "")) == "itm_slime_gel":
			gel = i
	check(s.cmd_shop_sell(odda.id, gel, 2).ok, "sell 2 slime gel")
	eq(int(s.character.gold), 6, "2 x 3 gold")
	eq(s.inventory.count("itm_slime_gel"), 3, "3 gel left")
	eq(s.cmd_shop_sell(odda.id, gel, 9).error, "invalid_amount", "cannot sell more than the stack")
	s.inventory.add("itm_rusty_key", 1)
	var key := -1
	for i in s.inventory.capacity():
		if str(s.inventory.get_slot(i).get("id", "")) == "itm_rusty_key":
			key = i
	eq(s.cmd_shop_sell(odda.id, key, 1).error, "cannot_sell", "quest items cannot be sold")
	var r := s.db.sell_price({"id": "itm_rusty_dagger", "qty": 1, "rarity": "rare", "bound": false})
	eq(r, 50, "rare dagger sells for 20 x 2.5")
	eq(s.db.sell_price({"id": "itm_novice_iron_sword", "qty": 1, "rarity": "common", "bound": true}), 0, "bound starter sword is worthless to merchants")
	# no buy-low / sell-high loop in any shop
	for sid in s.db.shops:
		for e in s.db.shops[sid].stock:
			check(int(e.price) > s.db.sell_price({"id": e.item, "qty": 1, "rarity": "common"}), "%s %s buy > sell" % [sid, e.item])


func test_teleport_master() -> void:
	var s := _sim()
	var seren := _npc(s, "npc_teleport_master")
	_stand_next_to(s, seren)
	s.character.gold = 10
	eq(s.cmd_teleport(seren.id, "tp_outskirts").error, "not_enough_gold", "20 gold needed")
	eq(s.cmd_teleport(seren.id, "tp_mystic_forest").error, "portal_closed", "Mystic Forest destination disabled")
	eq(s.cmd_teleport(seren.id, "tp_nowhere").error, "invalid_target", "unknown destination refused")
	s.character.gold = 50
	check(s.cmd_teleport(seren.id, "tp_outskirts").ok, "teleport to the Outskirts")
	eq(s.map.id, "map_greenwood_outskirts", "now in the Outskirts")
	eq(int(s.character.gold), 30, "50 - 20")


func test_training_ground_slimes_stay_out_of_town() -> void:
	var s := _sim()
	var mons := _monsters(s)
	eq(mons.size(), 6, "6 slimes (3 markers x 2)")
	var tg := Rect2(5, 40, 14, 7)
	for m in mons:
		check(tg.has_point(m.pos), "slime %d spawned in the Training Ground (%s)" % [m.id, m.pos])
		check(not s.map.is_safe_at(m.pos), "slime not in a safe zone")
	# Provoke one, then flee over the bridge into the village.
	var m0 := mons[0]
	s.player.pos = m0.pos + Vector2(0.9, 0)
	if not s.map.nav.is_walkable_circle(s.player.pos, s.player.radius):
		s.player.pos = m0.pos + Vector2(0, 0.9)
	check(s.cmd_attack(m0.id).ok, "attack a slime")
	_run(s, 3.0, func() -> bool: return m0.ai_state == "chase")
	s.cmd_move(Vector2(23.5, 30.5))
	var seen := {"left": 0, "safe": 0}
	_run(s, 40.0, func() -> bool:
		for m in mons:
			if m.alive and not tg.has_point(m.pos):
				seen.left += 1
			if m.alive and s.map.is_safe_at(m.pos):
				seen.safe += 1
		return false)
	eq(int(seen.left), 0, "no slime ever left the Training Ground")
	eq(int(seen.safe), 0, "no slime ever entered the safe village")
	check(s.player.alive and s.player.pos.y < 35.0, "player escaped into the village")
	check(m0.ai_state in ["idle", "wander", "return"], "the slime gave up (%s)" % m0.ai_state)


func test_training_ground_full_combat_loop() -> void:
	var s := _sim(5)
	var m0 := _monsters(s)[0]
	s.player.pos = m0.pos + Vector2(0.9, 0)
	if not s.map.nav.is_walkable_circle(s.player.pos, s.player.radius):
		s.player.pos = m0.pos + Vector2(0, 0.9)
	var exp0 := int(s.character.exp)
	var evs := {"hit_player": false, "died": false, "respawned": false}
	s.cmd_attack(m0.id)
	for i in int(60.0 / s.tick_dt):
		s.advance(s.tick_dt)
		for ev in s.take_events():
			if str(ev.type) == "damage" and int(ev.dst) == s.player.id:
				evs.hit_player = true
			if str(ev.type) == "death" and int(ev.entity) == m0.id:
				evs.died = true
			if str(ev.type) == "respawn" and int(ev.entity) == m0.id:
				evs.respawned = true
		if not m0.alive and s.player.intent == "attack":
			s.cmd_stop()
		if bool(evs.respawned):
			break
		if s.player.hp < s.player.max_hp() / 3:
			s.player.hp = s.player.max_hp()   # keep the test about the slime, not about dying
	check(bool(evs.hit_player), "slime fought back")
	check(bool(evs.died), "slime killed")
	check(int(s.character.exp) > exp0 or s.player.level > 1, "EXP gained")
	check(bool(evs.respawned), "slime respawned (12 s)")
	check(Rect2(5, 40, 14, 7).has_point(m0.pos), "respawned inside the Training Ground")


func test_closed_portal_notice() -> void:
	var s := _sim()
	eq(s.map.closed_portals.size(), 2, "two disabled layout portals")
	s.player.pos = Vector2(35.5, 43.5)   # clear of Seren's cell (35,42)
	s.cmd_move(Vector2(35.5, 44.5))
	var notices := {"n": 0}
	for i in int(4.0 / s.tick_dt):
		s.advance(s.tick_dt)
		for ev in s.take_events():
			if str(ev.type) == "portal_closed":
				notices.n += 1
				eq(str(ev.portal), "mystic_forest", "Mystic Forest notice")
	eq(int(notices.n), 1, "one notice per visit")
	eq(s.map.id, MAP_ID, "closed portal does not change map")


func test_asset_fix_layers_in_map_data() -> void:
	var raw: Dictionary = _db().maps[MAP_ID]
	var wl: Dictionary = raw.get("water_layer", {})
	check(ResourceLoader.exists(str(wl.get("texture", ""))), "water texture exists")
	var rows: Array = raw.terrain_rows
	var water := 0
	for y in rows.size():
		for x in str(rows[y]).length():
			water += 1 if str(rows[y])[x] in ["w", "b"] else 0
	eq((wl.get("cells", []) as Array).size(), water, "every river cell has water surface")
	var cells: Array = raw.ground_layer.cells
	eq(int(cells[37][10]), -1, "mid-river cells have no tile (water shows through)")
	check(int(cells[35][10]) >= 0, "north bank keeps the owner's bank tiles")
	var flips := 0
	var tints := {}
	for t in raw.ground_layer.tiles:
		flips += 1 if bool(t.get("flip", false)) else 0
		tints[float(t.get("tint", 1.0))] = true
	check(flips > 0, "mirrored ground variants used")
	check(tints.size() > 3, "brightness-matched variants used")
	var objs := {}
	for o in raw.objects:
		objs[str(o.id)] = o
	for h in ["house_01", "house_02", "house_03", "house_04"]:
		eq(int(objs[h].footprint[2]) * int(objs[h].footprint[3]), 25, "%s footprint 5x5" % h)
	check(objs.has("stone_bridge_front"), "bridge front parapet layer placed")
	var bank := 0
	for id in objs:
		bank += 1 if str(id).begins_with("bank_decor_") else 0
	check(bank > 10, "south bank lined with decor (%d)" % bank)


func test_bridge_front_parapet_covers_deck_only() -> void:
	var raw: Dictionary = _db().maps[MAP_ID]
	var rec: Dictionary = {}
	for o in raw.objects:
		if str(o.id) == "stone_bridge_front":
			rec = o
	var p := EnvProp.new()
	check(p.setup(rec), "front layer set up")
	eq(p.relation_of(Vector2(23.8, 37.5)), -1, "player on the deck is behind the parapet (parapet drawn over)")
	eq(p.relation_of(Vector2(23.5, 41.5)), 1, "player south of the bridge is in front")
	eq(p.relation_of(Vector2(23.5, 33.5)), -1, "player north of the bridge is behind")
	p.free()


func test_minimap_marker_colors_by_role() -> void:
	var db := _db()
	eq(GameHud.Minimap.marker_color(db.npcs["npc_potion_merchant"]), GameHud.Minimap.MARK_SHOP, "merchant = shop marker")
	eq(GameHud.Minimap.marker_color(db.npcs["npc_teleport_master"]), GameHud.Minimap.MARK_SERVICE, "teleport = service marker")
	eq(GameHud.Minimap.marker_color(db.npcs["npc_village_guard"]), GameHud.Minimap.MARK_NPC, "guard = plain NPC marker")
