class_name StatBlock
extends RefCounted
## Derived combat stats kept in separate layers (master spec section 12):
## base (class/level or monster record) + equipment + buff (+ debuff as negative
## buff) -> final, clamped by balance.stat_limits so nothing goes negative or
## divides by zero.

const KEYS: Array[String] = ["max_hp", "max_mp", "atk", "def", "hit", "flee", "crit", "crit_damage", "aspd", "attack_range", "move_speed"]

var base: Dictionary = {}
var equipment: Dictionary = {}
var buff: Dictionary = {}
var final: Dictionary = {}
var limits: Dictionary = {}


func _init(p_base: Dictionary = {}, p_limits: Dictionary = {}) -> void:
	base = p_base.duplicate()
	limits = p_limits
	recompute()


## Class base stats at a base level: base + growth * (level - 1).
static func for_class(cls: Dictionary, level: int, p_limits: Dictionary) -> StatBlock:
	var b: Dictionary = cls.get("base", {})
	var g: Dictionary = cls.get("growth", {})
	var out := {}
	for k in KEYS:
		if b.has(k) or g.has(k):
			out[k] = float(b.get(k, 0.0)) + float(g.get(k, 0.0)) * float(level - 1)
	return StatBlock.new(out, p_limits)


func set_equipment(bonus: Dictionary) -> void:
	equipment = bonus.duplicate()
	recompute()


func set_buff(bonus: Dictionary) -> void:
	buff = bonus.duplicate()
	recompute()


func recompute() -> void:
	for k in KEYS:
		var v := float(base.get(k, 0.0)) + float(equipment.get(k, 0.0)) + float(buff.get(k, 0.0))
		var lim: Array = limits.get(k, [])
		if lim.size() == 2:
			v = clampf(v, float(lim[0]), float(lim[1]))
		final[k] = v


func get_stat(k: String) -> float:
	return float(final.get(k, 0.0))


## Integer view for UI and HP/MP pools.
func get_int(k: String) -> int:
	return roundi(get_stat(k))
