extends TestCase


func test_iso_round_trip() -> void:
	var iso := IsoProjection.new(128, 64)
	for p in [Vector2(0, 0), Vector2(3.5, 1.25), Vector2(-2, 7), Vector2(10, 10)]:
		var back := iso.screen_to_world(iso.world_to_screen(p))
		near(back.x, p.x, 1e-4, "round trip x")
		near(back.y, p.y, 1e-4, "round trip y")
	eq(iso.world_to_screen(Vector2(1, 0)), Vector2(64, 32), "world +X is screen down-right")


func test_world_directions() -> void:
	eq(Direction8.from_world_vector(Vector2(1, 0)), "SE", "+X")
	eq(Direction8.from_world_vector(Vector2(1, 1)), "S", "+X+Y")
	eq(Direction8.from_world_vector(Vector2(0, 1)), "SW", "+Y")
	eq(Direction8.from_world_vector(Vector2(-1, 0)), "NW", "-X")
	eq(Direction8.from_world_vector(Vector2(-1, -1)), "N", "-X-Y")
	eq(Direction8.from_world_vector(Vector2(1, -1)), "E", "+X-Y")
	eq(Direction8.from_world_vector(Vector2.ZERO, "W"), "W", "zero keeps fallback")


func test_screen_directions_match_keyboard() -> void:
	var iso := IsoProjection.new(128, 64)
	eq(Direction8.from_screen_vector(Vector2(0, -1), iso), "N", "W key")
	eq(Direction8.from_screen_vector(Vector2(0, 1), iso), "S", "S key")
	eq(Direction8.from_screen_vector(Vector2(1, 0), iso), "E", "D key")
	eq(Direction8.from_screen_vector(Vector2(-1, 0), iso), "W", "A key")
	eq(Direction8.from_screen_vector(Vector2(1, 1), iso), "SE", "S+D")
	eq(Direction8.from_screen_vector(Vector2(-1, -1), iso), "NW", "W+A")
	# The iso SE diagonal (2:1) is the centre of the SE sector.
	eq(Direction8.from_screen_vector(Vector2(2, 1), iso), "SE", "iso diagonal")
	for d in Direction8.ALL:
		eq(Direction8.from_world_vector(Direction8.to_world_vector(d)), d, "to/from " + d)
