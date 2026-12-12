# คำสั่ง Claude Code — Corrupted Slime

แตก ZIP และอ่าน README.md กับ manifest.json จากนั้นนำ Asset ไปไว้ใน assets/monsters/corrupted_slime/ โดยไม่ทับของเดิม สร้าง Monster Animation Controller ที่รองรับ 8 ทิศ N NE E SE S SW W NW ตามทิศบนหน้าจอ และ 5 สถานะ idle, move, attack, hit, death อ่านไฟล์ PNG ตามลำดับใน manifest ไม่ใช้ภาพ reference เป็น Sprite

- idle และ move loop; attack/hit เล่นครั้งเดียว; death เล่นครั้งเดียวค้างเฟรมสุดท้ายจน respawn
- ใช้ pivot (256,490) ใน canvas 512×512; ห้าม trim แต่ละเฟรมโดยไม่รักษา offset
- ถ้าใช้ Godot สร้าง SpriteFrames และตั้งค่า offset ให้จุดอ้างอิงอยู่บนพื้น; ใช้ AnimatedSprite2D หรือ 3D ตามโครงสร้างเดิม
- ใช้ท่า attack frame index 4 (เฟรมที่ 5) เป็น visual impact เท่านั้น; Server ตรวจสอบ damage
- ตั้งค่าความเร็วและค่าสถานะจาก config; ตัวเลขใน manifest เป็นเพียงค่าเสนอเพื่อทดสอบ
- ทดสอบร่วมกับ Male Novice: เดินไล่, โจมตี, โดนโจมตี, ตาย, ดรอปของ และเกิดใหม่
- ชุดนี้เป็น prototype ที่ใช้การ deform ภาพวาด ไม่ใช่ hand-drawn ทุกเฟรม ให้ตรวจขอบภาพ มุมกล้อง ทิศทาง จุดยึด และความต่อเนื่องก่อนใช้จริง ห้ามอ้างว่าผ่านการทดสอบถ้ายังไม่ได้ทดสอบ
