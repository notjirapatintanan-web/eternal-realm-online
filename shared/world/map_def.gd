class_name MapDef
extends RefCounted
## One map from data/content/maps/*.json: size, blocked cells, spawns, portals,
## NPC placements, monster spawn areas. World units are tiles; cell (x, y)
## covers [x, x+1) x [y, y+1). No rendering.

var id := ""
var raw: Dictionary = {}
var width := 0
var height := 0
var safe_zone := false
var pvp := false
var spawns: Dictionary = {}          ## name -> Vector2
var portals: Array[Dictionary] = []  ## {id, rect: Rect2, to_map, to_spawn, label}
var npc_placements: Array[Dictionary] = []   ## {npc, pos: Vector2, facing}
var monster_spawns: Array[Dictionary] = []   ## {id, monster, count, area: Rect2}
var props: Array[Dictionary] = []    ## raw prop records (tile, size, height, kind, label)
var nav: NavGrid


static func from_dict(d: Dictionary) -> MapDef:
	var m := MapDef.new()
	m.raw = d
	m.id = str(d.get("id", ""))
	var size: Array = d.get("size", [8, 8])
	m.width = int(size[0])
	m.height = int(size[1])
	m.safe_zone = bool(d.get("safe_zone", false))
	m.pvp = bool(d.get("pvp", false))
	var sp: Dictionary = d.get("spawns", {})
	for k in sp:
		m.spawns[str(k)] = _v2(sp[k])
	for p in d.get("portals", []):
		m.portals.append({"id": str(p.get("id", "")), "rect": _rect(p.get("rect", [0, 0, 0, 0])), "to_map": str(p.get("to_map", "")), "to_spawn": str(p.get("to_spawn", "default")), "label": p.get("label", "")})
	for n in d.get("npcs", []):
		m.npc_placements.append({"npc": str(n.get("npc", "")), "pos": _v2(n.get("pos", [0, 0])), "facing": str(n.get("facing", "S"))})
	for ms in d.get("monster_spawns", []):
		m.monster_spawns.append({"id": str(ms.get("id", "")), "monster": str(ms.get("monster", "")), "count": int(ms.get("count", 0)), "area": _rect(ms.get("area", [0, 0, 1, 1]))})
	for p in d.get("props", []):
		m.props.append(p)
	m.nav = NavGrid.new(m.width, m.height)
	for p in m.props:
		var t := _v2(p.get("tile", [0, 0]))
		var sz := _v2(p.get("size", [1, 1]))
		m.nav.block_rect(Rect2i(int(t.x), int(t.y), int(sz.x), int(sz.y)))
	for r in d.get("blocked", []):
		var rr := _rect(r)
		m.nav.block_rect(Rect2i(Vector2i(rr.position), Vector2i(rr.size)))
	for n in m.npc_placements:
		var c := Vector2i((n.pos as Vector2).floor())
		m.nav.block_rect(Rect2i(c, Vector2i.ONE))
	m.nav.rebuild()
	return m


static func _v2(a: Variant) -> Vector2:
	if a is Array and (a as Array).size() >= 2:
		return Vector2(float(a[0]), float(a[1]))
	return Vector2.ZERO


static func _rect(a: Variant) -> Rect2:
	if a is Array and (a as Array).size() >= 4:
		return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
	return Rect2()


func spawn_point(spawn_name: String) -> Vector2:
	return spawns.get(spawn_name, spawns.get("default", Vector2(width * 0.5, height * 0.5)))


func portal_at(pos: Vector2) -> Dictionary:
	for p in portals:
		if (p.rect as Rect2).has_point(pos):
			return p
	return {}


func contains(pos: Vector2) -> bool:
	return pos.x >= 0.0 and pos.y >= 0.0 and pos.x < width and pos.y < height
