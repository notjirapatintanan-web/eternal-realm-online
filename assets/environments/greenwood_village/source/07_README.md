# Greenwood Village Complete Asset Pack V1.0
Eternal Realm Online | Environment Development Handoff | Prototype

## วิธีใช้กับ Claude Code
1. แตก ZIP ลงในโฟลเดอร์แยกภายในโปรเจกต์เดิม เช่น `incoming/greenwood_v1/` โดยไม่เขียนทับ asset หรือ source code เดิม
2. เปิดโปรเจกต์เดิมด้วย Claude Code และให้สิทธิ์อ่านโฟลเดอร์ที่แตกไฟล์แล้ว
3. ส่งคำสั่งนี้:

> ให้ตรวจสอบ Greenwood Village Complete Asset Pack V1.0 ที่อยู่ในโปรเจกต์ อ่าน 07_README.md, 06_Final_Development_Prompt.md และ 05_Map_Layout.json ให้ครบ ใช้ 04_Village_Layout.png เป็น Blueprint และภาพ 01–03 เป็นแหล่งอ้างอิงและ source asset ให้ลงมือพัฒนา G01 และ G02 ตาม Prompt รักษา Engine/Code เดิม ตรวจสอบ asset และทดสอบ scene จริง สรุปผลพร้อมวิธีเปิดเกมก่อนเริ่ม G03

4. หาก Male Novice และ Corrupted Slime ยังไม่ได้อยู่ในโปรเจกต์ ให้เพิ่ม pack ของตัวละคร/มอนสเตอร์จากงานก่อนหน้าแยกต่างหาก ZIP นี้ไม่รวมไฟล์เหล่านั้น
5. ตรวจผล G01/G02 ด้วยตนเองก่อนอนุมัติ phase ต่อไป

## ไฟล์ในชุด (7 รายการ)
- `01_Concept_Art.png` — ภาพต้นแบบเมือง (RGB)
- `02_Environment_Assets.png` — source sheet อาคารและวัตถุตกแต่ง (RGBA)
- `03_Ground_Tileset.png` — source sheet พื้นและภูมิประเทศ (RGBA)
- `04_Village_Layout.png` — แผนผัง top-down แบบ logical grid ที่สร้างจาก JSON
- `05_Map_Layout.json` — ข้อมูล map layout, terrain, footprint, collision, spawn, NPC, zones และ portal; พร้อม source filenames / SHA-256
- `06_Final_Development_Prompt.md` — Final Prompt ภาษาไทย 25 หัวข้อและลำดับการพัฒนา
- `07_README.md` — เอกสารนี้

## พิกัดและการตรวจสอบ
Map ขนาด 48×48 ช่อง, พิกัด [x,y] เริ่ม 0 มุมบนซ้าย. terrain_rows/collision_rows จัดเก็บ [y][x]. Blueprint และ JSON ใช้พิกัดเดียวกัน. ตรวจเส้นทางแบบ BFS 4 ทิศทางจาก player_spawn ไปยัง NPC, monster spawns, portals, สะพานและประตูแล้ว (18 จุด); ช่องเดินได้ 1,587 ช่องเข้าถึงได้ทั้งหมดใน logical grid. Portals ทั้ง 2 จุดปิดใช้งานเนื่องจากยังไม่ได้ตรวจ scene ปลายทาง. Collision ยังเป็นข้อมูลต้นแบบ ต้องปรับให้ตรงกับ footprint ของ PNG จริงและทดสอบใน Engine รวมถึงขอบ map และ diagonal movement.

## ข้อจำกัดสำคัญ
- ภาพต้นฉบับ 3 ไฟล์คง byte เดิมและความละเอียด 1448×1086 px; เปลี่ยนชื่อให้ตรงกับแพ็กเท่านั้น
- Source sheets มี alpha จริง แต่ยังไม่ได้ slice ออกเป็น PNG แยกชิ้น และพบขอบสีแดง/เหลืองบางบริเวณที่ต้อง cleanup. ห้ามลบสีจริงของวัตถุด้วยการ key สีแบบครอบคลุมทั้งหมด
- Ground tiles ยังไม่ได้ทดสอบ seamless tiling; ค่า 256×128 / 128×64 เป็นเป้าหมายไม่ใช่ขนาด source crop ที่ตรวจแล้ว
- JSON เป็นแบบแผนพัฒนา ไม่ใช่ไฟล์ scene Godot/Unity/เว็บที่เปิดเล่นได้ทันที; asset_hint เป็นชื่อเชิงความหมาย ไม่ใช่ file path ที่มีอยู่จริง
- แผนผังปรับรายละเอียดพิกัดจากข้อเสนอเดิมให้เข้ากับ grid 48×48 โดยรักษาโครงสร้างเมืองหลักไว้
- ไม่ได้ทดสอบ Game Engine, FPS, multiplayer หรือ production deployment ในชุดนี้
- ให้ใช้ G01/G02 เตรียมและทดสอบก่อนดำเนิน G03–G05
