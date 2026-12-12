class_name GmAccess
extends RefCounted
## Game Master Studio access gate (master spec section 36: never open to the
## public). Until Phase 03 adds accounts + roles on the server, the studio
## only runs from the project source in the Godot editor binary on a desktop
## (OS feature "editor"). The studio itself (tools/gm_studio/) is excluded from the Web export
## (export_presets.cfg exclude_filter "tools/gm_studio/*", "tools/world_builder_studio/*"), so the public
## browser build does not even contain it.

const SCENE := "res://tools/gm_studio/monster_editor.tscn"
## World Builder Studio (G05): same gate, also excluded from the Web export.
const WORLD_BUILDER_SCENE := "res://tools/world_builder_studio/world_builder.tscn"


static func allowed() -> bool:
	return OS.has_feature("editor") and not OS.has_feature("web")


static func available() -> bool:
	return allowed() and ResourceLoader.exists(SCENE)


static func world_builder_available() -> bool:
	return allowed() and ResourceLoader.exists(WORLD_BUILDER_SCENE)


static func denied_reason() -> String:
	if OS.has_feature("web"):
		return "GM Studio is not part of the public web build."
	if not OS.has_feature("editor"):
		return "GM Studio runs only from the project source with the Godot editor (local owner tool)."
	return ""
