class_name Direction8
extends RefCounted
## 8-way facing in SCREEN space (how the artist draws the sprite).
##
## SE means "toward the bottom-right of the monitor". With the 2:1 iso
## projection used by the game this equals world +X. Conversion goes through
## world space so that the eight sectors are 45 degrees each on the ground
## plane, not on the squashed screen.

const N := "N"
const NE := "NE"
const E := "E"
const SE := "SE"
const S := "S"
const SW := "SW"
const W := "W"
const NW := "NW"

## Clockwise from screen-up. Order used by UI and reports.
const ALL: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

## World-angle sector order starting at world +X (angle 0) going +45 deg.
const _WORLD_SECTORS: Array[String] = ["SE", "S", "SW", "W", "NW", "N", "NE", "E"]


static func is_valid(dir: String) -> bool:
	return ALL.has(dir)


## Facing from a world-space (ground plane) vector.
static func from_world_vector(v: Vector2, fallback: String = SE) -> String:
	if v.length_squared() < 1e-8:
		return fallback
	var deg := fposmod(rad_to_deg(v.angle()), 360.0)
	var idx := int(floor((deg + 22.5) / 45.0)) % 8
	return _WORLD_SECTORS[idx]


## Facing from a screen-space vector (e.g. mouse delta or WASD input).
static func from_screen_vector(v: Vector2, iso: IsoProjection, fallback: String = SE) -> String:
	return from_world_vector(iso.screen_to_world_vector(v), fallback)


## Unit world-space vector for a facing.
static func to_world_vector(dir: String) -> Vector2:
	var idx := _WORLD_SECTORS.find(dir)
	if idx < 0:
		return Vector2.ZERO
	return Vector2.RIGHT.rotated(deg_to_rad(idx * 45.0))


static func opposite(dir: String) -> String:
	var i := ALL.find(dir)
	return ALL[(i + 4) % 8] if i >= 0 else dir
