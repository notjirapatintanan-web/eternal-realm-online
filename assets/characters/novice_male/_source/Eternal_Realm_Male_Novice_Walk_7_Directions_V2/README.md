# Eternal Realm Online — Male Novice Walk 7 Directions V2.0

ชุดอัปเดต Walk เท่านั้น: N, NE, E, S, SW, W, NW ทิศละ 8 ภาพ รวม 56 เฟรมที่แตกต่างกัน ไม่มีการกลับภาพหรือทำซ้ำเพื่อเติมจำนวน

- PNG RGBA 512 × 512, sprite sheet แยกทิศ 2048 × 1024 (4 columns × 2 rows), อ่านซ้ายไปขวาแล้วลงแถวถัดไป
- Pivot แนะนำ (256,490) pixels จากมุมซ้ายบน; FPS 9.09 (110 ms), loop true
- GIF preview เป็นพื้นสีเทาเพื่อให้ดูง่าย ไม่ใช่ไฟล์ runtime; PNG โปร่งใสจริง
- manifest.json มี path อ้างอิงจาก root ของแพ็ก และเป็น patch เฉพาะ animations.walk; ห้ามแทนที่ manifest เดิมทั้งไฟล์
- เก็บ walk_SE และทุก state อื่นเดิมไว้; อย่าลบ SE หรือ assets เดิม
- ภาพต้นฉบับเป็นแผ่นรวมที่แยกและปรับขนาดแล้ว ความสูงต้นฉบับราว 130–150 px; ไม่ใช่ภาพวาด native 512 px การเดินและอาวุธอาจต่างจากชุดเดิม ต้องตรวจดู GIF และทดสอบในเกมก่อน approve
- ตรวจจำนวนไฟล์ ความโปร่งใส hash เฟรมและจำนวนเฟรม GIF แล้ว; ยังไม่ได้ทดสอบ Godot หรือโปรเจกต์จริง
- ไม่ได้แก้ Run, Attack, Hit, Death หรือ Idle ในแพ็กนี้

เปิด previews/ALL_WALK.gif หรือ GIF รายทิศเพื่อตรวจการเดินก่อน import. อ่าน docs/START_CLAUDE_TH.md สำหรับคำสั่ง
