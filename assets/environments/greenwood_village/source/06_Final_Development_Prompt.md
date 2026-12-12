# ETERNAL REALM ONLINE — GREENWOOD VILLAGE
## Final Development Prompt V1.0 — Claude Code

คุณคือ Senior Game Developer, Environment Artist, Level Designer, Technical Artist และ Game Architect ให้พัฒนา Greenwood Village ซึ่งเป็นเมืองเริ่มต้นของ MMORPG 2.5D Hand-Drawn Isometric Medieval Dark Fantasy ให้เปิดเล่นและเดินได้จริง ไม่ใช่ Mockup หรือภาพพื้นหลังภาพเดียว

เอกสารนี้รวบรวมข้อกำหนด Final Prompt Greenwood V1.0 ที่ตกลงไว้ก่อนหน้า และปรับชื่อไฟล์ให้ตรงกับ Complete Pack นี้ พร้อมเพิ่มข้อกำหนดการอ่าน Map Layout JSON โดยตรง

## 01 — ตรวจสอบโปรเจกต์และขอบเขต
- อ่าน Master Development Prompt, CLAUDE.md, ART_DIRECTION.md, PROJECT_STATUS.md, README และ Source Code เดิมก่อนเริ่มงาน ตรวจสอบ Git status และสำรองงานตามสมควร ห้ามเขียนทับงานผู้ใช้ที่ยังไม่ commit
- รักษา Engine และ Architecture เดิม หากเป็น Godot 4 ให้ใช้ API ที่ตรงกับเวอร์ชันจริง; หากเป็น Web Client ให้รักษา pipeline เดิมและปรับวิธี render ให้เหมาะสม ห้ามย้าย Engine โดยไม่ได้รับอนุมัติ
- ให้ลงมือสร้างและแก้ไขไฟล์จริง เริ่ม G01 (Asset Preparation) และ G02 (Playable Map) เท่านั้น จากนั้นส่งมอบให้เจ้าของเกมทดสอบก่อน G03–G05
- ไม่ติดตั้งบริการเสียเงิน ไม่ซื้อ Asset ไม่ deploy สู่ production และไม่เปลี่ยนระบบหลักเอง

## 02 — Input Files (ชื่อไฟล์จริงใน ZIP)
| ไฟล์ | การใช้งาน |
|---|---|
| 01_Concept_Art.png | Master Visual Reference เท่านั้น |
| 02_Environment_Assets.png | Source sheet อาคารและวัตถุตกแต่ง |
| 03_Ground_Tileset.png | Source sheet พื้นและภูมิประเทศ |
| 04_Village_Layout.png | Blueprint ตำแหน่งเมืองแบบ top-down |
| 05_Map_Layout.json | ข้อมูลพิกัด terrain, footprint, collision, NPC, spawn, zones และ portals |
| 06_Final_Development_Prompt.md | เอกสารคำสั่งนี้ |
| 07_README.md | วิธีนำเข้าและข้อจำกัด |

อ่าน JSON เป็นแหล่งข้อมูลพิกัดหลัก ภาพ Blueprint สร้างจาก JSON เดียวกัน ส่วน Concept Art ใช้กำหนดอารมณ์และคุณภาพภาพเท่านั้น ไม่ใช้เป็น background ของแผนที่เล่นจริง เก็บ source ทุกไฟล์ไว้โดยไม่แก้ทับ ชื่อเดิมและ SHA-256 อยู่ใน JSON

## 03 — Art Direction
- High-quality hand-drawn isometric medieval dark fantasy; ใช้ Mad World – Age of Darkness เป็นแรงบันดาลใจด้านภาพเท่านั้น ไม่ใช้ Asset ของเกมอื่นโดยไม่มีสิทธิ์
- Detailed ink outline, hand-painted textures, aged stone, weathered wood, muted earth tones, moss green, burgundy red, amber lantern, antique gold; เมืองปลอดภัยมีชีวิตชีวาแต่ยังเข้ากับโลก Dark Fantasy
- ใช้ภาพต้นฉบับของ Eternal Realm Online ที่ให้มา ห้ามใช้ emoji, pixel art, generic vector, อาคารรูปทรงหยาบ หรือพื้นสีเรียบเป็น Final Artwork
- รักษาสเกลและแสงเงาเดียวกับ Male Novice; หาก Asset ขาด ให้รายงาน Missing/Needs Cleanup ไม่อ้างว่าภาพทดแทนคือ Final Artwork

