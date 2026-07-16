# Pood

แอป dictation ไทย+อังกฤษบน macOS — กด hotkey ค้างเพื่อพูด แล้วข้อความจะถูกพิมพ์ลงแอปที่ focus อยู่ให้เอง (ถอดเสียงด้วย multimodal LLM ผ่าน [OpenRouter](https://openrouter.ai))

## ติดตั้ง (สำหรับผู้ใช้)

โหลด `Pood-x.y.z.dmg` จากหน้า [Releases](../../releases) → เปิดแล้วทำตาม `วิธีติดตั้ง.txt` ข้างใน

ต้องมี: macOS 14 ขึ้นไป + OpenRouter API key ของตัวเอง (ค่าใช้จ่าย ~0.01 บาทต่อการพูดหนึ่งครั้ง)

## วิธีใช้

| ปุ่ม | การทำงาน |
|---|---|
| Fn (🌐) กดค้าง | พูดแล้วปล่อยเพื่อพิมพ์ (push-to-talk) |
| Fn (🌐) กดสั้น | เริ่มอัดแบบ toggle — กดอีกทีเพื่อหยุดและพิมพ์ |
| Esc / คลิกแคปซูล | ยกเลิก |

เปลี่ยน hotkey / โมเดล / system prompt / คำศัพท์เฉพาะ ได้จากไอคอนไมค์บน menu bar → Settings
แนะนำตั้ง System Settings → Keyboard → "Press 🌐 key to" = **Do Nothing** เมื่อใช้ปุ่ม Fn

## Build จาก source

```bash
swift test              # รัน unit tests
./scripts/bundle.sh     # ได้ dist/Pood.app (ad-hoc signed)
./scripts/make-dmg.sh   # ได้ dist/Pood-<version>.dmg
```

SwiftPM ล้วน ไม่มี external dependency — spec ฉบับเต็มอยู่ที่ [SPEC.md](SPEC.md)

## สิทธิ์ที่แอปขอ

- **Microphone** — อัดเสียงเพื่อถอดความ (เสียงอยู่ใน memory เท่านั้น ไม่เก็บลง disk)
- **Accessibility** — จับ hotkey (CGEventTap) และวางข้อความลงแอปอื่น

API key เก็บใน Keychain · ประวัติการถอดเก็บใน memory หายเมื่อปิดแอป
