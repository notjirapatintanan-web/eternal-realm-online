class_name WorldViews
extends RefCounted
## Visual nodes for simulation entities. They only DISPLAY WorldSim state and
## events; they never change game state. Anything drawn with shapes here is a
## labelled PLACEHOLDER (see docs/ASSET_REQUIREMENTS.md) until hand-painted art
## exists; when a manifest file exists the real CharacterRenderer is used.


## Base for every pickable world view.
class EntityView extends Node2D:
	var entity_id := -1
	var kind := ""
	var hovered := false:
		set(v):
			if v != hovered:
				hovered = v
				queue_redraw()
	var selected := false:
		set(v):
			if v != selected:
				selected = v
				queue_redraw()

	## Screen-space rect (relative to this node) used for mouse picking.
	func hit_rect() -> Rect2:
		return Rect2(-30, -70, 60, 80)

	func contains_screen_point(p: Vector2) -> bool:
		return hit_rect().has_point(p - global_position)

	func draw_selection_ring(rx: float, ry: float) -> void:
		if not (selected or hovered):
			return
		var col := Color(ErTheme.GOLD_BRIGHT, 0.9) if selected else Color(ErTheme.BEIGE, 0.45)
		var pts := PackedVector2Array()
		for i in 33:
			var a := TAU * i / 32.0
			pts.append(Vector2(cos(a) * rx, sin(a) * ry))
		draw_polyline(pts, col, 2.0 if selected else 1.0, true)


## Player (and later other players): the official Male Novice renderer.
class PlayerView extends EntityView:
	var renderer: CharacterRenderer
	var fsm: AnimationStateMachine
	var _action_left := 0.0
	var _walk_ref := 1.0
	var _anim_min := 0.6
	var _anim_max := 1.6
	var _flash := 0.0

	func _init() -> void:
		kind = "player"

	func setup(manifest_path: String) -> void:
		var cfg: Dictionary = GameData.movement
		_walk_ref = float(cfg.get("walk_reference_speed", 135.0)) / GameData.iso.world_to_screen_vector(Vector2.RIGHT).length()
		_anim_min = float(cfg.get("anim_speed_scale_min", 0.6))
		_anim_max = float(cfg.get("anim_speed_scale_max", 1.6))
		fsm = AnimationStateMachine.new(GameData.animation_states)
		renderer = CharacterRenderer.new()
		renderer.name = "Renderer"
		add_child(renderer)
		var m := CharacterManifest.load_from_file(manifest_path)
		renderer.setup(m, GameData.animation_states)
		# A one-shot ends when its real frames finish. If the state has no frames
		# at all (looping fallback such as idle), it ends by time instead.
		renderer.animation_finished.connect(func(s: String) -> void:
			if _shows_real_frames():
				fsm.notify_finished(s))
		fsm.state_changed.connect(func(_o: String, _n: String) -> void: renderer.play(fsm.current_state, fsm.facing))
		fsm.facing_changed.connect(func(_o: String, _n: String) -> void: renderer.play(fsm.current_state, fsm.facing))
		renderer.play(fsm.current_state, fsm.facing)

	## True when the current state is drawn with its own frames (any direction).
	func _shows_real_frames() -> bool:
		return renderer.shown_anim == fsm.current_state

	func hit_rect() -> Rect2:
		var h := renderer.manifest.hitbox() if renderer and renderer.manifest else Rect2(-70, -470, 140, 470)
		return Rect2(h.position * renderer.character_scale, h.size * renderer.character_scale)

	## Called every frame with the simulation entity (velocity is world tiles/s).
	func sync(e: SimEntity, delta: float) -> void:
		fsm.update(delta)
		if _action_left > 0.0:
			_action_left -= delta
			if _action_left <= 0.0 and not _shows_real_frames():
				fsm.notify_finished(fsm.current_state)   # fallback frames loop: end by time
		if not e.alive:
			return
		var speed := e.velocity.length()
		var moving := speed >= 0.1
		fsm.set_locomotion(("run" if e.mover and e.mover.running else "walk") if moving else "idle")
		fsm.set_facing(e.facing)
		if fsm.is_locomotion(fsm.current_state):
			# Locomotion playback follows the real ground speed (feet vs ground).
			if moving:
				var ref := _walk_ref * (e.mover.run_speed / e.mover.walk_speed if renderer.shown_anim == "run" and e.mover else 1.0)
				renderer.set_speed_scale(clampf(speed / ref, _anim_min, _anim_max))
			else:
				renderer.set_speed_scale(1.0)
		if _flash > 0.0:
			_flash = maxf(0.0, _flash - delta * 4.0)
			renderer.modulate = Color(1, 1, 1).lerp(Color(1.8, 0.7, 0.7), _flash)

	## One-shot action lasting `duration` seconds (the simulation's timing):
	## the frames are played at the speed that makes them fit, so the impact
	## frame lines up with the moment the simulation resolves the hit.
	func play_action(state: String, facing: String, duration: float) -> void:
		fsm.set_facing(facing)
		var accepted := fsm.request(state)
		if not accepted and fsm.current_state == state:
			fsm.force(fsm.locomotion_state)   # the same action again (faster attack speed): restart it
			accepted = fsm.request(state)
		if not accepted:
			return
		_action_left = duration
		renderer.play(fsm.current_state, fsm.facing, true)
		var length := action_length(state)
		renderer.set_speed_scale(length / duration if length > 0.0 and duration > 0.0 else 1.0)

	## Authored length in seconds of an animation's real frames (0 if missing).
	func action_length(state: String) -> float:
		var m := renderer.manifest
		if m == null or not m.has_animation(state):
			return 0.0
		var dirs := m.directions_for(state)
		if dirs.is_empty():
			return 0.0
		return float(m.frame_count(state, dirs[0])) / maxf(0.01, m.fps(state))

	## Hit reaction: played when standing, or during the recovery part of an
	## attack (after its impact frame). While walking/running only the red flash
	## is shown, so the feet never slide in a hit pose.
	func play_hit(duration: float) -> void:
		flash()
		var cur := fsm.current_state
		if cur == "death" or cur == "hit":
			return
		if fsm.is_locomotion(cur) and cur != "idle":
			return
		if cur == "attack_normal" and _shows_real_frames():
			var impact := renderer.manifest.event_frame("attack_normal", "attack_impact")
			if renderer.sprite.frame <= impact:
				return
		var length := action_length("hit")
		play_action("hit", fsm.facing, length if length > 0.0 else duration)

	func flash() -> void:
		_flash = 1.0

	func play_death() -> void:
		_flash = 0.0
		_action_left = 0.0
		fsm.force("death")
		renderer.set_speed_scale(1.0)
		# Real death frames hold their last pose; without them the idle fallback
		# is greyed so the state is still readable.
		renderer.modulate = Color.WHITE if _shows_real_frames() else Color(0.55, 0.5, 0.5, 0.85)

	func play_respawn() -> void:
		fsm.force("idle")
		fsm.set_locomotion("idle")
		renderer.set_speed_scale(1.0)
		renderer.modulate = Color.WHITE

	func _draw() -> void:
		draw_selection_ring(34, 15)


