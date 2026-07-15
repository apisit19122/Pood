---
title: "Task: spike ยืนยันว่า CGEventTap .defaultTap ใช้สิทธิ์ Accessibility อย่างเดียว"
labels: [wayfinder:task]
status: closed
assignee: oat
blocked-by: []
parent: ../MAP.md
---

## Question

[Research: global hotkey แบบ hold-to-talk บน macOS](003-research-hold-to-talk-hotkey.md) สรุปว่า `CGEventTap` แบบ `.defaultTap` (active) วิ่งบนสิทธิ์ **Accessibility** โดยไม่ต้องขอ Input Monitoring — ตรงเป้า permission ของ pood (Microphone + Accessibility เท่านั้น) แต่ mapping นี้ Apple ไม่ได้ document ตรง ๆ (หลักฐานคือคำตอบ DTS ใน forum + VoiceInk ที่ ship จริง) จึงต้องยืนยันบนเครื่อง/เวอร์ชัน macOS จริงก่อน fix spec

งาน: เขียน Swift CLI/แอปจิ๋วที่สร้าง event tap `.defaultTap` จับ `flagsChanged` (Fn keyCode 63, Right ⌘ 54, Right ⌥ 61) แล้วทดสอบบนเครื่องจริง:

- แอปยังไม่ได้สิทธิ์อะไรเลย → `CGEvent.tapCreate` คืน nil / ระบบพา user ไปที่ TCC pane ไหน (ต้องเป็น Accessibility ไม่ใช่ Input Monitoring)
- ให้สิทธิ์ Accessibility อย่างเดียว → tap สร้างสำเร็จ, จับ key-down/key-up ของ Fn ได้ครบ, suppress event ได้
- ระหว่างทดสอบห้ามเรียก `CGRequestListenEventAccess` / `IOHIDRequestAccess` เพื่อไม่ให้ trigger Input Monitoring prompt
- บันทึกเวอร์ชัน macOS ที่ทดสอบ

## Progress (2026-07-15)

ส่วน AFK ทำเสร็จแล้ว:

- เขียน spike tool ไว้ที่ [prototype/eventtap_spike.swift](../../prototype/eventtap_spike.swift) — compile ผ่านด้วย Swift 6.3.3 (binary: `prototype/eventtap_spike`)
  - รายงานสถานะสิทธิ์แบบไม่ prompt: `AXIsProcessTrusted()` (Accessibility) + `CGPreflightListenEventAccess()` (Input Monitoring)
  - สร้าง tap แบบ `.defaultTap` (active) จับ `flagsChanged`/`keyDown`/`keyUp`, log ปุ่ม Fn (63) / Right ⌘ (54) / Right ⌥ (61)
  - flag `--suppress-fn` ทดสอบการกลืน event, flag `--seconds N` ออกอัตโนมัติ
  - **ไม่มี** การเรียก `CGRequestListenEventAccess` / `IOHIDRequestAccess` ตามข้อห้ามของ ticket
- **ผลเคสลบยืนยันแล้ว** บน macOS 26.5.1 (Build 25F80): process ที่ไม่มีสิทธิ์ใด ๆ (Accessibility=false, Input Monitoring=false) → `CGEvent.tapCreate` คืน `nil` โดยไม่ crash

## Checklist ส่วนที่ต้องทำบนเครื่องจริง (HITL)

รันใน Terminal ปกติ (ไม่ใช่ผ่าน agent) ทีละขั้น:

1. `cd /Users/oat/Documents/TestProjest/pood/prototype && ./eventtap_spike --seconds 15`
   - คาดหวัง: ถ้า Terminal ยังไม่มีสิทธิ์ → `tapCreate คืน nil`
   - **เช็คทันที**: เปิด System Settings > Privacy & Security แล้วดูว่า Terminal โผล่ (แบบยังไม่ติ๊ก) ใน pane **Accessibility** หรือ **Input Monitoring** — จดว่าเป็น pane ไหน
2. ติ๊กให้สิทธิ์ **Accessibility อย่างเดียว** กับ Terminal (ห้ามแตะ Input Monitoring) แล้วรันซ้ำ
   - คาดหวัง: `Accessibility: true`, `Input Monitoring: false`, สร้าง tap สำเร็จ
   - กด Fn / Right ⌘ / Right ⌥ จริง → ต้องเห็น `[flagsChanged]` ทั้งจังหวะกดลง (fn=true) และปล่อย (fn=false)
3. `./eventtap_spike --suppress-fn --seconds 15` แล้วกด Fn ค้าง
   - คาดหวัง: event ถูกกลืน — ระบบไม่ตอบสนองปุ่ม Fn (เช่น ไม่เด้ง emoji picker/เปลี่ยนภาษา) แต่ log ยังเห็น event
4. จดผลทั้งหมด (pane ที่ระบบพาไป, เวอร์ชัน macOS, พฤติกรรม suppress) ลง ticket นี้ แล้วปิดได้เมื่อครบ

HITL บางส่วน: ผู้ใช้ต้องเป็นคนกดอนุมัติ permission dialog และกดปุ่มทดสอบเอง — agent เตรียมโค้ด/checklist ให้

ผลลัพธ์: คำตอบยืนยัน (หรือหักล้าง) ว่า spec ระบุ permission = Microphone + Accessibility ได้จริง ถ้าหักล้าง ให้ระบุ fallback (เช่น ต้องเพิ่ม Input Monitoring หรือเปลี่ยนกลไก)

## Resolution (2026-07-15)

**ยืนยันแล้ว: `CGEventTap` แบบ `.defaultTap` ใช้สิทธิ์ Accessibility อย่างเดียวจริง** — spec ระบุ permission = Microphone + Accessibility ได้เลย ไม่ต้องมี fallback

ผลทดสอบบนเครื่องจริง (macOS 26.5.1, Build 25F80) โดยเจ้าของโปรเจกต์รัน checklist ครบทุกขั้น:

1. **เคสลบ** (Terminal ไม่มีสิทธิ์): `CGEvent.tapCreate` คืน `nil` โดยไม่ crash และ Terminal ไปโผล่ใน pane **Accessibility** (ไม่ใช่ Input Monitoring) — ยืนยัน mapping ที่ Apple ไม่ได้ document
2. **เคสบวก** (ติ๊ก Accessibility อย่างเดียว): output แสดง `Accessibility: true`, `Input Monitoring: false`, tap สร้างสำเร็จ, เห็น `[flagsChanged]` ของ Fn (63) / Right ⌘ (54) / Right ⌥ (61) ครบทั้งจังหวะกดลงและปล่อย
3. **Suppress**: `--suppress-fn` กลืน event ได้จริง — ระบบไม่ตอบสนองปุ่ม Fn (ไม่เด้ง emoji picker / ไม่เปลี่ยนภาษา) แต่ log ยังเห็น event

Asset: spike tool อยู่ที่ [prototype/eventtap_spike.swift](../../prototype/eventtap_spike.swift) (compile ด้วย Swift 6.3.3) — ใช้อ้างอิงตอน implement HotkeyManager จริงได้

หมายเหตุ: ห้ามเรียก `CGRequestListenEventAccess` / `IOHIDRequestAccess` ในแอปจริง เพื่อไม่ให้ trigger Input Monitoring prompt โดยไม่จำเป็น
