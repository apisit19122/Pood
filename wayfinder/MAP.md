---
title: "pood — แอป dictation ไทย+อังกฤษบน macOS"
labels: [wayfinder:map]
status: closed
---

# pood — แอป dictation ไทย+อังกฤษบน macOS

## Destination

Spec พร้อมลงมือ implement สำหรับแอป **pood**: menu bar app บน macOS (Swift + SwiftUI) แบบ Wisprflow — กด hotkey ค้างเพื่อพูด (ไทย+อังกฤษปนกัน) → ส่งเสียงให้ multimodal LLM ผ่าน OpenRouter ถอดความ+ลบคำอืมอา → ข้อความถูกพิมพ์ลงแอปที่ focus อยู่ แผนที่นี้จบเมื่อทุกการตัดสินใจถูกเคาะครบและมี spec ที่เปิด session ใหม่มา implement ได้เลย

## Notes

- โดเมน: macOS native app (Swift + SwiftUI), speech-to-text ผ่าน OpenRouter API, ใช้ส่วนตัวบนเครื่องเดียว
- Skill ที่ควรใช้: `/grilling` + `/domain-modeling` สำหรับ ticket ประเภท grilling, `/prototype` สำหรับ prototype, `/research` สำหรับ research
- ภาษาสื่อสาร: ไทย (ศัพท์เทคนิคคงรูปอังกฤษ)
- การตัดสินใจที่เคาะแล้วตอนตั้งแผนที่ (charting session):
  - รูปแบบ: system-wide dictation, hold-to-talk (กด hotkey ค้างขณะพูด ปล่อยแล้วส่งถอด)
  - STT: multimodal LLM ผ่าน OpenRouter (ส่งไฟล์เสียงตรงให้โมเดล ไม่ใช้ Whisper แยก) — โจทย์หลักคือ code-switching ไทย+อังกฤษ
  - ข้อความที่ได้: เก็บคำพูดเดิม ลบ filler (เออ/อ่า) เติมวรรคตอน — ทำใน LLM call เดียวกับการถอด
  - Overlay indicator แบบ Wisprflow: กดค้าง = แถบไมค์ลอยขึ้น, ปล่อย = สถานะกำลังโหลด, ได้ข้อความแล้ว = ติ๊กถูก
  - Scope v1 รวม: หน้า Settings (API key/โมเดล/prompt), ประวัติการถอดเสียง (history), custom dictionary
- Tracker: local-markdown — ticket เป็นไฟล์ใน `tickets/`, สถานะ/assignee/blocked-by อยู่ใน frontmatter, ticket ที่ open + ไม่มี assignee + blocked-by ปิดครบแล้ว = frontier

## Decisions so far

<!-- one line per closed ticket -->