## 04 — Asset Extraction Pipeline
ตรวจสอบ PNG, RGBA และ Alpha จริง ก่อนแยก source sheet เป็นรายชิ้นหรือ atlas ที่อ้างอิงได้แน่นอน สร้าง script ที่รันซ้ำได้ (เช่น Python/Pillow) และเก็บ crop rectangles ที่ตรวจด้วยตา แยกภาพตามขอบวัตถุจริง ไม่ใช้ grid crop แบบเท่ากันกับทุกชิ้น

ตรวจสอบขอบ alpha บนพื้นหลังสว่าง/มืด/พื้นเกม เนื่องจาก source มีสีแดง/เหลืองหลงเหลือรอบวัตถุบางชิ้น ให้ลบ halo เฉพาะส่วนที่เป็น artifact โดยไม่ลบสีจริงของวัตถุ เช่น ไฟ ผ้าแดง และใบไม้ หลีกเลี่ยง chroma-key แบบเหมารวม หากวัตถุติดกัน ให้ใช้ mask หรือ crop ที่ตรวจสอบแล้ว ไม่ตัดส่วนของอาคารหรือต้นไม้หาย

ขั้นตอน: inspect → identify → crop/mask → cleanup → trim padding → assign stable ID → ground pivot → footprint → metadata → import → QA. เก็บไฟล์ raw และ processed แยกกัน ไม่ยืดภาพผิดสัดส่วน หากยังไม่สะอาดให้ตั้ง Needs Cleanup และไม่ใช้ในฉากส่งมอบโดยไม่แจ้ง

## 05 — Environment Asset Library
แยกหมวดจากสิ่งที่มีจริง: Buildings (บ้านหลายแบบ tavern/inn, blacksmith, potion shop); Market (แผงอาหาร ผัก ลัง ถัง กระสอบ รถเข็น ม้านั่ง); Structures (บ่อน้ำ สะพาน ซุ้มประตู โคมไฟ ป้าย รั้ว กำแพง ประตู หน้าต่าง หลังคา ศาลเจ้า); Nature (พุ่มไม้ ดอกไม้ ต้นไม้ใบแดง/ใบส้ม ต้นไม้ตาย ตอไม้ หิน); Decorations (ธง เศษใบไม้ ของตกแต่ง) และ Lighting/VFX ที่มีจริง

General Store, Warehouse, Class Trainer และที่พักอาศัยสามารถใช้ cottage ที่เหมาะสมเป็น visual reuse ใน prototype โดยบันทึก mapping ชัดเจน ถ้าไม่มีภาพเฉพาะให้แจ้ง Missing Asset ห้ามสร้าง file path ที่ไม่มีไฟล์จริง

## 06 — Ground Tileset
แยก grass, dirt, cobblestone, straight/corner/junction path, plaza, stepping stone, transition, rock/cliff, water/riverbank/waterfall และ decorative tiles ตามที่มีจริง

ค่าเริ่มต้น master tile 256×128 px, runtime 128×64 px (2:1) แต่ต้องตรวจสัดส่วนภาพจริงก่อน ปรับ canvas/padding/footprint หรือตัดเฉพาะหน้าบนของ tile ตามความเหมาะสม ห้ามบีบยืดภาพเพียงเพื่อให้ตรงตัวเลข ถ้าภาพมีความหนาของขอบหิน ให้แยก top surface กับ elevation layer เมื่อจำเป็น

ทดสอบต่อพื้น 10×10 ช่อง ตรวจ seam, gap, overlap, edge alignment, color consistency และ transition หากชุดไม่ครบ ให้ใช้ base tiles ที่ผ่าน QA ก่อนและจัด Missing Tiles list สำหรับ artwork เพิ่ม Terrain autotiling เป็นเป้าหมายตามความพร้อม ไม่รายงานว่าครบถ้าไม่มี transition ที่ถูกต้อง

