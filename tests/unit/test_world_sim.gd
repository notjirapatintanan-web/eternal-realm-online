extends TestCase
## Phase 02 authoritative simulation (WorldSim): the same class the zone server
## will run. Scenarios are driven only through cmd_* intents, like a client.


func _sim(seed_value: int = 1234, db: ContentDB = null) -> WorldSim:
	var d := db if db != null else ContentDB.load_dir()
	var s := WorldSim.new(d, seed_value)
	s.load_character(WorldSim.new_character_data(d, "Tester"))
	return s


## Runs ticks until pred() is true or max_seconds pass. Returns events seen.
func _run(s: WorldSim, max_seconds: float, pred: Callable) -> Array:
	var evs: Array = []
	var n := int(max_seconds / s.tick_dt)
	for i in n:
		s.tick()
		evs.append_array(s.take_events())
		if pred.call():
			break
	return evs


func _types(evs: Array, t: String) -> Array:
	return evs.filter(func(e: Dictionary) -> bool: return e.type == t)


func _go_to_outskirts(s: WorldSim) -> void:
	s.cmd_move(Vector2(23.5, 47.7))   # South Entrance prototype link (over the bridge)
	_run(s, 60.0, func() -> bool: return s.map.id == "map_greenwood_outskirts")


func _nearest_slime(s: WorldSim) -> SimEntity:
	var best: SimEntity = null
	for e: SimEntity in s.entities.values():
		if e.kind == SimEntity.MONSTER and e.alive and (best == null or e.pos.distance_to(s.player.pos) < best.pos.distance_to(s.player.pos)):
			best = e
	return best


func test_new_character_starts_in_village_equipped() -> void:
	var s := _sim()
	eq(s.map.id, "map_greenwood_village", "starting map")
	near(s.player.pos.distance_to(s.map.spawn_point("default")), 0.0, 0.01, "at default spawn")
	eq(s.player.level, 1, "level 1")
	eq(s.inventory.count("itm_red_potion"), 5, "5 starting potions")
	eq(str(s.inventory.equipment.main_hand.id), "itm_novice_iron_sword", "sword equipped")
	eq(str(s.inventory.equipment.chest.id), "itm_worn_leather_coat", "coat equipped")
	eq(s.player.stats.get_int("atk"), 15, "atk = base 9 + sword 6")
	eq(s.player.hp, s.player.max_hp(), "full HP")
	var npcs := 0
	for e: SimEntity in s.entities.values():
		npcs += 1 if e.kind == SimEntity.NPC else 0
	eq(npcs, 11, "11 NPCs placed (10 layout roles + Sister Maren)")
	eq(s.cmd_attack(999).error, "invalid_target", "unknown target rejected")


func test_click_move_paths_around_props_and_portal_changes_map() -> void:
	var s := _sim()
	var hits := {"blocked": 0, "samples": 0}   # dict: lambdas capture locals by value
	s.cmd_move(Vector2(17.0, 9.5))   # blacksmith (13..20, 12..17) and its fence-line are in the way
	var evs := _run(s, 30.0, func() -> bool:
		hits.samples += 1
		if not s.map.nav.is_walkable_circle(s.player.pos, s.player.radius - 0.01):
			hits.blocked += 1
		return s.player.intent == "")
	check(int(hits.samples) > 30, "position sampled while walking (%d)" % int(hits.samples))
	eq(int(hits.blocked), 0, "never inside a blocked cell")
	near(s.player.pos.distance_to(Vector2(17.0, 9.5)), 0.0, 0.15, "arrived at click point")
	_go_to_outskirts(s)
	eq(s.map.id, "map_greenwood_outskirts", "portal took us to the field")
	near(s.player.pos.distance_to(s.map.spawn_point("from_village")), 0.0, 0.01, "arrived at from_village spawn")
	var mons := 0
	for e: SimEntity in s.entities.values():
		mons += 1 if e.kind == SimEntity.MONSTER else 0
	eq(mons, 10, "10 slimes spawned from data")
	check(evs.size() >= 0, "events drained")


