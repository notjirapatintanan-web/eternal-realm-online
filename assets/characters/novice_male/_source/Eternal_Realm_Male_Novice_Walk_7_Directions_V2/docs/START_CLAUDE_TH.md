# Walk directional patch — Claude Code

แตก ZIP อ่าน README.md, manifest.json และ docs/validation.json ตรวจสอบ Controller ปัจจุบันและ backup/git commit ก่อนแก้ไข

นำเข้าเฉพาะ animations.walk ของ N NE E S SW W NW จาก manifest โดยรักษา walk_SE, idle, run, attack, hit, death เดิมทั้งหมด ใช้ PNG แยกเฟรมหรือ Sprite Sheet 4×2 ตามลำดับ row-major จำนวน 8 เฟรม 512×512, FPS 9.09 loop. Pivot (256,490) ให้ปรับตามระบบพิกัด Engine จริงโดยไม่แก้ collision ตามรูปภาพ ตรวจเส้นขอบและขนาดเทียบ SE เดิมก่อนเปิดใช้งาน หากชุดใหม่ไม่ผ่านให้เก็บชุดเดิมและรายงานข้อบกพร่อง

เชื่อม Direction Resolver กับ movement vector หลังแปลง world-to-screen ตามกล้องจริง: N=(0,-1), NE=(1,-1), E=(1,0), SE=(1,1), S=(0,1), SW=(-1,1), W=(-1,0), NW=(-1,-1). แบ่งมุมเป็น 8 sectors; ใช้ dead zone เมื่อไม่มีการเคลื่อนที่ และคง last facing เมื่อหยุด. ป้องกัน restart ทุก frame; เลือก state+direction เมื่อมีการเปลี่ยนจริง. ไม่ flip/mirror, ไม่ rotate ภาพ, ไม่ใช้ SE ค้างทุกทิศ. Attack ต้องหันตามเป้าหมายด้วย resolver เดียวกัน แต่แพ็กนี้ไม่ได้เพิ่ม attack asset; รายงาน missing อย่างตรงไปตรงมา

ทดสอบ WASD, click-to-move, pathfinding เลี้ยว, stop-to-idle, เปลี่ยนทิศต่อเนื่อง ทั้ง 8 ทิศ รวม SE เดิม; เปิด debug state/facing/clip/frame. ตรวจ feet anchor, ความเร็วเดินและ gait loop, ความสม่ำเสมอของเครื่องแต่งกายและทิศดาบ. สรุปผล test จริงและไฟล์ที่แก้ไข ห้ามกล่าวว่าทุก animation ครบหรือพร้อม production. ไม่แก้ระบบ Gameplay อื่นโดยไม่จำเป็น
