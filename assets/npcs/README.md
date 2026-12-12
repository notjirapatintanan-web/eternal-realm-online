# NPC art drop-in folder

One folder per NPC id from `data/content/npcs.json`:

```
assets/npcs/<npc_id>/manifest.json          character manifest v1 (docs/DATA_SCHEMA.md), state "idle"
assets/npcs/<npc_id>/idle/<npc_id>_idle_<dir>_<NNN>.png   512x512 transparent frames, ground pivot
assets/npcs/<npc_id>/portrait.png           256x256 dialogue portrait
```

The game uses them automatically (`client/rendering/npc_art.gd`); until then the NPC is drawn
as the labelled "NPC (PH)" figure and the dialogue shows "PORTRAIT (PH)". Full brief:
docs/ART_BRIEF_G05.md.