## Monster: real sprite if its manifest exists, otherwise a labelled placeholder.
class MonsterView extends EntityView:
	var def: Dictionary = {}
	var display_name := ""
	var level := 1
	var hp := 1
	var max_hp := 1
	var alive := true
	var renderer: CharacterRenderer
	var _t := 0.0
	var _flash := 0.0
	var _lunge := Vector2.ZERO
	var _lunge_t := 0.0
	var _death_t := 0.0
	var _show_bar_until := -1.0
	var _clock := 0.0
	var _facing_vec := Vector2(1, 0.5)
	var radius_px := 30.0

	func _init() -> void:
		kind = "monster"

	func setup(p_def: Dictionary) -> void:
		def = p_def
		display_name = ContentDB.text(def.get("name", def.get("id", "?")))
		level = int(def.get("level", 1))
		radius_px = float(def.get("radius", 0.3)) * GameData.iso.tile_w * 0.5 * 1.5
		var mp := str(def.get("animation_asset", ""))
		if mp != "" and FileAccess.file_exists(mp):
			renderer = CharacterRenderer.new()
			add_child(renderer)
			renderer.setup(CharacterManifest.load_from_file(mp), GameData.animation_states)
		_t = randf() * 10.0

	func hit_rect() -> Rect2:
		return Rect2(-radius_px - 6, -radius_px * 1.6 - 8, (radius_px + 6) * 2, radius_px * 1.6 + 16)

	func set_hp(v: int, m: int) -> void:
		hp = v
		max_hp = maxi(1, m)
		_show_bar_until = _clock + 6.0
		queue_redraw()

	func flash() -> void:
		_flash = 1.0
		_show_bar_until = _clock + 6.0

	func lunge(dir_screen: Vector2) -> void:
		_lunge = dir_screen.normalized() * 14.0
		_lunge_t = 0.25

	func set_facing_world(f: String) -> void:
		_facing_vec = GameData.iso.world_to_screen_vector(Direction8.to_world_vector(f)).normalized()

	func die() -> void:
		alive = false
		_death_t = 0.0

	func revive() -> void:
		alive = true
		modulate = Color.WHITE
		scale = Vector2.ONE

	func _process(delta: float) -> void:
		_clock += delta
		_t += delta
		_flash = maxf(0.0, _flash - delta * 5.0)
		if _lunge_t > 0.0:
			_lunge_t -= delta
		if not alive:
			_death_t += delta
			modulate.a = clampf(1.0 - _death_t / 0.8, 0.0, 1.0)
			scale = Vector2(1.0 + _death_t * 0.6, maxf(0.05, 1.0 - _death_t * 1.2))
		queue_redraw()

	func _draw() -> void:
		draw_selection_ring(radius_px + 8, (radius_px + 8) * 0.45)
		var off := _lunge * (sin(clampf(_lunge_t / 0.25, 0.0, 1.0) * PI))
		if renderer == null:
			_draw_placeholder_slime(off)
		var show_bar := alive and (selected or hovered or _clock < _show_bar_until or hp < max_hp)
		var top := -radius_px * 1.9 - 14
		if show_bar:
			var w := 56.0
			draw_rect(Rect2(-w * 0.5 - 1, top - 1, w + 2, 7), Color(0.05, 0.03, 0.02, 0.85))
			draw_rect(Rect2(-w * 0.5, top, w * float(hp) / max_hp, 5), Color("b8322c"))
		if alive and (hovered or selected):
			ErTheme.draw_outlined(self, Vector2(0, top - 8), "%s  Lv %d" % [display_name, level], 13, ErTheme.BEIGE)

	## PLACEHOLDER: shaded gel blob so the gameplay is testable. Not final art.
	func _draw_placeholder_slime(off: Vector2) -> void:
		var r := radius_px
		var squash := 1.0 + sin(_t * 3.2) * 0.06
		var c := off
		var shadow := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			shadow.append(Vector2(cos(a) * r * 1.05, sin(a) * r * 0.38))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.35))
		var body := PackedVector2Array()
		for i in 40:
			var a := TAU * i / 40.0
			var y := sin(a)
			var rr := r * (1.0 + (0.18 if y < 0 else 0.0) * (-y))
			body.append(c + Vector2(cos(a) * rr * squash, (y * r * 0.9 - r * 0.85) / squash))
		var base_col := Color("6f8f3c")
		var core_col := Color("7b3b78")
		if _flash > 0.0:
			base_col = base_col.lerp(Color(1, 0.95, 0.9), _flash)
			core_col = core_col.lerp(Color(1, 0.95, 0.9), _flash)
		draw_colored_polygon(body, base_col)
		# Corruption core + highlight so the silhouette reads on dark ground.
		var core := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			core.append(c + Vector2(cos(a) * r * 0.45 * squash, sin(a) * r * 0.3 - r * 0.55 / squash))
		draw_colored_polygon(core, Color(core_col, 0.75))
		draw_polyline(body + PackedVector2Array([body[0]]), Color(0.08, 0.05, 0.04, 0.95), 2.0, true)
		draw_circle(c + Vector2(-r * 0.4, -r * 1.3 / squash), r * 0.2, Color(1, 1, 1, 0.35))
		var eye_dx := _facing_vec.x * r * 0.25
		for s: float in [-1.0, 1.0]:
			var ep := c + Vector2(s * r * 0.3 + eye_dx, -r * 0.95 / squash)
			draw_circle(ep, r * 0.13, Color("e8d46a"))
			draw_circle(ep + Vector2(eye_dx * 0.3, 0), r * 0.06, Color("1a1010"))
		ErTheme.draw_outlined(self, c + Vector2(0, 14), "PLACEHOLDER", 9, Color(1, 1, 1, 0.55))


