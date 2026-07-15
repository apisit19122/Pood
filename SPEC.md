# pood — SPEC (v1)

> แอป dictation ไทย+อังกฤษบน macOS: menu bar app (Swift + SwiftUI) แบบ Wisprflow —
> กด hotkey ค้างเพื่อพูด → ส่งเสียงให้ multimodal LLM ผ่าน OpenRouter ถอดความ+ลบ filler →
> ข้อความถูกพิมพ์ลงแอปที่ focus อยู่
>
> Spec นี้คือปลายทางของแผนที่ [wayfinder/MAP.md](wayfinder/MAP.md) — ทุกการตัดสินใจผ่านการ
> research / prototype / grilling / spike บนเครื่องจริงแล้ว เปิด session ใหม่มา implement ได้เลย

## 1. ภาพรวมและ flow หลัก

State machine ของ `DictationController`:

```
idle ──กด hotkey──▶ recording ──ปล่อย/ครบเพดาน──▶ transcribing ──สำเร็จ──▶ inserting ──▶ success (ติ๊กเขียว ~1 วิ) ──▶ idle
                        │                              │                      │
                        │ อัด < ~2 วิ + ผลว่าง          │ fail ครั้งแรก          │ Secure Input
                        ▼                              ▼                      ▼
                    silent (เทา ~2 วิ)            retrying (1 ครั้ง)      copied (ส้ม ~5 วิ: "คัดลอกไว้แล้ว — กด ⌘V")
                                                       │ fail อีก
                                                       ▼
                                                  error (แดง ~3 วิ)

Esc หรือคลิก capsule = ยกเลิกได้ทุก state (ทิ้งเสียง/ทิ้ง request, fade หายเฉย ๆ ไม่มีแจ้งเตือน)
```

- โหมดกด: **hybrid** — กดค้าง > 0.5 วิ = push-to-talk (ปล่อยแล้วส่ง), กดสั้น < 0.5 วิ = toggle (กดอีกทีเพื่อหยุดและส่ง)
- ไม่ใช้ streaming — รอ response ทั้งก้อน ตรวจความถูกต้องครบก่อน แล้ววางข้อความทีเดียว

## 2. โครงโปรเจกต์ (สไตล์ Plae — ดู `/Users/oat/Projects/Plae` เป็นแม่แบบ)

SwiftPM ล้วน ไม่ใช้ Xcode project: library target + executable บาง ๆ + สคริปต์ประกอบ .app

```
Package.swift                    — platforms: [.macOS(.v14)]; targets: PoodKit, Pood (exe), PoodTests
Sources/Pood/main.swift          — entry บาง ๆ (NSApplication + AppDelegate)
Sources/PoodKit/
  AppDelegate.swift              — ประกอบทุกส่วน + NSStatusItem (menu bar: เปิด Settings… / ออกจากแอป)
  DictationController.swift      — state machine ตามข้อ 1
  HotkeyManager.swift            — CGEventTap (ข้อ 3)
  AudioRecorder.swift            — AVAudioEngine (ข้อ 4)
  OpenRouterClient.swift         — HTTP client ต่อ OpenRouter (ข้อ 5)
  TranscriptionService.swift     — นโยบาย timeout/retry/silent-failure (ข้อ 6)
  TextInjector.swift             — แทรกข้อความ (ข้อ 7)
  OverlayPanel.swift             — NSPanel แคปซูล (ข้อ 8)
  OnboardingWindow.swift         — wizard ครั้งแรก (ข้อ 9)
  SettingsWindow.swift           — 4 tab (ข้อ 10)
  SettingsStore.swift            — UserDefaults (ข้อ 11)
  KeychainHelper.swift           — API key ใน Keychain (ข้อ 11)
  DictionaryStore.swift          — dictionary.txt (ข้อ 11)
  HistoryStore.swift             — in-memory 50 รายการ (ข้อ 11)
Tests/PoodTests/                 — unit tests (ข้อ 13)
scripts/bundle.sh                — swift build -c release → ประกอบ dist/Pood.app → codesign --force --sign -
scripts/Info.plist               — ดูข้อ 12
```

## 3. Hotkey — `HotkeyManager`