func test_keyboard_movement_blocked_by_prop() -> void:
	var s := _sim()
	# Village well footprint covers cells (23..24, 21..22). Walk north into it.
	s.player.pos = Vector2(23.5, 24.5)
	s.cmd_set_input(Vector2(0, -1))
	_run(s, 3.0, func() -> bool: return false)
	check(s.player.pos.y >= 23.0 + s.player.radius - 0.01, "stopped at the well: y=%.3f" % s.player.pos.y)
	s.cmd_set_input(Vector2.ZERO)


func test_combat_kill_rewards_and_respawn() -> void:
	var s := _sim(77)
	_go_to_outskirts(s)
	var slime := _nearest_slime(s)
	eq(slime.ai_state in ["idle", "wander"], true, "passive slime not chasing before being hit")
	eq(s.cmd_attack(slime.id).ok, true, "attack accepted")
	var gold0 := int(s.character.gold)
	var evs := _run(s, 40.0, func() -> bool: return not slime.alive)
	check(not slime.alive, "slime killed")
	var attacks := _types(evs, "attack").filter(func(e: Dictionary) -> bool: return e.src == s.player.id)
	var dmg := _types(evs, "damage").filter(func(e: Dictionary) -> bool: return e.src == s.player.id)
	check(attacks.size() >= 3, "several swings (52 HP vs ~15 dmg)")
	eq(dmg.size(), attacks.size(), "one resolution per swing")
	var gap_ok := true
	for i in range(1, attacks.size()):
		if float(attacks[i].t) - float(attacks[i - 1].t) < CombatRules.attack_interval(s.player.stats) - s.tick_dt - 1e-4:
			gap_ok = false
	check(gap_ok, "attack interval (ASPD) enforced by the simulation")
	var chased := _types(evs, "ai").filter(func(e: Dictionary) -> bool: return e.entity == slime.id and e.state == "chase")
	check(not chased.is_empty(), "slime fought back after being hit")
	var xp := _types(evs, "exp")
	eq(xp.size(), 1, "one exp event")
	eq(int(xp[0].amount), 14, "slime EXP from data")
	var gold := int(s.character.gold) - gold0
	check(gold >= 2 and gold <= 6, "gold in [2, 6]: %d" % gold)
	eq(s.player.intent, "", "auto-attack stops when target dies")
	var respawn := _run(s, 14.0, func() -> bool: return slime.alive)
	check(slime.alive, "respawned")
	check(not _types(respawn, "respawn").is_empty(), "respawn event")
	eq(slime.hp, slime.max_hp(), "respawned at full HP")


func test_level_up_from_kills() -> void:
	var s := _sim(5)
	_go_to_outskirts(s)
	var kills := 0
	var levels: Array = []
	for k in 4:
		var m := _nearest_slime(s)
		s.cmd_attack(m.id)
		var evs := _run(s, 40.0, func() -> bool: return not m.alive)
		kills += 1 if not m.alive else 0
		levels.append_array(_types(evs, "level_up"))
		s.player.hp = s.player.max_hp()   # keep the test about EXP only
	eq(kills, 4, "four kills")
	eq(levels.size(), 1, "32 EXP for L2: level up after the 3rd kill")
	eq(s.player.level, 2, "level 2")
	eq(int(s.character.exp), 4 * 14 - 32, "remaining EXP")
	check(s.player.max_hp() > 70, "max HP grew")


