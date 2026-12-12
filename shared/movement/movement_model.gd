class_name MovementModel
extends RefCounted
## Movement intent -> velocity, in WORLD space (tiles/second on the ground plane).
## Independent of rendering and physics so a server can run the same rules.

var walk_speed: float = 1.3            ## tiles / s
var run_speed: float = 2.7
var acceleration: float = 20.0         ## tiles / s^2
var deceleration: float = 26.0
var arrive_distance: float = 0.06      ## tiles
var min_moving_speed: float = 0.1

var velocity := Vector2.ZERO           ## world tiles / s
var target := Vector2.ZERO
var has_target := false
var input_vector := Vector2.ZERO       ## world-space direction from keyboard (not normalised)
var running := false
var brake_at_target := true            ## false for intermediate path waypoints (no slow-down)


## Builds from data/config/movement.json (speeds there are SCREEN px/s along the
## SE diagonal at zoom 1; converted to world units with the iso projection).
static func from_config(cfg: Dictionary, iso: IsoProjection) -> MovementModel:
	var m := MovementModel.new()
	var px_per_tile := iso.world_to_screen_vector(Vector2.RIGHT).length()
	m.walk_speed = float(cfg.get("walk_speed", 135.0)) / px_per_tile
	m.run_speed = float(cfg.get("run_speed", 190.0)) / px_per_tile
	m.acceleration = float(cfg.get("acceleration", 1400.0)) / px_per_tile
	m.deceleration = float(cfg.get("deceleration", 1800.0)) / px_per_tile
	m.arrive_distance = float(cfg.get("arrive_distance", 4.0)) / px_per_tile
	m.min_moving_speed = float(cfg.get("min_moving_speed", 8.0)) / px_per_tile
	return m


func move_to(world_point: Vector2, brake: bool = true) -> void:
	target = world_point
	has_target = true
	brake_at_target = brake


func stop() -> void:
	has_target = false
	input_vector = Vector2.ZERO


func set_input(world_dir: Vector2) -> void:
	input_vector = world_dir
	if world_dir != Vector2.ZERO:
		has_target = false  # keyboard overrides click-to-move


func max_speed() -> float:
	return run_speed if running else walk_speed


## Returns the new velocity for this tick. position is world space.
func step(position: Vector2, delta: float) -> Vector2:
	var desired := Vector2.ZERO
	if input_vector != Vector2.ZERO:
		desired = input_vector.normalized() * max_speed()
	elif has_target:
		var to_target := target - position
		var dist := to_target.length()
		if dist <= arrive_distance:
			has_target = false
		else:
			# Slow down near the target so the walk does not overshoot.
			var stop_dist := (velocity.length() * velocity.length()) / (2.0 * deceleration)
			var spd: float = max_speed() if (dist > stop_dist or not brake_at_target) else maxf(min_moving_speed * 2.0, sqrt(2.0 * deceleration * dist))
			desired = to_target / dist * minf(spd, max_speed())
	var rate := acceleration if desired.length() >= velocity.length() else deceleration
	velocity = velocity.move_toward(desired, rate * delta)
	if desired == Vector2.ZERO and velocity.length() < min_moving_speed:
		velocity = Vector2.ZERO
	return velocity


func is_moving() -> bool:
	return velocity.length() >= min_moving_speed