## 07 — Map Layout / Coordinate Contract
Map ID: greenwood_village_001; Starting Town; recommended Level 1–10; PvP disabled. Logical grid 48×48, zero-based, x ไปทางขวา/east, y ลงล่าง/south, origin top-left. Rectangles เป็น half-open: x ถึง x+width (ไม่รวมขอบสุดท้าย) และเช่นเดียวกันกับ y. Cell center คือ (x+0.5,y+0.5)

อ่าน terrain_rows (48 strings × 48 characters) และ collision_rows จาก 05_Map_Layout.json โดย index [y][x] สัญลักษณ์ g=grass, c=cobblestone, d=dirt, w=water blocked, b=bridge walkable overlay; #=blocked, .=walkable. ใช้ grid transform เดิมของ Engine หรือสำหรับ 2:1 isometric ใช้ screen_x=(x-y)*tile_width/2 และ screen_y=(x+y)*tile_height/2 + origin offset ตามระบบพิกัดจริง อย่าสับสนแกน logical กับ screen direction ของ sprite

ใช้ footprint, anchor_tile และ semantic asset_hint ใน objects เพื่อเลือก processed asset จาก registry ไม่ใช่ path สำเร็จรูป. anchor_tile คือจุดฐานโดยประมาณ ใช้ cell center convention และปรับให้ตรงกับภาพจริง. ไม่วาดภาพ Blueprint ขึ้นจอเกมเป็น background

โครงสร้างเมือง: Town Square และ Village Well ตรงกลาง; Blacksmith/Potion Shop ด้านเหนือของลาน; Market/Merchant ด้านตะวันตก/ตะวันออก; Warehouse/Tavern ด้านใต้; Class Trainer/Shrine ทางเหนือ; บ้านและต้นไม้รอบขอบ; แม่น้ำด้านใต้และสะพานกลาง; Training Ground นอก Safe Zone; Mystic Forest Portal ด้านตะวันออกเฉียงใต้ และ Future Forgotten Mine Portal ที่ North Gate (ปิดไว้)

พิกัด Player Spawn [24,27]; NPC 10 จุด; Corrupted Slime 3 จุด; Portal 2 จุด ทั้งหมดอยู่ใน JSON. แผนผังและ collision grid เป็นข้อเสนอเบื้องต้น ปรับตามขนาดภาพจริงได้ แต่ต้องอัปเดต JSON/Blueprint/registry และทดสอบเส้นทางใหม่ให้ตรงกัน ห้ามย้ายโครงสร้างหลักโดยไม่แจ้ง

## 08 — Layer Architecture
แยก Base Ground, Terrain Transition, Water, Road, Ground Decoration, Environment Objects, Dynamic Entities, Foreground/Occlusion, Lighting/VFX และ Gameplay Metadata (collision, navigation, spawn, NPC, portal, safe zone). Metadata ต้องไม่แสดงในเกมปกติ

Environment Objects กับ Dynamic Entities ต้องมี depth ordering ร่วมกัน ไม่กำหนด Z ทุกอาคารสูงกว่าผู้เล่นแบบตายตัว แยก canopy/roof เมื่อ asset ทำได้; ใน Godot 2D ประเมิน Y-sort / Z-index / TileMapLayer ตามเวอร์ชัน; 3D ใช้ depth และ ground anchor ที่เหมาะกับ Engine เดิม

## 09 — Depth Sorting / Occlusion
ใช้ตำแหน่งฐานหรือเท้าเป็น sort key ใน projected space ตาม Engine. ผู้เล่นอยู่ด้านหน้าอาคารต้องแสดงหน้าอาคาร อยู่ด้านหลังต้องถูกบังตามตำแหน่งจริง; ทดสอบทั้งต้นไม้ กำแพง และหลาย entity. วัตถุใหญ่หรือสะพานอาจต้อง split foreground และปรับ sort origin. รองรับ fade เมื่อ roof/canopy บังตัวละครโดยไม่ทำให้ควบคุมไม่ได้

