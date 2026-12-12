class_name AnimationStateMachine
extends RefCounted
## Gameplay-facing animation state machine. Pure logic: it decides WHICH state
## and facing should be shown; the renderer decides HOW (frames, fallbacks).
##
## * Locomotion states (priority <= 1, looping) are a persistent "base" layer.
## * Actions (attack, hit, death, ...) play once and return to "next"
##   ("idle" means: return to the current locomotion state).
## * A request is accepted when the current state is locomotion, or the new
##   priority is higher, or the current state is interruptible and the new
##   priority is equal or higher.

signal state_changed(old_state: String, new_state: String)
signal facing_changed(old_dir: String, new_dir: String)

const LOCOMOTION_MAX_PRIORITY := 1

var states: Dictionary = {}
var current_state: String = "idle"
var locomotion_state: String = "idle"
var facing: String = Direction8.SE
var pending_facing := ""   ## facing asked for during a locked state, applied when it ends
var time_in_state: float = 0.0


func _init(definition: Dictionary = {}) -> void:
	states = definition.get("states", {})
	current_state = str(definition.get("default_state", "idle"))
	locomotion_state = current_state


func has_state(s: String) -> bool:
	return states.has(s)


func priority_of(s: String) -> int:
	return int(states.get(s, {}).get("priority", 0))


func is_locomotion(s: String) -> bool:
	var d: Dictionary = states.get(s, {})
	return bool(d.get("loop", false)) and int(d.get("priority", 0)) <= LOCOMOTION_MAX_PRIORITY


func is_dead() -> bool:
	return current_state == "death"


## Facing requests while a state with `lock_facing` plays (attacks, dodge) are
## kept and applied when that state ends, so a swing is never restarted in a
## new direction. `aim` = a NEW action aiming at its target (play_action).
func set_facing(dir: String, aim: bool = false) -> void:
	if not Direction8.is_valid(dir) or is_dead():
		return
	if not aim and is_facing_locked():
		pending_facing = dir
		return
	pending_facing = ""
	if dir == facing:
		return
	var old := facing
	facing = dir
	facing_changed.emit(old, dir)


func is_facing_locked() -> bool:
	return bool(states.get(current_state, {}).get("lock_facing", false))


## Base movement layer: idle / walk / run / sit.
func set_locomotion(s: String) -> bool:
	if not has_state(s) or not is_locomotion(s):
		return false
	locomotion_state = s
	if is_locomotion(current_state):
		_enter(s)
	return true


## One-shot or high priority state. Returns true if accepted.
func request(s: String) -> bool:
	if not has_state(s):
		return false
	if is_locomotion(s):
		return set_locomotion(s)
	if s == current_state and not bool(states[s].get("interruptible", true)):
		return false
	if can_interrupt_with(s):
		_enter(s)
		return true
	return false


func can_interrupt_with(s: String) -> bool:
	if is_locomotion(current_state):
		return true
	var cur_p := priority_of(current_state)
	var new_p := priority_of(s)
	if new_p > cur_p:
		return true
	return bool(states.get(current_state, {}).get("interruptible", true)) and new_p >= cur_p


## Called by the presentation layer (or a server timer) when a non-looping state ends.
func notify_finished(s: String) -> void:
	if s != current_state or is_locomotion(s):
		return
	var nxt = states.get(s, {}).get("next", "idle")
	if nxt == null:
		return  # terminal (death) until respawn
	if str(nxt) == "idle" or is_locomotion(str(nxt)):
		_enter(locomotion_state)
	else:
		_enter(str(nxt))


func force(s: String) -> void:
	if has_state(s):
		if is_locomotion(s):
			locomotion_state = s
		_enter(s)


func update(delta: float) -> void:
	time_in_state += delta


func _enter(s: String) -> void:
	if s == current_state:
		return
	var old := current_state
	current_state = s
	time_in_state = 0.0
	if pending_facing != "" and not is_facing_locked():
		var old_f := facing
		facing = pending_facing
		pending_facing = ""
		if old_f != facing:
			facing_changed.emit(old_f, facing)
	state_changed.emit(old, s)
