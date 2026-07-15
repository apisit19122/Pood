---
title: "Research: global hotkey แบบ hold-to-talk บน macOS"
labels: [wayfinder:research]
status: closed
assignee: oat (claude session)
closed: 2026-07-15
blocked-by: []
parent: ../MAP.md
---

## Question

จะทำ global hotkey แบบกดค้าง (จับทั้ง key-down และ key-up) ด้วยกลไกไหน และควรใช้ปุ่มอะไร?

- กลไก: `CGEventTap` vs `NSEvent.addGlobalMonitorForEvents` vs Carbon `RegisterEventHotKey` — ตัวไหนจับ key-up ได้, ต้องใช้ permission อะไร, ทำงานตอนแอปอื่น focus อยู่ไหม
- ปุ่มที่เหมาะ: Fn, Right Option, Right Command หรือปุ่ม modifier เดี่ยว (Wisprflow ใช้ Fn) — ปุ่ม modifier เดี่ยวต้องใช้เทคนิคพิเศษอะไร, ชนกับ shortcut ระบบไหม
- การกันเหตุ edge case: กดค้างสั้นเกินไป (กดพลาด), ปล่อยปุ่มนอกจอ, แอปถูก interrupt

ผลลัพธ์: สรุป markdown แนบในตั๋ว พร้อมคำแนะนำกลไก + ปุ่ม default สำหรับ spec (ให้เปลี่ยนได้ใน Settings)

## Resolution (2026-07-15)

รายงานฉบับเต็ม (ทุกข้ออ้างอิง primary source): [003-hold-to-talk-hotkey-research.md](../assets/003-hold-to-talk-hotkey-research.md)

**กลไกที่แนะนำ: `CGEventTap` แบบ `.defaultTap` (active)** จับ `keyDown` + `keyUp` + `flagsChanged` — เป็นกลไกเดียวที่จับปุ่ม modifier เดี่ยว (Fn / Right ⌥ / Right ⌘) ได้ครบทั้งกดและปล่อย และ suppress ปุ่มไม่ให้ทะลุไปแอปหน้าได้

**เปรียบเทียบ 3 กลไก:**
- `CGEventTap .defaultTap` — จับได้ทุก event type, ใช้สิทธิ์ **Accessibility** (ไม่ต้อง Input Monitoring); `.listenOnly` ต่างออกไป: วิ่งบนสิทธิ์ **Input Monitoring** — จึงห้ามใช้ `.listenOnly` และห้ามแตะ `CGRequestListenEventAccess`
- `NSEvent.addGlobalMonitorForEvents` — observe อย่างเดียว (suppress ไม่ได้), ไม่เห็น event ของแอปตัวเอง (documented), ใช้สิทธิ์ Accessibility
- Carbon `RegisterEventHotKey` — จับ key-up ได้ (`kEventHotKeyReleased`) และไม่ต้องขอสิทธิ์เลย แต่ผูกกับปุ่ม modifier เดี่ยว/Fn ไม่ได้ → ตัดทิ้งสำหรับ use case นี้

**ปุ่ม default: Fn (keyCode 63, `kVK_Function`)** จับผ่าน `flagsChanged` + เช็ค keyCode เสมอ (flag `.function` ติดกับ F-keys/ปุ่มลูกศรด้วย) — ต้องให้ onboarding แนะนำผู้ใช้ตั้ง System Settings → Keyboard → "Press 🌐 key to" = **Do Nothing** ไม่งั้นชน emoji picker/dictation ของระบบ; ทางเลือกสำหรับคีย์บอร์ด non-Apple: Right Command (54), Right Option (61) — แยกซ้าย/ขวาด้วย keyCode ใน flagsChanged (flags มาตรฐานไม่แยก)

**Permission:** เป้า "ขอแค่ Microphone + Accessibility" เป็นจริงได้ — หลักฐานภาคสนามคือ VoiceInk ship จริงด้วย `.defaultTap` + Accessibility อย่างเดียว แต่ mapping นี้ Apple ไม่ได้ document ตรง ๆ → เปิดตั๋ว spike ยืนยันบนเครื่องจริงก่อน fix spec ([007-task-spike-eventtap-permission.md](007-task-spike-eventtap-permission.md))

**นโยบาย edge case สำหรับ spec:**
- Hybrid press แบบ VoiceInk: กดปล่อยเร็ว < 0.5s = toggle mode (กดอีกครั้งเพื่อหยุด), กดค้าง ≥ 0.5s = push-to-talk (ปล่อยแล้วหยุด) — แก้ปัญหากดพลาด/กดสั้นเกินในตัว
- Ignore key repeat (`isARepeat` / autorepeat)
- ยกเลิก hold เมื่อมี keyDown ปุ่มอื่นแทรกระหว่างถือ modifier
- ต้อง re-enable tap เมื่อเจอ `kCGEventTapDisabledByTimeout`/`ByUserInput`
- Failsafe: reset state การอัดเมื่อ key-up หายไป (secure input, screen lock, tap ถูก disable)
- ไลบรารี KeyboardShortcuts (sindresorhus) รองรับ onKeyUp แต่ทำ Fn/modifier-only ไม่ได้ → เขียน tap เองตามแนว VoiceInk