อ้างอิง: [งานวิจัย hotkey](wayfinder/assets/003-hold-to-talk-hotkey-research.md), spike ยืนยันบนเครื่องจริง
([prototype/eventtap_spike.swift](prototype/eventtap_spike.swift), macOS 26.5.1)

- ใช้ `CGEvent.tapCreate` แบบ **`.defaultTap`** (active) จับ `flagsChanged` + `keyDown`/`keyUp`
  — ใช้สิทธิ์ **Accessibility อย่างเดียว** (ยืนยันแล้ว: ไม่มีสิทธิ์ → คืน `nil` และระบบพาไป pane Accessibility)
- **ห้าม**เรียก `CGRequestListenEventAccess` / `IOHIDRequestAccess` — จะ trigger Input Monitoring prompt โดยไม่จำเป็น
- **ห้าม**ใช้ `.listenOnly` (ต้องขอ Input Monitoring) และห้ามใช้ Carbon `RegisterEventHotKey` (จับ modifier เดี่ยวไม่ได้)
- ปุ่ม (เลือกได้ใน Settings): **Fn (keyCode 63) = default**, Right ⌘ (54), Right ⌥ (61)
- Hybrid press: จับเวลา keyDown→keyUp — < 0.5 วิ = เข้าโหมด toggle, ≥ 0.5 วิ = push-to-talk
- Suppress: เมื่อใช้ Fn ให้กลืน event (คืน `nil` จาก callback) กันระบบเด้ง emoji picker/เปลี่ยนภาษา (spike ยืนยันว่ากลืนได้จริง)
- จับ **Esc** ระหว่าง recording/transcribing เพื่อยกเลิก (ผ่าน tap เดียวกัน — กลืน event เฉพาะตอนแอปกำลังทำงาน)
- tap ถูก disable โดยระบบได้ (`tapDisabledByTimeout`) — ต้อง re-enable ใน callback
- Onboarding/README ต้องแนะนำตั้ง System Settings → Keyboard → "Press 🌐 key to" = **Do Nothing** เมื่อใช้ปุ่ม Fn

## 4. อัดเสียง — `AudioRecorder`

- `AVAudioEngine` อัดเป็น **WAV 16 kHz mono 16-bit PCM** (Gemini downsample เองอยู่แล้ว ไฟล์เล็ก อัพโหลดเร็ว)
- ปล่อยค่า metering (RMS level) แบบ real-time ให้ overlay วาด waveform จริง
- **เพดานเวลาอัด: default 120 วิ** (ตั้งได้ 30–300 วิใน Settings) — ครบเพดานแล้ว**หยุดอัดอัตโนมัติและส่งถอดทันที** (เหมือนผู้ใช้ปล่อยปุ่ม)
- จำความยาวที่อัดจริงไว้ — ใช้ตัดสิน "เงียบจริง" (ข้อ 6.3)
- เสียงอยู่ใน memory / temp file เท่านั้น — **ไม่เก็บถาวร** ทุกกรณี (สำเร็จหรือ fail ก็ทิ้ง)

## 5. OpenRouter — `OpenRouterClient`

อ้างอิง: [งานวิจัย OpenRouter audio](wayfinder/assets/001-openrouter-audio-research.md),
[prototype/proto_lib.py](prototype/proto_lib.py) (โครง request ที่พิสูจน์แล้ว)

- `POST https://openrouter.ai/api/v1/chat/completions` — header `Authorization: Bearer <key>`
- Body (ตามที่ prototype ใช้จริง):

```json
{
  "model": "google/gemini-2.5-flash-lite",
  "messages": [
    { "role": "system", "content": "<system prompt — ข้อ 5.1>" },
    { "role": "user", "content": [
      { "type": "text", "text": "ถอดเสียงไฟล์นี้" },
      { "type": "input_audio", "input_audio": { "data": "<base64 wav>", "format": "wav" } }
    ]}
  ],
  "usage": { "include": true }
}
```

- **โมเดล default: `google/gemini-2.5-flash-lite`** (คะแนนเจ้าของ 9–10, cost ~$0.0002/คลิป, latency 4.5–6.4 วิ ต่อคลิป 12–25 วิ)
- **โมเดลสำรอง (ผู้ใช้สลับเองใน Settings): `openai/gpt-audio-mini`** (เร็วกว่าแต่ชื่อเฉพาะไทยเพี้ยน) — **ไม่มี failover อัตโนมัติ**
- ห้ามใช้ `google/gemini-2.5-flash` (แทรกช่องว่างระหว่างคำไทย — ตกรอบจาก prototype)