func test_loot_pickup_is_atomic_and_never_duplicates() -> void:
	var s := _sim(9)
	_go_to_outskirts(s)
	s._spawn_loot({"id": "itm_slime_gel", "qty": 3, "rarity": "common"}, s.player.pos + Vector2(2, 0), s.player.id)
	var lid: int = s.loot.keys()[0]
	var before := s.inventory.count("itm_slime_gel")
	s.cmd_pickup(lid)
	_run(s, 6.0, func() -> bool: return not s.loot.has(lid))
	eq(s.inventory.count("itm_slime_gel"), before + 3, "picked up 3")
	eq(s.cmd_pickup(lid).error, "invalid_target", "second pickup rejected")
	var entry := {"id": lid, "item": {"id": "itm_slime_gel", "qty": 3}, "pos": s.player.pos, "owner": s.player.id, "protect_until": 0.0, "expires": 999.0}
	s._pickup(entry)
	eq(s.inventory.count("itm_slime_gel"), before + 3, "replayed pickup adds nothing")
	# Expiry
	s._spawn_loot({"id": "itm_red_potion", "qty": 1, "rarity": "common"}, s.player.pos + Vector2(5, 0), s.player.id)
	var evs := _run(s, 61.0, func() -> bool: return s.loot.is_empty())
	check(s.loot.is_empty(), "ground item expires")
	check(not _types(evs, "loot_remove").filter(func(e: Dictionary) -> bool: return e.reason == "expired").is_empty(), "expiry event")


func test_full_inventory_leaves_rest_on_ground() -> void:
	var s := _sim(10)
	_go_to_outskirts(s)
	while s.inventory.first_empty() >= 0:
		s.inventory.add("itm_traveler_boots", 1)
	s._spawn_loot({"id": "itm_slime_gel", "qty": 2, "rarity": "common"}, s.player.pos, s.player.id)
	var lid: int = s.loot.keys()[0]
	s.cmd_pickup(lid)
	var evs := _run(s, 2.0, func() -> bool: return s.player.intent == "")
	check(s.loot.has(lid), "item stays on the ground")
	eq(int(s.loot[lid].item.qty), 2, "nothing lost")
	check(not _types(evs, "error").filter(func(e: Dictionary) -> bool: return e.error == "inventory_full").is_empty(), "inventory_full reported")


func test_aggressive_monster_leash_and_player_death() -> void:
	var db := ContentDB.load_dir()
	db.monsters["mon_corrupted_slime"]["ai"] = "aggressive"
	var s := _sim(31, db)
	_go_to_outskirts(s)
	var m := _nearest_slime(s)
	s.player.pos = m.pos + Vector2(1.5, 0)
	if not s.map.nav.is_walkable_circle(s.player.pos, s.player.radius):
		s.player.pos = m.pos + Vector2(0, 1.5)
	var evs := _run(s, 3.0, func() -> bool: return m.ai_state == "chase")
	eq(m.ai_state, "chase", "aggressive monster detects player in aggro range")
	# Leash: drag the player far away; the monster gives up and heals.
	m.hp = m.max_hp() - 10
	var far := Vector2(-1, -1)
	for cand in [Vector2(29.5, 2.5), Vector2(29.5, 25.5), Vector2(3.0, 25.0), Vector2(3.0, 2.0)]:
		if s.map.nav.is_walkable_circle(cand, s.player.radius) and cand.distance_to(m.home) > far.distance_to(m.home):
			far = cand
	check(far.distance_to(m.home) > float(db.monsters.mon_corrupted_slime.chase_range) + 1.0, "test setup: player beyond chase_range")
	s.player.pos = far
	evs = _run(s, 40.0, func() -> bool: return m.ai_state == "idle")
	check(not _types(evs, "ai").filter(func(e: Dictionary) -> bool: return e.entity == m.id and e.state == "return").is_empty(), "returned when beyond chase_range")
	eq(m.hp, m.max_hp(), "healed on return")
	check(m.pos.distance_to(m.home) < 0.5, "back home")
	# Death and respawn.
	s.character.exp = 10
	s.player.pos = m.pos + Vector2(0.8, 0)
	if not s.map.nav.is_walkable_circle(s.player.pos, s.player.radius):
		s.player.pos = m.pos + Vector2(0, 0.8)
	s.player.hp = 1
	evs = _run(s, 20.0, func() -> bool: return not s.player.alive)
	check(not s.player.alive, "player died")
	eq(int(s.character.exp), 10, "penalty 1% of 32 floors to 0 EXP lost at L1")
	eq(s.cmd_move(Vector2(5, 5)).error, "dead", "dead players cannot move")
	eq(s.cmd_respawn().ok, true, "respawn accepted")
	eq(s.map.id, "map_greenwood_village", "respawned in the village")
	eq(s.player.hp, roundi(s.player.max_hp() * 0.5), "respawn with 50% HP")


