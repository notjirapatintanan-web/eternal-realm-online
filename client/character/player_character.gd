class_name PlayerCharacter
extends CharacterBody2D
## Local-prototype player: glues input -> MovementModel -> physics -> state
## machine -> CharacterRenderer. In Phase 03 the input part becomes "send
## intent to server" and the result comes back as authoritative state.

signal clicked_ground(screen_pos: Vector2)
signal asset_missing(requested_key: String, shown_key: String, reason: String)

@export var manifest_path := "res://assets/characters/novice_male/manifest.json"
@export var accept_mouse := true

var renderer: CharacterRenderer
var fsm: AnimationStateMachine
var mover: MovementModel
var iso: IsoProjection
var walk_reference_world := 1.0
var anim_scale_min := 0.6
var anim_scale_max := 1.6


func _ready() -> void:
	iso = GameData.iso
	var cfg: Dictionary = GameData.movement
	mover = MovementModel.from_config(cfg, iso)
	walk_reference_world = float(cfg.get("walk_reference_speed", 135.0)) / iso.world_to_screen_vector(Vector2.RIGHT).length()
	anim_scale_min = float(cfg.get("anim_speed_scale_min", 0.6))
	anim_scale_max = float(cfg.get("anim_speed_scale_max", 1.6))
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	fsm = AnimationStateMachine.new(GameData.animation_states)
	renderer = CharacterRenderer.new()
	renderer.name = "Renderer"
	add_child(renderer)
	var m := CharacterManifest.load_from_file(manifest_path)
	for e in m.errors:
		push_error("Manifest %s: %s" % [manifest_path, e])
	renderer.asset_missing.connect(func(a, b, c): asset_missing.emit(a, b, c))
	renderer.setup(m, GameData.animation_states)
	renderer.animation_finished.connect(func(s): fsm.notify_finished(s))
	fsm.state_changed.connect(func(_o, _n): _refresh_animation())
	fsm.facing_changed.connect(func(_o, _n): _refresh_animation())
	_build_collision(m)
	_refresh_animation()


func _build_collision(m: CharacterManifest) -> void:
	var r := m.collision_radii() * renderer.character_scale
	var poly := CollisionPolygon2D.new()
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * r.x, sin(a) * r.y))
	poly.polygon = pts
	add_child(poly)


func _unhandled_input(event: InputEvent) -> void:
	if accept_mouse and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		move_to_screen(get_global_mouse_position())


func move_to_screen(screen_pos: Vector2) -> void:
	mover.move_to(iso.screen_to_world(screen_pos))
	clicked_ground.emit(screen_pos)


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	mover.set_input(iso.screen_to_world_vector(input) if input != Vector2.ZERO else Vector2.ZERO)
	mover.running = Input.is_action_pressed("run_modifier")
	var v_world := mover.step(iso.screen_to_world(global_position), delta)
	velocity = iso.world_to_screen_vector(v_world)
	move_and_slide()
	if get_slide_collision_count() > 0:
		# Blocked: keep the model honest about the speed we really reached.
		mover.velocity = iso.screen_to_world_vector(get_real_velocity())
		if mover.has_target and mover.velocity.length() < mover.min_moving_speed:
			mover.stop()
	fsm.update(delta)
	if mover.is_moving():
		# State first, then facing: otherwise the old state is redrawn once in the
		# new facing (one frame of idle in a direction that may not exist).
		fsm.set_locomotion("run" if mover.running else "walk")
		fsm.set_facing(Direction8.from_world_vector(mover.velocity, fsm.facing))
		# Playback follows real ground speed so feet do not slide. A delivered run
		# animation is authored for run_speed; the walk fallback is authored for walk.
		var ref := walk_reference_world * (mover.run_speed / mover.walk_speed if renderer.shown_anim == "run" else 1.0)
		renderer.set_speed_scale(clampf(mover.velocity.length() / ref, anim_scale_min, anim_scale_max))
	else:
		fsm.set_locomotion("idle")
		renderer.set_speed_scale(1.0)


func _refresh_animation() -> void:
	renderer.play(fsm.current_state, fsm.facing)


func teleport(screen_pos: Vector2) -> void:
	global_position = screen_pos
	mover.stop()
	mover.velocity = Vector2.ZERO