### 5.1 System prompt — default `v2-strict` (ข้อความตรงจาก prototype ที่ชนะการทดสอบ)

```
You are a dictation transcription engine.
- ผู้พูดพูดภาษาไทยปนอังกฤษ (code-switching) ถอดตามที่พูดจริงทุกคำ
- คำที่พูดเป็นภาษาอังกฤษ ให้สะกดเป็นภาษาอังกฤษ ห้ามแปลเป็นไทย
- ลบเฉพาะ filler words: เอ่อ, อ่า, อืม, แบบว่า, um, uh, like
- เติมวรรคตอนและเว้นวรรคให้อ่านง่าย แต่ห้ามแก้คำ ห้ามสรุป ห้ามเพิ่มเนื้อหา
- ถ้าเสียงเงียบหรือไม่มีคำพูด ให้ตอบข้อความว่าง
- ตอบเฉพาะ transcript เท่านั้น ห้ามมีคำอธิบายหรือ markdown
```

- ผู้ใช้แก้ prompt ได้ใน Settings (tab Prompt) + ปุ่ม "คืนค่า default"
- **Dictionary inject**: ถ้า dictionary ไม่ว่าง ต่อท้าย system prompt:
  `\n\nคำศัพท์เฉพาะที่อาจปรากฏในเสียง — ถ้าได้ยินคำเหล่านี้ให้สะกดตามนี้เป๊ะ ๆ: <คำคั่นด้วย ", ">`
  (พิสูจน์แล้วว่าได้ผล — "CGEventTap" สะกดถูกทุกครั้ง)

## 6. นโยบาย timeout / retry / error — `TranscriptionService`

ตามมติ [ticket 008](wayfinder/tickets/008-grilling-timeout-error-policy.md):

1. **Timeout: 30 วิคงที่ต่อ attempt**
2. **Retry อัตโนมัติ 1 ครั้ง โมเดลเดิม** เมื่อเจอ HTTP error / timeout / silent failure — worst case รอรวม ~60 วิ; attempt ที่สอง overlay ขึ้น "กำลังลองใหม่…"
3. **เกณฑ์ silent failure** (HTTP 200 แต่ใช้ไม่ได้) — นับเป็น fail เมื่อ:
   - `usage` เป็น 0/0 หรือหายไปจาก response
   - ผลว่างทั้งที่อัดนานเกิน ~2 วิ
   - ผลว่างจากคลิปสั้นกว่า ~2 วิ = **เงียบจริง** → state เทา "ไม่ได้ยินเสียงพูด" ~2 วิ (ไม่ retry ไม่นับ fail)
4. Fail ครบ 2 attempt → กากบาทแดง "ถอดเสียงไม่สำเร็จ" ~3 วิ — **เสียงถูกทิ้ง** ผู้ใช้พูดใหม่
5. Esc ยกเลิกได้ทุกจังหวะ (ทิ้ง request ที่ค้างอยู่)

## 7. แทรกข้อความ — `TextInjector`

อ้างอิง: [งานวิจัย text insertion](wayfinder/assets/002-macos-text-insertion-research.md)

1. **เช็ค Secure Input ก่อนทุกครั้ง** (`IsSecureEventInputEnabled()`) — ถ้าติด (เช่น ช่อง password):
   เขียนข้อความลง clipboard (ไม่ restore) แล้วแสดง state ส้ม **"คัดลอกไว้แล้ว — กด ⌘V เพื่อวาง"** ~5 วิ
2. **ทางหลัก: Clipboard + จำลอง Cmd+V**
   - save clipboard เดิม → เขียน transcript + mark **`org.nspasteboard.TransientType`** → ยิง Cmd+V สังเคราะห์ (CGEvent) → หน่วงสั้น ๆ แล้ว restore clipboard เดิม
3. **Fallback: `CGEventKeyboardSetUnicodeString`** แบบ chunk ละ **≤ 20 UTF-16 code units** — ใช้เมื่อวิธี clipboard ใช้ไม่ได้
4. `AXUIElement` = อ่านอย่างเดียว (เช็ค focused element) — ห้ามใช้เขียนข้อความ (Electron/web เสียบ่อย)