func test_items_potion_equip_drop_rules() -> void:
	var s := _sim(3)
	var potion := -1
	for i in s.inventory.capacity():
		if s.inventory.get_slot(i).get("id", "") == "itm_red_potion":
			potion = i
	eq(s.cmd_use_item(potion).error, "already_full", "no potion at full HP")
	s.player.hp = 10
	eq(s.cmd_use_item(potion).ok, true, "potion used")
	eq(s.player.hp, 55, "+45 HP")
	eq(s.inventory.count("itm_red_potion"), 4, "one consumed")
	eq(s.cmd_use_item(potion).error, "cooldown", "item cooldown enforced")
	s.inventory.add("itm_sturdy_iron_sword", 1)
	var sword := -1
	for i in s.inventory.capacity():
		if s.inventory.get_slot(i).get("id", "") == "itm_sturdy_iron_sword":
			sword = i
	eq(s.cmd_equip(sword).error, "level_too_low", "level check")
	s.player.level = 3
	eq(s.cmd_equip(sword).ok, true, "equip at level 3")
	eq(s.player.stats.get_int("atk"), 9 + 11, "atk uses new sword (class base at L1)")
	check(s.inventory.count("itm_novice_iron_sword") == 1, "old sword back in the bag")
	var old := -1
	for i in s.inventory.capacity():
		if s.inventory.get_slot(i).get("id", "") == "itm_novice_iron_sword":
			old = i
	eq(s.cmd_drop_item(old, 1).error, "bound", "bound items cannot be dropped")
	eq(s.cmd_unequip("main_hand").ok, true, "unequip")
	eq(s.player.stats.get_int("atk"), 9, "atk without weapon")


func test_save_roundtrip_and_tampered_save() -> void:
	var s := _sim(8)
	_go_to_outskirts(s)
	s.character.gold = 123
	s.inventory.add("itm_slime_gel", 7)
	s.player.hp = 33
	var data: Dictionary = JSON.parse_string(JSON.stringify(s.to_save()))
	var s2 := WorldSim.new(ContentDB.load_dir(), 1)
	var errs := s2.load_character(data)
	check(errs.is_empty(), "clean load: %s" % str(errs))
	eq(s2.map.id, "map_greenwood_outskirts", "map restored")
	near(s2.player.pos.distance_to(s.player.pos), 0.0, 0.02, "position restored")
	eq(int(s2.character.gold), 123, "gold")
	eq(s2.player.hp, 33, "hp")
	eq(s2.inventory.count("itm_slime_gel"), 7, "items")
	var bad: Dictionary = data.duplicate(true)
	bad.character.level = 500
	bad.character.gold = -50
	bad.character.hp = 999999
	bad.character.map = "map_nowhere"
	bad.character.pos = [-40, 3]
	var s3 := WorldSim.new(ContentDB.load_dir(), 1)
	var errs3 := s3.load_character(bad)
	eq(s3.player.level, 99, "level clamped")
	eq(int(s3.character.gold), 0, "negative gold clamped")
	eq(s3.player.hp, s3.player.max_hp(), "hp clamped to max")
	eq(s3.map.id, "map_greenwood_village", "unknown map -> starting map")
	check(s3.map.nav.is_walkable_circle(s3.player.pos, s3.player.radius), "invalid position replaced")
	check(errs3.size() >= 2, "problems reported")


func test_simulation_is_deterministic() -> void:
	var logs: Array = []
	for run in 2:
		var s := _sim(4242)
		_go_to_outskirts(s)
		var m := _nearest_slime(s)
		s.cmd_attack(m.id)
		var evs := _run(s, 30.0, func() -> bool: return not m.alive)
		logs.append(JSON.stringify(evs))
	check(logs[0] == logs[1], "same seed + same intents = same events (server replay / tests)")