## NPC: labelled placeholder figure until NPC art exists.
class NpcView extends EntityView:
	var display_name := ""
	var _t := 0.0

	func _init() -> void:
		kind = "npc"

	func setup(def: Dictionary) -> void:
		display_name = ContentDB.text(def.get("name", def.get("id", "?")))

	func hit_rect() -> Rect2:
		return Rect2(-26, -150, 52, 160)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		draw_selection_ring(30, 13)
		var sh := PackedVector2Array()
		for i in 20:
			var a := TAU * i / 20.0
			sh.append(Vector2(cos(a) * 24, sin(a) * 9))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
		# Hooded robe silhouette (PLACEHOLDER).
		var robe := PackedVector2Array([Vector2(-20, 0), Vector2(-14, -80), Vector2(-10, -104), Vector2(10, -104), Vector2(14, -80), Vector2(20, 0)])
		draw_colored_polygon(robe, Color("4a3d30"))
		draw_polyline(robe + PackedVector2Array([robe[0]]), Color(0.08, 0.05, 0.04), 1.5)
		draw_circle(Vector2(0, -116), 14, Color("3a2f26"))
		draw_arc(Vector2(0, -116), 14, 0, TAU, 24, Color(0.08, 0.05, 0.04), 1.5)
		draw_circle(Vector2(0, -113), 7, Color("b89a7a"))
		var bob := sin(_t * 2.0) * 2.0
		ErTheme.draw_outlined(self, Vector2(0, -150 + bob), display_name, 14, ErTheme.GOLD_BRIGHT)
		ErTheme.draw_outlined(self, Vector2(0, -40), "NPC (PH)", 9, Color(1, 1, 1, 0.5))
		if hovered:
			ErTheme.draw_outlined(self, Vector2(0, -168 + bob), tr("HINT_TALK"), 12, ErTheme.BEIGE)


