---
title: "Grilling: ประกอบ spec สุดท้ายของ pood"
labels: [wayfinder:grilling]
status: closed
assignee: oat
blocked-by:
  [
    "001-research-openrouter-audio.md",
    "002-research-macos-text-insertion.md",
    "003-research-hold-to-talk-hotkey.md",
    "004-prototype-transcription-quality.md",
    "005-grilling-overlay-ux.md",
    "007-task-spike-eventtap-permission.md",
    "008-grilling-timeout-error-policy.md",
  ]
parent: ../MAP.md
---

## Question

รวมทุกการตัดสินใจจาก ticket ก่อนหน้าเป็น spec ฉบับเดียวที่เปิด session ใหม่มา implement ได้เลย ระหว่างประกอบต้องเคาะเรื่องที่เหลือ (ดูหมอกใน MAP.md):

- นโยบาย latency / timeout / retry / แสดง error (ใช้ตัวเลขจริงจาก prototype)
- โครงสร้างแอป: module แบ่งยังไง (hotkey, recorder, OpenRouter client, injector, overlay, settings, history)
- ที่เก็บข้อมูล: API key ใน Keychain, history เก็บที่ไหน/นานแค่ไหน, custom dictionary เก็บ/แก้ยังไง
- หน้า Settings มีอะไรบ้าง (API key, โมเดล, prompt, hotkey, จัดการ dictionary)
- Permission onboarding: ขอ Microphone / Accessibility ตอนไหน ยังไง

ผลลัพธ์: `SPEC.md` ในโปรเจกต์ — เมื่อปิดตั๋วนี้ แผนที่ถึง destination

---

## Resolution (2026-07-15)

Grilling session สุดท้ายกับเจ้าของ เคาะเรื่องที่ค้างครบทุกข้อ แล้วประกอบ **[SPEC.md](../../SPEC.md)** ฉบับเต็ม (รวมมติจากทั้ง 7 ตั๋วก่อนหน้า) — แผนที่ถึง destination

มติใหม่จาก session นี้:

1. **History: ไม่เก็บถาวร** — อยู่ใน memory เท่านั้น (หายเมื่อปิดแอป), cap 50 รายการ, ดูจาก tab History ในหน้าต่าง Settings พร้อมปุ่ม copy
2. **Custom dictionary**: ไฟล์ `~/Library/Application Support/pood/dictionary.txt` (คำละบรรทัด, `#` comment) — แก้ได้ทั้ง Settings UI และแก้ไฟล์ตรง ๆ, โหลดใหม่ก่อนส่งทุก request
3. **API key**: Keychain (`kSecClassGenericPassword`)
4. **Settings 4 tab**: General (key/โมเดล/hotkey/เพดานอัด) · Prompt (แก้ได้ + คืนค่า v2-strict) · Dictionary · History
5. **เพดานเวลาอัด**: default 120 วิ (ปรับ 30–300 วิ) — ครบแล้วหยุดอัดอัตโนมัติและส่งถอดทันที
6. **Onboarding**: wizard ครั้งแรกแบบ step-by-step (API key → Microphone → Accessibility พร้อม poll `AXIsProcessTrusted()` → เตือนตั้งปุ่ม 🌐 → ทดลองพูด)
7. **โครงโปรเจกต์: สไตล์ Plae** (`/Users/oat/Projects/Plae`) — SwiftPM: `PoodKit` library + `Pood` executable + `PoodTests`, `scripts/bundle.sh` ประกอบ `dist/Pood.app` + ad-hoc sign, Info.plist มี `LSUIElement` + `NSMicrophoneUsageDescription`
8. **Module**: 13 ไฟล์แบนใน `Sources/PoodKit` (AppDelegate, DictationController, HotkeyManager, AudioRecorder, OpenRouterClient, TranscriptionService, TextInjector, OverlayPanel, OnboardingWindow, SettingsWindow, SettingsStore, KeychainHelper, DictionaryStore, HistoryStore)

Asset: [SPEC.md](../../SPEC.md)
