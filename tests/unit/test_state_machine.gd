extends TestCase


func _fsm() -> AnimationStateMachine:
	return AnimationStateMachine.new(GameData.animation_states)


func test_locomotion_switches() -> void:
	var f := _fsm()
	eq(f.current_state, "idle")
	check(f.set_locomotion("walk"), "walk accepted")
	eq(f.current_state, "walk")
	f.set_locomotion("idle")
	eq(f.current_state, "idle", "back to idle")


func test_attack_locks_and_returns_to_locomotion() -> void:
	var f := _fsm()
	f.set_locomotion("walk")
	check(f.request("attack_normal"), "attack accepted from walk")
	f.set_locomotion("idle")  # player stops while swinging
	eq(f.current_state, "attack_normal", "locomotion does not cut an attack")
	check(not f.request("attack_normal"), "attack cannot restart itself")
	f.notify_finished("attack_normal")
	eq(f.current_state, "idle", "returns to current locomotion")


func test_priorities() -> void:
	var f := _fsm()
	f.request("attack_normal")
	check(f.request("hit"), "hit (8) interrupts attack (5)")
	check(f.request("death"), "death interrupts hit")
	check(not f.request("hit"), "nothing interrupts death except respawn")
	check(f.request("respawn") == false, "respawn has lower priority than death -> must be forced")
	f.force("respawn")
	f.notify_finished("respawn")
	eq(f.current_state, "idle", "respawn -> idle")


func test_facing() -> void:
	var f := _fsm()
	var seen := []
	f.facing_changed.connect(func(a, b): seen.append([a, b]))
	f.set_facing("NW")
	f.set_facing("NW")
	f.set_facing("bogus")
	eq(seen.size(), 1, "one change event")
	eq(f.facing, "NW")