## Item lying on the ground.
class LootView extends EntityView:
	var item: Dictionary = {}
	var label := ""
	var col := Color.WHITE
	var _t := 0.0

	func _init() -> void:
		kind = "loot"

	func setup(p_item: Dictionary) -> void:
		item = p_item
		var rec := GameData.content.item(str(item.id))
		label = ContentDB.text(rec.get("name", item.id))
		if int(item.get("qty", 1)) > 1:
			label += " x%d" % int(item.qty)
		col = ErTheme.rarity_color(str(item.get("rarity", "common")))

	func hit_rect() -> Rect2:
		return Rect2(-18, -24, 36, 30)

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var bob := sin(_t * 3.0) * 2.0
		draw_colored_polygon(PackedVector2Array([Vector2(-12, 0), Vector2(0, -6), Vector2(12, 0), Vector2(0, 6)]), Color(0, 0, 0, 0.35))
		var bag := PackedVector2Array([Vector2(-9, -4 + bob), Vector2(-11, -14 + bob), Vector2(-5, -20 + bob), Vector2(5, -20 + bob), Vector2(11, -14 + bob), Vector2(9, -4 + bob)])
		draw_colored_polygon(bag, Color("6b4a2e"))
		draw_polyline(bag + PackedVector2Array([bag[0]]), col, 2.0)
		ErTheme.draw_outlined(self, Vector2(0, -28 + bob), label, 12, col if not hovered else col.lightened(0.3))


## Portal area on the ground with its destination label.
class PortalView extends Node2D:
	var corners := PackedVector2Array()
	var label := ""
	var _t := 0.0

	func setup(rect: Rect2, p_label: String) -> void:
		var iso := GameData.iso
		corners = PackedVector2Array([iso.world_to_screen(rect.position), iso.world_to_screen(Vector2(rect.end.x, rect.position.y)),
			iso.world_to_screen(rect.end), iso.world_to_screen(Vector2(rect.position.x, rect.end.y))])
		label = p_label
		z_index = -4

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var a := 0.35 + sin(_t * 2.5) * 0.12
		draw_colored_polygon(corners, Color(0.55, 0.75, 1.0, a * 0.5))
		draw_polyline(corners + PackedVector2Array([corners[0]]), Color(0.75, 0.88, 1.0, a + 0.3), 2.0)
		var c := (corners[0] + corners[2]) * 0.5
		ErTheme.draw_outlined(self, c + Vector2(0, -20), label, 14, Color(0.85, 0.93, 1.0))


## Rising combat text (damage, MISS, EXP, LEVEL UP).
class FloatingText extends Node2D:
	var text := ""
	var col := Color.WHITE
	var size := 18
	var life := 1.1
	var _t := 0.0
	var _drift := 0.0

	func _init(p_text: String = "", p_col: Color = Color.WHITE, p_size: int = 18, p_life: float = 1.1) -> void:
		text = p_text
		col = p_col
		size = p_size
		life = p_life
		z_index = 50
		_drift = randf_range(-14.0, 14.0)

	func _process(delta: float) -> void:
		_t += delta
		if _t >= life:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _t / life
		var pos := Vector2(_drift * k, -40.0 * k - (8.0 * sin(k * PI) if size >= 22 else 0.0))
		var c := Color(col, clampf(1.6 - k * 1.6, 0.0, 1.0))
		var s := size + (int(6.0 * (1.0 - k)) if size >= 22 else 0)
		ErTheme.draw_outlined(self, pos, text, s, c)


## Short swing arc in front of an attacker (PLACEHOLDER effect while attack frames are missing).
class SwingFx extends Node2D:
	var dir := Vector2.RIGHT
	var _t := 0.0

	func _init(p_dir: Vector2 = Vector2.RIGHT) -> void:
		dir = p_dir.normalized()
		z_index = 40

	func _process(delta: float) -> void:
		_t += delta
		if _t > 0.22:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var k := _t / 0.22
		var base := dir.angle()
		var pts := PackedVector2Array()
		for i in 13:
			var a := base - 1.1 + 2.2 * (float(i) / 12.0) * k
			pts.append(Vector2(cos(a) * 58.0, sin(a) * 30.0) + Vector2(0, -60))
		if pts.size() >= 2:
			draw_polyline(pts, Color(0.95, 0.92, 0.85, 0.75 * (1.0 - k)), 4.0, true)
