> [!WARNING]
> **เวอร์ชันทดสอบ (alpha)** ยังอาจมีบัค ทดสอบแล้วเฉพาะ iQOO 15 (PD2505) บน OriginOS 6
>
> **Alpha build** — may still have bugs. Tested only on the iQOO 15 (PD2505), OriginOS 6. The app follows the device language (Thai / English). See the [English README](../../blob/main/README.en.md) for install steps.

## มีอะไรใหม่ / What's new

- **หน้าตาใหม่แบบ dot-matrix ขาวดำ** · **New monochrome dot-matrix look**
- **แท็บ Island, Widgets และ Automation** · **Island, Widgets and Automation tabs**
- **Automation เพิ่มทริกเกอร์** หูฟัง, ที่ชาร์จ, เปิดแอป, Bluetooth, Wi-Fi, เวลา, แบตต่ำ, ปลดล็อก พร้อมเงื่อนไขสิ้นสุดและแม่แบบ · **More automation triggers**: headphones, charger, app, Bluetooth, Wi-Fi, time, low battery, unlock, with end conditions and templates
- **Automation สั่งงานเพิ่ม** Wi-Fi, Bluetooth, ข้อมูลมือถือ, โหมดเครื่องบิน, โหมดมืด, ประหยัดแบต, ห้ามรบกวน, ความสว่าง, เสียง, ปิดแอป (ผ่าน Shizuku) · **More automation actions** through Shizuku
- Profile รายเกมจับการเปิดเกมได้แม่นขึ้นบน OriginOS · Per-game profiles catch game launches more reliably on OriginOS
- ค่า FPS ใช้แบบเดิม (48 → 144, 60 → 120, 45 → 90) · Frame generation keeps the original values (48 → 144, 60 → 120, 45 → 90)

> [!NOTE]
> Automation ที่ใช้ Bluetooth จะขอสิทธิ์ Nearby devices ครั้งแรก · Bluetooth automations ask for the Nearby devices permission the first time.

## ติดตั้ง

1. ติดตั้ง [Shizuku](https://shizuku.rikka.app/) แล้วกด Start ผ่าน Wireless debugging
2. ดาวน์โหลดไฟล์ `.apk` ด้านล่าง แล้วกดติดตั้ง
3. เปิดแอป → **ตั้งค่าอัตโนมัติ** → อนุญาต Shizuku
4. เปิดสวิตช์ **Usage access** ให้ Origin Tweaks (ใช้กับ Profile รายเกม)
5. เพิ่มปุ่ม **แทรกเฟรม** ลง panel

ถ้าเคยติดตั้งเวอร์ชันที่ build เอง (debug) ไว้ ให้ถอนทั้ง **Origin Tweaks** และ **Origin Tweaks Helper** ก่อน เพราะลายเซ็นต่างกัน

## อยากให้ช่วยทดสอบ

- [ ] ตั้งค่าอัตโนมัติผ่านครบไหม
- [ ] เปิด 144 FPS แล้วในเกมขึ้น 144 จริงไหม (ดูจาก FPS meter ของ Ultra Game Mode)
- [ ] 90 / 120 FPS ใช้ได้ไหม (ยังไม่เคยทดสอบ)
- [ ] ปุ่มใน panel แสดงสถานะถูกไหม
- [ ] Profile รายเกม: เข้าเกมแล้วเปิดเอง ออกเกมแล้วคืนค่าไหม
- [ ] ปิดแล้วค่าต่างๆ กลับเป็นเหมือนเดิมไหม
- [ ] รุ่นอื่นนอกจาก iQOO 15 ใช้ได้ไหม

เจอปัญหาแจ้งได้ที่ [Issues](../../issues/new/choose) พร้อมบอกรุ่นเครื่องและเวอร์ชัน OriginOS

ตรวจสอบไฟล์ได้ด้วยไฟล์ `.sha256` ที่แนบมา