## 10 — Collision / Navigation
สร้าง collision ตาม footprint ไม่ใช้กรอบภาพทั้งหมด; ต้นไม้ชนที่ลำต้น, บ้านชนเฉพาะฐาน, สะพานเดินบน deck ได้และแม่น้ำส่วนอื่นถูกบล็อก. JSON ให้ provisional collision grid ที่ตรวจ reachability แบบ 4-neighbor แล้ว แต่ยังไม่ใช่ collision polygon ที่ผ่าน runtime test

รองรับ click-to-move, pathfinding, obstacle avoidance, WASD ตามระบบเดิม, navigation updates และ portal transition. ป้องกัน diagonal corner-cutting หากรองรับ 8 ทิศ. ทดสอบ click destination ที่อยู่บนบ้าน/น้ำให้เลือกจุดปลอดภัยหรือปฏิเสธอย่างเหมาะสม. กำหนด boundary และห้ามออกนอกแผนที่ผ่าน gate ที่ยังปิด. ตรวจทุก NPC approach, bridge, spawn, training และ portal marker ว่าเข้าถึงได้จริง

## 11 — Character Integration
ใช้ Male Novice asset และ animation controller เดิม ไม่สร้างตัวละครจาก code ทดแทน ใช้ Idle, Walk, Run, Attack, Hit, Death เฉพาะทิศทางที่มีภาพผ่าน QA ตรวจสอบ Asset Pack ที่มีอยู่ในโปรเจกต์ก่อน ไม่ถือว่า 8 ทิศทางครบทุก action. ปรับ pivot/scale/shadow ให้สัมพันธ์กับประตู ถนน อาคาร และ Corrupted Slime; ตรวจการสลับท่าทาง ไม่ลอย ไม่จม ไม่กระตุก. หากทิศทางขาด ให้รายงานและทดสอบเฉพาะทิศที่พร้อม ห้าม flip ภาพไม่สมมาตรโดยพลการ

## 12 — NPC Placement (G03)
ใช้ NPC data 10 จุดจาก JSON: Village Elder (tutorial), Blacksmith (refinement/crafting/repair), General Merchant (buy/sell), Potion Merchant, Warehouse Keeper, Class Trainer, Innkeeper, Village Guard, Teleport Master, Adventurer Guild Officer. ระยะ G01–G02 เตรียมจุดและ interaction metadata เท่านั้น หากยังไม่มีภาพ NPC ให้แจ้ง missing ไม่ทำ artwork ต่ำกว่ามาตรฐานหรืออ้างว่าร้านค้าใช้งานแล้ว

## 13 — Monster & Training Area (G03)
เชื่อม Corrupted Slime pack ที่มีในโปรเจกต์: idle/move/attack/hit/death, AI, respawn, EXP และ item drop. ใช้จุดเกิดจาก JSON. จำกัด monster AI ใน Training Ground และห้ามทำ damage ใน Safe Zone; ไม่ให้ไล่ตามข้ามสะพานเข้าตัวเมือง. ทดสอบเลือกเป้าหมาย โจมตี ตอบโต้ ตาย EXP loot pickup และ respawn. ใช้ระบบ Combat เดิม หากไม่มีให้ระบุ Pending Feature. ยังไม่ต้องทำ G03 ในงานรอบแรก

## 14 — Lighting / Environment Effects (G04)
Warm amber lantern glow, blacksmith fire, chimney smoke, river movement, dust, falling leaves, subtle fog, wind and ambient shadow. แยก effect จาก source ภาพเมื่อเหมาะสม มี setting ปิดเปิด; ไม่ใช้แสงทำลายรายละเอียดงานวาดมือ. เตรียม Day/Night ในอนาคต ไม่บังคับทำเต็มระบบตอนนี้

## 15 — Camera / Minimap
กล้อง Isometric follow player, configurable zoom, smooth movement และ bounds. รักษาสัดส่วนของ sprite. G02 ทดสอบ camera follow/bounds; G03 สร้าง minimap จาก terrain/map data แสดงตำแหน่งผู้เล่นจริง NPC, shops, blacksmith, warehouse, trainer, portals, boundary และ training ground ไม่ใช้ภาพคงที่ที่ marker ไม่สัมพันธ์พิกัด

