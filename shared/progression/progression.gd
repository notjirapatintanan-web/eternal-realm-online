class_name Progression
extends RefCounted
## Base level / EXP rules (EXP table from data/content/exp_table.json).
## Job level arrives with the class system (Phase 04).


## Adds EXP and applies level-ups. Returns {"level", "exp", "levels_gained"}.
## At max level EXP stays 0 (nothing to fill).
static func add_exp(db: ContentDB, level: int, exp_now: int, amount: int) -> Dictionary:
	var lvl := clampi(level, 1, db.max_level())
	var e := maxi(0, exp_now) + maxi(0, amount)
	var gained := 0
	while lvl < db.max_level():
		var need := db.exp_to_next(lvl)
		if need <= 0 or e < need:
			break
		e -= need
		lvl += 1
		gained += 1
	if lvl >= db.max_level():
		e = 0
	return {"level": lvl, "exp": e, "levels_gained": gained}


## EXP lost on death: pct of the current level's requirement, never below 0 and
## never a level-down. Returns the new EXP value.
static func apply_death_penalty(db: ContentDB, level: int, exp_now: int, pct: float) -> int:
	var loss := floori(db.exp_to_next(level) * clampf(pct, 0.0, 1.0))
	return maxi(0, exp_now - loss)