## 8. Overlay — `OverlayPanel`

ตามมติ [ticket 005](wayfinder/tickets/005-grilling-overlay-ux.md) + state เพิ่มจาก 008:

- **NSPanel**: `.nonactivatingPanel` (ห้ามแย่ง focus), `level = .statusBar`,
  `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]`,
  ไม่มี title bar/เงา, รับ mouse click โดยไม่ activate แอป
- แคปซูล (pill) **กลางล่างของจอที่มี keyboard focus** (`NSScreen.main`) ลอยเหนือขอบล่าง ~20–60px,
  สูง ~36–44px กว้างยืดตามเนื้อหา (~160–220px ขณะอัด), พื้นหลังเข้มโปร่งแสง (dark material)
- States:
  | State | หน้าตา | อยู่นาน |
  |---|---|---|
  | recording | ไมค์ + waveform จริงจาก metering + เวลา mm:ss | จนปล่อย/ครบเพดาน |
  | transcribing | จุดสามจุดวิ่ง (แคปซูลหดเล็กน้อย) | จนได้ผล |
  | retrying | จุดสามจุด + ข้อความเล็ก "กำลังลองใหม่…" | attempt 2 |
  | success | ติ๊กเขียว | ~1 วิ + fade ~0.2–0.3 วิ |
  | error | กากบาทแดง + "ถอดเสียงไม่สำเร็จ" | ~3 วิ |
  | copied (Secure Input) | ไอคอนส้ม + "คัดลอกไว้แล้ว — กด ⌘V เพื่อวาง" | ~5 วิ |
  | silent | แคปซูลเทา + "ไม่ได้ยินเสียงพูด" | ~2 วิ |
- Esc หรือคลิกแคปซูล = ยกเลิก/ปิด ทุก state, fade หายเฉย ๆ

## 9. Onboarding — `OnboardingWindow` (ครั้งแรกเท่านั้น)

Wizard แบบ step-by-step เปิดอัตโนมัติเมื่อยังไม่เคยตั้งค่าครบ (เก็บ flag ใน UserDefaults):

1. **API key** — กรอก OpenRouter key + ปุ่มทดสอบ (ยิง request สั้น ๆ) → เก็บลง Keychain
2. **Microphone** — ปุ่มขอสิทธิ์ (ระบบเด้ง prompt เอง — ต้องมี `NSMicrophoneUsageDescription`)
3. **Accessibility** — ปุ่มเปิด pane `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility` + แอป **poll `AXIsProcessTrusted()`** จนผ่านแล้วเดินหน้าต่อเอง
4. **ปุ่ม 🌐** — เตือนตั้ง "Press 🌐 key to: Do Nothing" (เฉพาะเมื่อ hotkey = Fn)
5. **ทดลองพูดครั้งแรก** — ให้กดค้างพูดสั้น ๆ เห็นผลจริงจบ wizard

หลังจบ ไม่โผล่อีก — ถ้าสิทธิ์หายภายหลัง (tap สร้างไม่ได้/ไมค์ถูกปิด) ให้ menu bar icon แสดงสถานะเตือน + คลิกแล้วพาไปขั้นที่ขาด

## 10. Settings — `SettingsWindow` (4 tab)

| Tab | เนื้อหา |
|---|---|
| **General** | API key (SecureField + ปุ่มทดสอบ) · โมเดล (dropdown: `google/gemini-2.5-flash-lite` default, `openai/gpt-audio-mini` + ช่องกรอก model id เอง) · Hotkey (Fn / Right ⌘ / Right ⌥) · เพดานเวลาอัด (30–300 วิ, default 120) |
| **Prompt** | textarea แก้ system prompt + ปุ่ม "คืนค่า default (v2-strict)" |
| **Dictionary** | list คำ + เพิ่ม/ลบผ่าน UI (sync กับไฟล์ ข้อ 11) |
| **History** | รายการล่าสุด ≤ 50 (ข้อความ + เวลา + โมเดล) + ปุ่ม copy ต่อแถว |

## 11. ที่เก็บข้อมูล