## 16 — World Map Connection
เตรียมข้อมูล Greenwood Village (1–10), Mystic Forest (10–25), Forgotten Mine (25–40), Ancient Desert (40–60), Frozen Kingdom (60–80), Abyss of Darkness (80–99). Portal ID, source map/tile, target map/spawn, required level/quest และ enabled. ทั้งสอง portal ใน JSON ปิดไว้เพราะยังไม่ได้ยืนยัน scene ปลายทาง; เปิดได้เฉพาะเมื่อ target scene/spawn มีจริงและผ่านการทดสอบ. Training Ground ภายใน map นี้เดินข้ามสะพานได้ ไม่ต้องใช้ portal

## 17 — World Builder Studio (G05)
วางโครงสร้างรองรับ create/open/save/duplicate/resize map, tile paint/erase, place/move/scale/delete/duplicate object, rotation เฉพาะภาพรองรับ, layer management, searchable asset library, snap to grid, collision/navigation editor, NPC/monster/portal/safe zone/light placement, undo/redo, import/export, preview/playtest. Object data: stable ID, asset ID, position, scale, pivot, layer, Z, collision, interactive, occlusion. Publish ต้องมี draft/validation/version history/rollback และ RBAC ตาม Game Master Studio. ไม่ต้องทำ Full Editor ใน G01–G02

## 18 — Folder Structure
ใช้โครงสร้าง Engine เดิมเป็นหลัก โดยแนวทางคือ assets/environments/greenwood_village/{source,concepts,buildings,market,structures,furniture,vegetation,rocks,decorations,lighting,effects,tilesets,metadata,previews}; tilesets แยก grass/dirt/cobblestone/transitions/water/cliff. maps/greenwood_village/ เก็บ map_config, terrain, objects, collision, navigation, NPC, monster spawns, portals, safe zones และ scene. tools/asset_importer, tools/asset_validator, tools/world_builder. เก็บ ZIP input แยกจาก runtime asset และห้ามเขียนทับ source เดิม

## 19 — Asset Manifest / Registry
สร้าง manifest สำหรับ processed files ที่มีจริง: asset_id, asset_name, category, file_path, width, height, pivot_x/y (ระบุ px หรือ normalized), footprint_width/height (logical tile), collision_type/polygon, default_scale, render_layer, occlusion_enabled, walkable, interactive, animation, asset_status, version. Ground tile เพิ่ม tile_id, terrain_type, tile_width/height, transition_type, walkable, movement_cost, atlas_position. สถานะ Ready/Prototype/Needs Cleanup/Needs Alignment/Missing; validate paths, unique IDs, crop bounds, alpha, dimensions, required fields. ห้าม mark Ready หากยังไม่ผ่าน QA

## 20 — Performance
ใช้ texture atlas/compression, batching, culling, chunk loading, visible area rendering, asset cache และ particle optimization ตามความจำเป็น. ตั้งเป้า 60 FPS แต่รายงาน hardware, resolution, FPS และ memory จากผลทดสอบจริงก่อนอ้างประสิทธิภาพ. ถ้าเป็น web ให้ทดสอบ loading size, memory และ export ใน browser ตามแพลตฟอร์มเดิม

## 21 — Multiplayer Readiness
แยก static map data, client rendering, dynamic entities, collision/nav data, NPC/monster/portal state จาก server map state. Server ต้องตรวจ movement, collision, portal permission, safe zone และ combat เมื่อเข้าสู่ multiplayer. ไม่สร้างระบบ multiplayer ใหม่ทั้งหมดใน milestone นี้ และไม่เชื่อผล client ใน production

## 22 — Acceptance Criteria
G01: source ไม่เสียหาย; ตัดแยก PNG/atlas พร้อม registry; alpha ขอบภาพตรวจแล้ว; tiles ทดลอง 10×10; ทุก path ใน manifest มีจริง; รายงาน asset ที่ไม่ผ่านและ missing.

