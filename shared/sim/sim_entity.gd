class_name SimEntity
extends RefCounted
## State of one actor inside WorldSim (player, monster or NPC). Data only;
## WorldSim owns all rules.

const PLAYER := "player"
const MONSTER := "monster"
const NPC := "npc"

var id := 0
var kind := ""
var def_id := ""           ## class / monster / npc id from ContentDB
var pos := Vector2.ZERO    ## world tiles
var prev_pos := Vector2.ZERO
var velocity := Vector2.ZERO
var facing := Direction8.SE
var radius := 0.25
var level := 1
var stats: StatBlock
var hp := 1
var mp := 0
var alive := true
var display_name := ""     ## players: character name (shown above other players online)
var net_max_hp := 0        ## network mirror (client): max HP reported by the server

# Movement / intent
var mover: MovementModel   ## players only (acceleration model shared with Phase 01)
var speed := 1.0           ## monsters: tiles / s
var path := PackedVector2Array()
var path_i := 0
var intent := ""           ## "" | move | attack | pickup | interact
var target_id := -1
var target_last_pos := Vector2.ZERO
var repath_at := 0.0
var stuck_time := 0.0

# Combat
var attack_ready_at := 0.0
var pending_hit: Dictionary = {}   ## {"target": id, "at": time}
var last_combat := -1000.0
var last_regen := 0.0

# Monster AI
var ai_state := "idle"     ## idle | wander | detect | chase | return | dead
var stun_until := 0.0       ## monsters: no movement until this time (hit reaction)
var ai_timer := 0.0
var home := Vector2.ZERO
var area := Rect2()
var territory := Rect2()          ## monsters never leave it (empty = no limit); G03 Training Ground
var respawn_override := -1.0      ## per-spawn respawn time (map data); < 0 = monster default
var spawn_id := ""
var respawn_at := 0.0


func max_hp() -> int:
	if net_max_hp > 0:
		return net_max_hp
	return maxi(1, stats.get_int("max_hp")) if stats else 1


func max_mp() -> int:
	return maxi(0, stats.get_int("max_mp")) if stats else 0


func has_path() -> bool:
	return path_i < path.size()


func clear_path() -> void:
	path = PackedVector2Array()
	path_i = 0
