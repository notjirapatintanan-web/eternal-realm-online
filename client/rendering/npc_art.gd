class_name NpcArt
extends RefCounted
## Drop-in NPC art (docs/ART_BRIEF_G05.md). When the owner adds
##   assets/npcs/<npc_id>/manifest.json   (character manifest v1, state "idle")
##   assets/npcs/<npc_id>/portrait.png    (256x256, transparent or framed)
## the game shows them instead of the labelled placeholder figure/portrait,
## with no code change. A record in data/content/npcs.json may point elsewhere
## with "visual" / "portrait".

const ROOT := "res://assets/npcs"


static func manifest_path(npc_id: String, rec: Dictionary = {}) -> String:
	return str(rec.get("visual", ROOT.path_join(npc_id).path_join("manifest.json")))


static func portrait_path(npc_id: String, rec: Dictionary = {}) -> String:
	return str(rec.get("portrait", ROOT.path_join(npc_id).path_join("portrait.png")))


## Valid manifest for the NPC, or null (placeholder figure is used).
static func load_manifest(npc_id: String, rec: Dictionary = {}) -> CharacterManifest:
	var p := manifest_path(npc_id, rec)
	if not FileAccess.file_exists(p):
		return null
	var m := CharacterManifest.load_from_file(p)
	return m if m != null and m.is_valid() else null


static func load_portrait(npc_id: String, rec: Dictionary = {}) -> Texture2D:
	var p := portrait_path(npc_id, rec)
	return load(p) as Texture2D if ResourceLoader.exists(p) else null