G02: เปิด scene Greenwood ได้จริง; terrain/object layers จาก official artwork; มีลานกลาง บ่อน้ำ ถนน อาคาร สะพาน แม่น้ำ spawn; Male Novice เดินได้; ไม่ทะลุอาคาร/ต้นไม้/กำแพงหรือลงน้ำ; ข้ามสะพานได้; depth sort ถูกต้องหน้า/หลัง; character scale และ isometric camera สอดคล้อง; NPC/Training/Portal จุดอ้างอิงพร้อมและยังปิด portal ที่ไม่พร้อม; ไม่มี blocking error; ทดสอบและส่งคำสั่งเปิด scene.

G03: NPC integration, minimap ตำแหน่งจริง, training/Slime/loot/EXP, safe zone และ portal ไปยัง scene ที่มีจริง. G04: visual effects, camera polish, performance. G05: editor ที่ใช้งานจริง พร้อม validation/rollback. เกณฑ์ G03–G05 ยังไม่ต้องผ่านในรอบนี้และไม่อ้างว่าทำเสร็จ

## 23 — Development Phases
- G01 Asset Preparation: ตรวจ source, แยกวัตถุ, cleanup transparency, ground tiles, manifest, registry, QA
- G02 Playable Map: import assets, assemble layout from JSON, ground/roads/buildings/well/river/bridge, collision/nav, player spawn, Male Novice, camera, test
- G03 Gameplay Integration: NPC, portals, safe zone enforcement, Corrupted Slime, combat, drop, minimap
- G04 Visual Enhancement: lighting, smoke, fire, water, ambient, camera polish, performance
- G05 World Builder Studio: map editor, asset library, collision/spawn/portal tools, save/load, preview and playtest

เริ่ม G01 และ G02 เท่านั้น หาก G01 มี asset ปัญหาสำคัญ ให้ใช้เฉพาะชิ้นที่ตรวจผ่านใน G02 และรายงานข้อจำกัด ไม่สร้างภาพใหม่เพื่อปกปิดปัญหา

## 24 — Documentation & Delivery
จัดทำ/อัปเดต GREENWOOD_VILLAGE_DESIGN.md, ENVIRONMENT_ASSET_SPEC.md, TILESET_SPECIFICATION.md, MAP_ARCHITECTURE.md, MAP_COLLISION_GUIDE.md, ASSET_MANIFEST.json, MISSING_ASSETS.md, WORLD_BUILDER_PLAN.md, PROJECT_STATUS.md, CHANGELOG.md, KNOWN_ISSUES.md ตามโครงสร้างเดิม. บันทึก input source, processed asset, crop/mask, issue, mapping, map changes, test command/output, screenshots หากทำได้, runtime result, วิธีเปิดเกมและทดสอบ

## 25 — Development Rules & START
รักษา art direction, existing features, source files และ Git history. ห้าม UI ปลอม, path ปลอม, ผลทดสอบปลอม, เปลี่ยน engine, ลงบริการเสียเงิน, ลบ source หรืออ้าง production readiness เมื่อเป็น prototype. หากไม่มี Engine/runtime ให้ทดสอบ static validation เท่าที่ทำได้และบอกชัดว่า runtime ยังไม่ทดสอบ

ให้เริ่มทันที: ตรวจ repo และ input pack → ตรวจ JSON/Blueprint → slice & cleanup → validate 10×10 tiles → registry/manifest → import → สร้าง scene ตาม layout → collision & navigation → เชื่อม Male Novice → ทดสอบเดิน สะพาน กล้อง depth → วาง metadata → บันทึกเอกสาร → ส่งมอบวิธีเปิดเล่นและรายงานผล G01/G02. หยุดก่อน G03 เพื่อให้เจ้าของเกมตรวจสอบและอนุมัติ

เป้าหมายคือ Greenwood Village ที่ประกอบด้วย artwork จริงจากเจ้าของเกม มีคุณภาพภาพสอดคล้องกับ Concept Art และสามารถเดินเล่นได้จริง ไม่ใช่การแสดงภาพตัวอย่างเพียงอย่างเดียว
