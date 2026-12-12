class_name CombatRules
extends RefCounted
## Attack resolution. Formulas and constants come from balance.json "combat".
## Decoupled from animation and UI; the authoritative simulation (server) calls
## it, the client only displays the result. rng is injected so tests and
## replays are deterministic.

const MISS := "miss"
const HIT := "hit"
const CRIT := "crit"


static func hit_chance(att: StatBlock, def: StatBlock, c: Dictionary) -> float:
	var ch := float(c.get("hit_base", 0.8)) + (att.get_stat("hit") - def.get_stat("flee")) * float(c.get("hit_per_point", 0.01))
	return clampf(ch, float(c.get("hit_min", 0.05)), float(c.get("hit_max", 0.95)))


static func crit_chance(att: StatBlock, c: Dictionary) -> float:
	return clampf(att.get_stat("crit") * float(c.get("crit_per_point", 0.01)), 0.0, float(c.get("crit_max", 0.5)))


## Damage before randomness: atk scaled by the defence curve def_k / (def_k + def).
static func expected_damage(att: StatBlock, def: StatBlock, c: Dictionary) -> float:
	var k := maxf(1.0, float(c.get("def_constant", 100.0)))
	return att.get_stat("atk") * k / (k + maxf(0.0, def.get_stat("def")))


## Returns {"result": miss|hit|crit, "damage": int}.
static func resolve(att: StatBlock, def: StatBlock, c: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var is_crit := rng.randf() < crit_chance(att, c)
	if not (is_crit and bool(c.get("crit_ignores_flee", true))):
		if rng.randf() >= hit_chance(att, def, c):
			return {"result": MISS, "damage": 0}
	var v := float(c.get("damage_variance", 0.1))
	var raw := expected_damage(att, def, c) * (1.0 + rng.randf_range(-v, v))
	if is_crit:
		raw *= maxf(1.0, att.get_stat("crit_damage"))
	var dmg := maxi(int(c.get("min_damage", 1)), roundi(raw))
	return {"result": CRIT if is_crit else HIT, "damage": dmg}


## Seconds between attacks (aspd = attacks per second, clamped by stat limits).
static func attack_interval(att: StatBlock) -> float:
	return 1.0 / maxf(0.05, att.get_stat("aspd"))