| ข้อมูล | ที่เก็บ | รายละเอียด |
|---|---|---|
| API key | **Keychain** | `kSecClassGenericPassword` (service เช่น `com.oat.pood`, account `openrouter`) — `KeychainHelper` |
| โมเดล / hotkey / prompt / เพดานอัด / onboarding flag | **UserDefaults** | `SettingsStore` |
| Custom dictionary | **ไฟล์** `~/Library/Application Support/pood/dictionary.txt` | คำละบรรทัด, `#` = comment (ตามแบบ [prototype/dictionary.txt](prototype/dictionary.txt)) — แก้ได้ทั้งจาก Settings UI และแก้ไฟล์ตรง ๆ; **โหลดใหม่ทุกครั้งก่อนส่ง request** — `DictionaryStore` |
| History | **in-memory เท่านั้น** | เก็บล่าสุด 50 รายการ (FIFO), field: ข้อความ, timestamp, ความยาวเสียง, โมเดล, latency — หายเมื่อปิดแอป ไม่เขียนลง disk — `HistoryStore` |
| ไฟล์เสียง | **ไม่เก็บ** | ทิ้งทันทีหลังส่งสำเร็จหรือ fail สุดท้าย |

## 12. Bundle / Info.plist / Permission

- `scripts/bundle.sh` ตามแบบ Plae: `swift build -c release` → ประกอบ `dist/Pood.app` → **`codesign --force --sign -`** (ad-hoc — จำเป็นเพื่อให้ TCC จำสิทธิ์ได้)
- `scripts/Info.plist` ต้องมี:
  - `CFBundleIdentifier` = `com.oat.pood`, `CFBundleName`/`CFBundleExecutable` = `Pood`
  - **`LSUIElement` = true** (menu bar app ไม่มี Dock icon)
  - **`NSMicrophoneUsageDescription`** (ข้อความไทยอธิบายว่าใช้ไมค์เพื่อถอดเสียง)
  - `LSMinimumSystemVersion` = 14.0, `NSHighResolutionCapable` = true
- **Permission ที่ขอ: Microphone + Accessibility เท่านั้น** — ยืนยันบนเครื่องจริงแล้ว (macOS 26.5.1) ว่า
  `.defaultTap` + การยิง CGEvent ใช้ Accessibility อย่างเดียว ไม่ต้องมี Input Monitoring
- ใช้ส่วนตัวเครื่องเดียว — ไม่ notarize / ไม่แจกภายนอก (out of scope)

## 13. การทดสอบ — `Tests/PoodTests`

Unit test เฉพาะ logic ที่แยกจาก system API ได้:

- เกณฑ์ silent failure (ข้อ 6.3) — usage 0/0, ผลว่าง+ความยาวอัด
- การประกอบ system prompt + dictionary inject (ข้อ 5.1)
- parser ของ response (ดึง transcript / usage)
- `DictionaryStore` (อ่าน/เขียนไฟล์, ข้าม comment/บรรทัดว่าง)
- `HistoryStore` (FIFO cap 50)
- การ chunk UTF-16 ≤ 20 units ของ TextInjector fallback (รวมอักษรไทย + surrogate pairs)
- state machine ของ `DictationController` (mock ทุก dependency)

ส่วน HotkeyManager / OverlayPanel / TextInjector ตัวจริง ทดสอบ manual บนเครื่อง (มี
[prototype/eventtap_spike.swift](prototype/eventtap_spike.swift) เป็นเครื่องมืออ้างอิง)

## 14. Out of scope (v1)

- Launch at login, เสียง feedback ตอนเริ่ม/จบอัด
- Streaming real-time transcription
- โหมด rewrite/เปลี่ยนโทน (ทางการ/สรุป/แปล)
- Distribution / notarization

## อ้างอิง

- แผนที่และมติทั้งหมด: [wayfinder/MAP.md](wayfinder/MAP.md)
- งานวิจัย: [OpenRouter audio](wayfinder/assets/001-openrouter-audio-research.md) · [Text insertion](wayfinder/assets/002-macos-text-insertion-research.md) · [Hold-to-talk hotkey](wayfinder/assets/003-hold-to-talk-hotkey-research.md)
- Prototype: [README](prototype/README.md) · [ผลเทียบโมเดล](prototype/results.md) · [สรุปคำตอบ](prototype/NOTES.md)
- โปรเจกต์แม่แบบ: `/Users/oat/Projects/Plae`
