# Claude Code — Directional Animation Fix / Draft Asset Integration
อ่าน README.md และ manifest.json ก่อน ตรวจสอบโปรเจกต์เดิมและ Asset ที่มีอยู่จริง ห้ามเขียนทับ Asset ที่ผ่านการทดสอบแล้วโดยอัตโนมัติ
1. สร้างหรือแก้ Direction Resolver ให้ใช้ movement vector ที่แปลงเป็น screen-space และหันตาม target vector ก่อนโจมตี; จดจำทิศล่าสุดเมื่อหยุด
2. ใช้ State + Direction เป็น key ของ animation; ไม่ hardcode SE; ไม่ restart animation ทุก frame
3. Import เฉพาะ draft sequences ที่ตรวจสอบทิศทาง ท่าทาง ความต่อเนื่อง ขอบ alpha และ pivot แล้ว; frame count จาก manifest เป็นจำนวนจริง ไม่ใช่ target; ห้ามทำเฟรมซ้ำเพื่ออ้างว่าครบ
4. เดิม SE อยู่ใน reference ZIP ทั้งสองชุด ให้ merge เฉพาะเมื่อจำเป็น ไม่สร้างตัวละครซ้ำ; คงระบบ combat เดิมและไม่แก้ engine
5. Death อีก 7 ทิศยังไม่พร้อมใช้งาน ให้เก็บ source เป็น reference และรายงาน Missing Asset; ห้ามหมุน/กลับด้านหรือบิดภาพแทนการวาดจริงโดยพลการ
6. เพิ่ม debug panel แสดง state, direction, animation key, frame และ missing asset; ทดสอบเดิน/โจมตี 8 ทิศ โดยรายงานผลระบบแยกจากความครบถ้วนภาพ
7. ตรวจสอบขนาดตัวละครเทียบกับทิศ SE, ตำแหน่งเท้าและ animation impact event; damage ต้องมาจาก game logic ไม่ใช่ client visual
8. อัปเดต PROJECT_STATUS.md และ ASSET_REQUIREMENTS.md พร้อมระบุไฟล์ที่ขาด/ไม่ผ่าน และวิธีทดสอบ ห้ามอ้าง production ready