- [Research: OpenRouter รองรับ audio input ยังไงบ้าง](tickets/001-research-openrouter-audio.md) — ส่งเสียงเป็น `input_audio` (base64) ผ่าน chat completions ได้; ตัวเต็งคือ `google/gemini-2.5-flash` (หลัก), `gemini-2.5-flash-lite` (ประหยัด), `openai/gpt-audio-mini` (สำรอง); Voxtral ตัดทิ้งเพราะไม่รองรับไทย
- [Research: วิธีแทรกข้อความลงแอปที่ focus อยู่บน macOS (รองรับอักษรไทย)](tickets/002-research-macos-text-insertion.md) — ใช้ Clipboard + จำลอง Cmd+V เป็นวิธีหลัก (save/restore + mark transient), CGEventKeyboardSetUnicodeString แบบ chunk ≤20 UTF-16 units เป็น fallback, AXUIElement อ่านอย่างเดียว; permission ขอแค่ Microphone + Accessibility (ไม่ต้อง Input Monitoring); เช็ค Secure Input ก่อน insert ทุกครั้ง
- [Research: global hotkey แบบ hold-to-talk บน macOS](tickets/003-research-hold-to-talk-hotkey.md) — ใช้ `CGEventTap` แบบ `.defaultTap` จับ keyDown/keyUp/flagsChanged (สิทธิ์ Accessibility อย่างเดียว — ห้ามใช้ `.listenOnly` ที่ต้อง Input Monitoring); ปุ่ม default = Fn (63) พร้อมทางเลือก Right ⌘ (54) / Right ⌥ (61); hybrid press 0.5s (สั้น = toggle, ค้าง = push-to-talk); Carbon ตัดทิ้งเพราะทำ modifier เดี่ยวไม่ได้; ต้องแนะนำผู้ใช้ตั้ง "Press 🌐 key to" = Do Nothing
- [Prototype: ทดสอบถอดเสียงไทย+อังกฤษจริงผ่าน OpenRouter และเลือกโมเดล](tickets/004-prototype-transcription-quality.md) — default = `google/gemini-2.5-flash-lite` + prompt `v2-strict` (คะแนนเจ้าของ 9-10), สำรอง = `openai/gpt-audio-mini` (เร็วกว่าแต่ชื่อเฉพาะไทยเพี้ยน), `gemini-2.5-flash` ตัดทิ้ง (เว้นวรรคคำไทยผิด); dictionary inject ต่อท้าย system prompt ได้ผลจริง; latency จริง 4.5–6.4 วิ (คลิป 12–25 วิ)
- [Grilling: ออกแบบ overlay แถบไมค์ (อัด → โหลด → ติ๊กถูก)](tickets/005-grilling-overlay-ux.md) — แคปซูลกลางล่างจอที่มี keyboard focus; อัด = ไมค์+waveform จริง+เวลา mm:ss, โหลด = จุดสามจุดวิ่ง, สำเร็จ = ติ๊กเขียว ~1 วิ, ล้มเหลว = กากบาทแดง+ข้อความ ~3 วิ / เคส Secure Input = ส้ม "คัดลอกไว้แล้ว — กด ⌘V" ~5 วิ; Esc หรือคลิกแคปซูล = ยกเลิกทุก state; NSPanel non-activating, level .statusBar, canJoinAllSpaces+fullScreenAuxiliary
- [Grilling: นโยบาย timeout / retry / error ของการถอดเสียง](tickets/008-grilling-timeout-error-policy.md) — timeout 30 วิ/attempt; retry อัตโนมัติ 1 ครั้งโมเดลเดิม (ไม่ failover); silent failure = usage 0/0 หรือผลว่างทั้งที่อัดเกิน ~2 วิ; ไม่เก็บเสียงเมื่อ fail สุดท้าย; retry ขึ้น "กำลังลองใหม่…"; ไม่ stream รอทั้งก้อน; เพิ่ม state เงียบจริง = capsule เทา "ไม่ได้ยินเสียงพูด" ~2 วิ
- [Task: spike ยืนยันว่า CGEventTap .defaultTap ใช้สิทธิ์ Accessibility อย่างเดียว](tickets/007-task-spike-eventtap-permission.md) — ยืนยันบนเครื่องจริง (macOS 26.5.1): tapCreate ไม่มีสิทธิ์คืน nil และระบบพาไป pane Accessibility (ไม่ใช่ Input Monitoring), ให้ Accessibility อย่างเดียว → tap สำเร็จ+จับ Fn/Right ⌘/Right ⌥ ครบ, suppress Fn ได้จริง; spec fix permission = Microphone + Accessibility ได้เลย
- [Grilling: ประกอบ spec สุดท้ายของ pood](tickets/006-grilling-final-spec.md) — เคาะเรื่องค้างครบ (history in-memory 50 รายการไม่เก็บถาวร, dictionary.txt + UI, API key ใน Keychain, Settings 4 tab, เพดานอัด 120 วิ, onboarding wizard, โครงโปรเจกต์สไตล์ Plae/SwiftPM 13 module) แล้วประกอบ **[SPEC.md](../SPEC.md)** — **แผนที่ถึง destination**

## Not yet specified

(ว่าง — หมอกเคลียร์หมดแล้ว แผนที่ถึง destination)

## Out of scope

- Launch at login และเสียง feedback ตอนเริ่ม/จบอัด — ตัดออกจาก v1 โดยเจ้าของโปรเจกต์
- Streaming real-time transcription — สถาปัตยกรรมเลือกแบบอัดจบแล้วส่งทั้งก้อน (batch) เพราะใช้ LLM ผ่าน OpenRouter
- โหมด rewrite / เปลี่ยนโทนข้อความ (ทางการ, สรุป, แปล) — เก็บไว้เป็นเฟสหลัง
- Distribution / code signing / notarization สำหรับแจกภายนอก — แอปใช้ส่วนตัวบนเครื่องเดียว
