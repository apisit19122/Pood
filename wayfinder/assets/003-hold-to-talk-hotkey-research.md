# งานวิจัย: Global Hotkey แบบ Hold-to-Talk (press-and-hold) บน macOS สำหรับแอป Dictation

> วันที่ค้นคว้า: 2026-07-15 — อ้างอิงแหล่งข้อมูล primary: เอกสารทางการของ Apple (Core Graphics, AppKit, Carbon), header จริงใน macOS SDK (`HIToolbox/Events.h`, `HIToolbox/CarbonEvents.h`), คำตอบของ Apple DTS บน Apple Developer Forums และ **source code จริง**ของโปรเจกต์ open source ที่ทำงานแบบเดียวกัน (sindresorhus/KeyboardShortcuts, VoiceInk, open-wispr) รวมถึงเอกสาร help ทางการของ Wispr Flow ทุกข้อมูลมีลิงก์กำกับ สิ่งที่ตรวจสอบไม่ได้ระบุไว้ชัดเจนในหัวข้อท้ายเอกสาร

## สรุปเปรียบเทียบ 3 กลไก

| | 1. `CGEventTap` (`CGEvent.tapCreate`) | 2. `NSEvent.addGlobalMonitorForEvents` | 3. Carbon `RegisterEventHotKey` |
|---|---|---|---|
| จับ key-down + key-up | ได้ (mask `keyDown`, `keyUp`) | ได้ (mask `.keyDown`, `.keyUp`) | ได้ (`kEventHotKeyPressed` = 5, `kEventHotKeyReleased` = 6) |
| จับ modifier เดี่ยว (Fn, Right ⌥, Right ⌘) ผ่าน `flagsChanged` | **ได้** + อ่าน keyCode แยกซ้าย/ขวาได้ | **ได้** + อ่าน `event.keyCode` ได้ | **ไม่ได้** — ต้องเป็น key + (Carbon) modifiers เท่านั้น ไม่มี Fn ใน Carbon modifiers |
| Permission | `.defaultTap` (active) → **Accessibility**; `.listenOnly` → **Input Monitoring** (ดู 1.2) | **Accessibility** (documented) | **ไม่ต้องขอสิทธิ์ใด ๆ** |
| ทำงานตอนแอปอื่น focus | ได้ (session tap เห็นทุก process) | ได้ แต่**ไม่เห็น event ของแอปตัวเอง** — ต้องเสริม local monitor | ได้ (global by design) |
| Suppress ปุ่มไม่ให้ทะลุไปแอปหน้า | **ได้** (active tap คืน `nil`) | ไม่ได้ (observe อย่างเดียว — documented) | ระบบกลืน hotkey ให้เอง (พฤติกรรมภาคสนาม) |
| Sandbox / App Store | sandbox ใช้ได้เฉพาะเส้นทาง Input Monitoring (DTS ยืนยัน) | **โดน App Sandbox บล็อก** (DTS ยืนยัน) | ใช้ได้เต็มที่ ("fully sandboxed and Mac App Store compatible") |
| ความเสี่ยงเฉพาะ | ถูก disable ด้วย `kCGEventTapDisabledByTimeout` — ต้อง re-enable เอง | keyUp ระหว่างถือ ⌘ อาจไม่มาถึง (field report, ยืนยัน primary ไม่ได้) | macOS Sequoia 15.0–15.1 เคยแบน hotkey ที่มีแค่ ⌥/⇧ (คลายใน 15.2) |

**คำตอบสั้น:** ใช้ **`CGEventTap` แบบ `.defaultTap` (active) จับ `keyDown` + `keyUp` + `flagsChanged`** — เป็นกลไกเดียวที่จับปุ่ม modifier เดี่ยว (Fn/Right ⌥/Right ⌘) ได้ครบทั้งกดและปล่อย, suppress ปุ่มได้ และจากหลักฐานภาคสนาม (VoiceInk) ใช้ได้ด้วยสิทธิ์ **Accessibility ตัวเดียว ไม่ต้องขอ Input Monitoring** ซึ่งตรงเป้าของ pood (Microphone + Accessibility เท่านั้น) — เหตุผลเต็มดูหัวข้อ "คำแนะนำสำหรับ spec" ท้ายเอกสาร

---

## 1. เปรียบเทียบกลไก

### 1.1 ความสามารถจับ key-up / flagsChanged

- **`CGEvent.tapCreate`**: ระบุ `eventsOfInterest` เป็น bitmask ของ `CGEventType` ได้ตามใจ รวม `keyDown`, `keyUp`, `flagsChanged` ([CGEvent.tapCreate](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate(tap:place:options:eventsofinterest:callback:userinfo:))) — ตัวอย่างจริง: VoiceInk สร้าง mask จากทั้งสาม type นี้ตรง ๆ ([ShortcutMonitor.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/ShortcutMonitor.swift) — `eventMask` รวม `.keyDown/.keyUp/.flagsChanged`)
- **`NSEvent.addGlobalMonitorForEvents(matching:)`**: รับ mask `NSEvent.EventTypeMask` ได้เช่นกัน (รวม `.keyUp`, `.flagsChanged`) แต่มีข้อจำกัด documented 3 ข้อ: (1) "You are unable to change the event, merely observe it … you cannot modify or otherwise prevent the event from being delivered to its original target application" (2) "Key-related events may only be monitored if accessibility is enabled or if your application is trusted for accessibility access" (3) "your handler will not be called for events that are sent to your own application" ([addGlobalMonitorForEvents](https://developer.apple.com/documentation/appkit/nsevent/1535472-addglobalmonitorforevents)) — ข้อ (3) แปลว่าถ้าแอปเรากำลัง focus อยู่ hotkey จะเงียบ เว้นแต่เสริม `addLocalMonitorForEvents` อีกตัว
- **Carbon `RegisterEventHotKey`**: มี event คู่ **`kEventHotKeyPressed` (= 5) และ `kEventHotKeyReleased` (= 6)** — "A registered hot key was released" — ประกาศใน `HIToolbox/CarbonEvents.h` ของ macOS SDK ([CarbonEvents.h](https://github.com/phracker/MacOSX-SDKs/blob/master/MacOSX10.13.sdk/System/Library/Frameworks/Carbon.framework/Versions/A/Frameworks/HIToolbox.framework/Versions/A/Headers/CarbonEvents.h); ยืนยันตรงกับ header ใน Xcode SDK บนเครื่อง บรรทัด 4498–4499) ดังนั้น **hold-to-talk ด้วย hotkey แบบ "key + modifier" ทำได้ด้วย Carbon โดยไม่ขอสิทธิ์เลย** แต่: signature คือ `RegisterEventHotKey(inHotKeyCode, inHotKeyModifiers, …)` — ต้องมี virtual key code ของ "ปุ่มจริง" เสมอ และ Carbon modifiers ไม่มีแนวคิด Fn/แยกซ้ายขวา จึง**ผูก hotkey เป็นปุ่ม Fn เดี่ยว ๆ หรือ Right Option เดี่ยว ๆ ไม่ได้** (header เดียวกัน บรรทัด ~15430; ประเด็น Fn ดูข้อ 2)

### 1.2 Permission ของแต่ละกลไก

ข้อเท็จจริงจากแหล่ง primary:

- TCC มี **3 privilege แยกกัน**: `Accessibility`, `ListenEvent` (แสดงใน pane Input Monitoring), `PostEvent` (แสดงใน pane Accessibility) — Quinn (Apple DTS): "there are separate services for `Accessibility`, `ListenEvent`, and `PostEvent`" ([thread 789896](https://developer.apple.com/forums/thread/789896), [thread 727984](https://developer.apple.com/forums/thread/727984))
- API คู่ตรวจ/ขอของฝั่ง listen: [`CGPreflightListenEventAccess()`](https://developer.apple.com/documentation/coregraphics/cgpreflightlisteneventaccess()) / [`CGRequestListenEventAccess()`](https://developer.apple.com/documentation/coregraphics/cgrequestlisteneventaccess()) (มีทางเลือกระดับ IOKit: [`IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)`](https://developer.apple.com/documentation/iokit/3181573-iohidcheckaccess) / `IOHIDRequestAccess`); ฝั่ง Accessibility ใช้ [`AXIsProcessTrustedWithOptions`](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions) + `kAXTrustedCheckOptionPrompt`
- เอกสาร `CGEvent.tapCreate` (ข้อความ legacy ที่ยังอยู่ในหน้า docs): "Event taps receive key up and key down events if one of the following conditions is true: The current process is running as the root user. **Access for assistive devices is enabled**" — คือ Apple เองระบุว่าสิทธิ์ Accessibility เปิดทาง key event ให้ tap ([CGEvent.tapCreate](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate(tap:place:options:eventsofinterest:callback:userinfo:)))
- **`.listenOnly` vs `.defaultTap`**: `CGEventTapOptions` นิยาม passive listener ("receives events but cannot modify or divert them") vs active filter ("may pass an event through unmodified, modify an event, or discard an event") ([CGEventTapOptions](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions)) — ด้าน permission ไม่มีเอกสาร Apple ระบุ mapping ตรง ๆ แต่มีคำอธิบายใน Apple Developer Forums (คำตอบ community ที่ละเอียดสุดในเรื่องนี้): "Specifying `defaultTap` triggers the **Accessibility** permission request, while specifying `listenOnly` triggers the **Input Monitoring** permission request … If the app already has the Accessibility permission, the app already has permission for Input Monitoring, so the Input Monitoring request doesn't come up" ([thread 122492](https://developer.apple.com/forums/thread/122492) — ไม่ใช่คำตอบจาก Apple โดยตรง ดูหัวข้อ gaps)
- **หลักฐานภาคสนามที่หนักแน่นสุด**: VoiceInk ใช้ `CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, …)` สำหรับ hotkey ([ShortcutMonitor.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/ShortcutMonitor.swift)) และ onboarding ของมันขอสิทธิ์แค่ **Microphone + Accessibility (`AXIsProcessTrusted`) + Screen Recording** — **ไม่มี Input Monitoring** ([OnboardingPermissionController.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Views/Onboarding/OnboardingPermissionController.swift)) → ยืนยันว่า active tap + Accessibility ตัวเดียวใช้งานได้จริงใน production
- ฝั่ง DTS เมื่อถูกถามเรื่องเฝ้าคีย์บอร์ดใน **sandbox** ตอบว่าต้องไปทาง Input Monitoring: "you need to use an API that relies on … Input Monitoring rather than … Accessibility. That means `CGEventTap` rather than the `NSEvent` monitor" ([thread 789896](https://developer.apple.com/forums/thread/789896)) และ DTS (อ้างใน AeroSpace) แนะนำ CGEventTap เพราะ "clearly associated with" `CGPreflightListenEventAccess`/`CGRequestListenEventAccess` และ "compatible with App Sandbox starting macOS 10.15" ส่วน `RegisterEventHotKey` ถูกจัดเป็นตัวเลือกที่ "intimately tied to legacy Carbon toolbox" ([AeroSpace#1012](https://github.com/nikitabobko/AeroSpace/issues/1012))
- **`NSEvent.addGlobalMonitorForEvents`**: เอกสารระบุตรง ๆ ว่า key-related events ต้อง "trusted for accessibility access" ([docs](https://developer.apple.com/documentation/appkit/nsevent/1535472-addglobalmonitorforevents)) → เส้นทางนี้คือ **Accessibility ไม่ใช่ Input Monitoring**; open-wispr ใช้เส้นทางนี้และขอแค่ `AXIsProcessTrustedWithOptions` ([HotkeyManager.swift](https://github.com/human37/open-wispr/blob/main/Sources/OpenWisprLib/HotkeyManager.swift), [Permissions.swift](https://github.com/human37/open-wispr/blob/main/Sources/OpenWisprLib/Permissions.swift))
- **`RegisterEventHotKey`**: ไม่ trigger dialog ใด ๆ — KeyboardShortcuts FAQ: "Does this package cause any permission dialogs? **No.**" ([readme](https://github.com/sindresorhus/KeyboardShortcuts#faq))

### 1.3 Sandbox / Secure Input

- App Sandbox: "In general, App Sandbox blocks use of the Accessibility APIs" — sandboxed app เฝ้าคีย์บอร์ดได้เฉพาะทาง CGEventTap + Input Monitoring; `NSEvent` global monitor (เส้นทาง Accessibility) ใช้ไม่ได้ ([DTS, thread 789896](https://developer.apple.com/forums/thread/789896)) — pood ไม่ควร sandbox อยู่แล้วเพราะต้องใช้ Accessibility ในการแทรกข้อความ (ดู [002](002-macos-text-insertion-research.md)); `RegisterEventHotKey` เป็นตัวเดียวที่ "fully sandboxed and Mac App Store compatible" ([KeyboardShortcuts readme](https://github.com/sindresorhus/KeyboardShortcuts))
- Secure Input: เมื่อโปรเซสใดเปิด secure event input (เช่น password field) ระบบ "stop passing keyboard events to any intercept process" → event tap/monitor จะไม่เห็น key event ช่วงนั้น ([TN2150](https://developer.apple.com/library/archive/technotes/tn2150/_index.html)) — ผลต่อ hold-to-talk: ถ้าผู้ใช้กดปุ่มค้างแล้ว focus หลุดเข้า secure field เราอาจ**ไม่เห็น key-up** ต้องมี failsafe (ดูข้อ 5)

### 1.4 Event tap ถูก disable และการ re-enable

- เอกสาร `CGEvent.tapEnable`: "If an event tap becomes unresponsive, or if a user requests that event taps be disabled, then a … event is passed to the event tap callback function. Event taps may be re-enabled by calling this function" ([CGEvent.tapEnable](https://developer.apple.com/documentation/coregraphics/cgevent/tapenable(tap:enable:))) — event ที่ว่าคือ [`.tapDisabledByTimeout`](https://developer.apple.com/documentation/coregraphics/cgeventtype/tapdisabledbytimeout) ("the event tap is disabled because of timeout") และ `.tapDisabledByUserInput`
- Pattern จริงจาก VoiceInk: ใน callback เช็ค `type == .tapDisabledByTimeout || type == .tapDisabledByUserInput` → **reset สถานะปุ่มที่จำว่ากดค้างอยู่** (`resetPressedShortcutsAfterTapInterruption()`) แล้วเรียก `CGEvent.tapEnable(tap:, enable: true)` ทันที ([ShortcutMonitor.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/ShortcutMonitor.swift)) — จุดสำคัญคือการ reset state: ช่วงที่ tap ตาย key-up อาจหลุดหายไปแล้ว
- นัยยะกับ hold-to-talk: callback ต้องเร็ว (งานหนัก เช่น เริ่มอัดเสียง ให้ dispatch ออกไป ไม่ทำใน callback) ไม่งั้นระบบ timeout tap ระหว่างผู้ใช้กดค้าง

---

## 2. ปุ่ม Fn (Globe)

- **Virtual keycode**: `kVK_Function = 0x3F` (= 63) — ประกาศใน `HIToolbox/Events.h` ของ macOS SDK ([Events.h](https://github.com/phracker/MacOSX-SDKs/blob/master/MacOSX10.13.sdk/System/Library/Frameworks/Carbon.framework/Versions/A/Frameworks/HIToolbox.framework/Versions/A/Headers/Events.h); ยืนยันตรงกับ SDK ใน Xcode บนเครื่อง บรรทัด 280)
- **Flag**: ฝั่ง CGEvent คือ [`CGEventFlags.maskSecondaryFn`](https://developer.apple.com/documentation/coregraphics/cgeventflags/masksecondaryfn) — "Indicates that the Fn (Function) key is down for a keyboard, mouse, or flag-changed event. This key is found primarily on laptop keyboards"; ฝั่ง NSEvent คือ [`NSEvent.ModifierFlags.function`](https://developer.apple.com/documentation/appkit/nsevent/modifierflags-swift.struct/function) — ⚠️ เอกสารระบุว่า flag นี้ติดมากับ "the F keys at the top of most keyboards (F1, F2, …) and the navigation keys … (Help, Forward, Delete, Home, End, Page Up, Page Down, and the arrow keys)" ด้วย → **ดู flag `.function` อย่างเดียวไม่พอ ต้องเช็ค keyCode == 63 ประกอบเสมอ** (VoiceInk ถึงกับ normalize ตัด `.function` ทิ้งเมื่อ keyCode เป็น F-key — [Shortcut.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/Shortcut.swift))
- **วิธีจับ**: การกด/ปล่อย Fn เดี่ยว ๆ มาเป็น event ชนิด `flagsChanged` (ไม่ใช่ keyDown/keyUp) — แยก "กด" กับ "ปล่อย" โดยดูว่า flag `.maskSecondaryFn`/`.function` ปรากฏหรือหายไปใน `event.flags` ขณะที่ keyCode = 63; ตัวอย่างจริงที่ ship แล้ว: open-wispr ใช้ default hotkey เป็น Globe (`"hotkey": { "keyCode": 63 }`) แบบ hold-to-talk ผ่าน `flagsChanged` ([README](https://github.com/human37/open-wispr), [HotkeyManager.swift](https://github.com/human37/open-wispr/blob/main/Sources/OpenWisprLib/HotkeyManager.swift)); Wispr Flow ตัวจริงก็ใช้ **Fn เป็น default push-to-talk บน Mac** ("Push-to-talk: Hold key to dictate — default Mac: Fn") ([Wispr Flow help](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts))
- **ชนกับพฤติกรรมระบบ**: System Settings > Keyboard มี "Press 🌐 key to" 4 ตัวเลือก: **Change Input Source / Show Emoji & Symbols / Start Dictation (กด 2 ครั้ง) / Do Nothing** ([Apple Support — Change keyboard settings](https://support.apple.com/guide/mac-help/change-keyboard-settings-kbdm162/mac)) — ถ้าไม่ใช่ Do Nothing การแตะ Fn จะเปิด emoji picker/สลับภาษา/dictation ของระบบซ้อนกับแอปเรา → **ต้องแนะนำผู้ใช้ตั้งเป็น "Do Nothing"** เหมือน open-wispr เขียนไว้ตรง ๆ: "If the Globe key opens the emoji picker: System Settings → Keyboard → 'Press 🌐 key to' → 'Do Nothing'" ([open-wispr README](https://github.com/human37/open-wispr))
- **ข้อจำกัด hardware**: "The Apple Fn key is a hardware-level signal unique to Apple-built keyboards. Most third-party external keyboards don't expose a true Apple Fn key" — Fn hotkey จึงทำงานแค่บนคีย์บอร์ด MacBook/Magic Keyboard ต้องมีปุ่มสำรองให้ผู้ใช้คีย์บอร์ดนอก ([Wispr Flow help](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts))
- **ทำผ่านกลไกไหนได้**: CGEventTap และ NSEvent monitor เท่านั้น — Carbon ทำไม่ได้ และ KeyboardShortcuts ตัด `.function` ออกจาก shortcut โดยเจตนา (comment ใน source: "We could potentially support users specifying shortcuts with the Fn key, but I haven't found a reliable way…" — [Shortcut.swift](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Sources/KeyboardShortcuts/Shortcut.swift))

---

## 3. ปุ่ม modifier เดี่ยวอื่น (Right Option / Right Command)

- **Keycodes จาก `HIToolbox/Events.h`** (primary source; ยืนยันกับ SDK บนเครื่องแล้ว):

  | ปุ่ม | ค่า hex | ค่า decimal |
  |---|---|---|
  | `kVK_RightCommand` | 0x36 | **54** |
  | `kVK_Command` (ซ้าย) | 0x37 | 55 |
  | `kVK_Shift` (ซ้าย) | 0x38 | 56 |
  | `kVK_Option` (ซ้าย) | 0x3A | 58 |
  | `kVK_Control` (ซ้าย) | 0x3B | 59 |
  | `kVK_RightShift` | 0x3C | 60 |
  | `kVK_RightOption` | 0x3D | **61** |
  | `kVK_RightControl` | 0x3E | 62 |
  | `kVK_Function` | 0x3F | 63 |

  ([Events.h mirror](https://github.com/phracker/MacOSX-SDKs/blob/master/MacOSX10.13.sdk/System/Library/Frameworks/Carbon.framework/Versions/A/Frameworks/HIToolbox.framework/Versions/A/Headers/Events.h))
- **วิธีจับผ่าน `flagsChanged`**: event `flagsChanged` มี keyCode ของปุ่ม modifier ที่เพิ่งเปลี่ยนสถานะเสมอ (อ่านจาก `event.getIntegerValueField(.keyboardEventKeycode)` ฝั่ง CGEvent หรือ `event.keyCode` ฝั่ง NSEvent) → แยกซ้าย/ขวาด้วย keyCode ตรง ๆ ส่วน "กดหรือปล่อย" ดูจาก flag ที่สอดคล้อง (`.maskCommand`/`.maskAlternate` ฯลฯ) ว่ายังติดอยู่ไหม — pattern จริง: VoiceInk เก็บ shortcut ชนิด `.modifierOnly` พร้อม keyCode (default ตัวหนึ่งคือ `rightCommand = .modifierOnly(keyCode: kVK_RightCommand, modifierFlags: [.command])`) แล้ว match event ด้วย keyCode + normalized flags และถือว่า "ปล่อย" เมื่อ flagsChanged event มี keyCode เดิมโผล่มาอีกครั้ง/flags ไม่ครบ ([Shortcut.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/Shortcut.swift) — `matchesModifierEvent`, `shouldReleaseModifierEvent`)
- หมายเหตุ: `CGEventFlags`/`NSEvent.ModifierFlags` มาตรฐาน**ไม่แยกซ้าย/ขวา** (มี device-dependent bits ที่ไม่ documented) — การใช้ keyCode จาก flagsChanged จึงเป็นวิธีที่ portable ที่สุด (ข้อสรุปของผู้วิจัยจาก header + โค้ด VoiceInk/open-wispr ที่ล้วนใช้ keyCode)
- **ชนกับระบบ**: การกด modifier เดี่ยว ๆ ไม่พิมพ์อักขระและไม่ใช่ system shortcut โดยตัวมันเอง จึงแทบไม่ชนอะไร (ต่างจาก Fn ที่ระบบผูก action ไว้) — แต่ระวัง (1) ผู้ใช้ที่ตั้ง "Press 🌐 key to: Change Input Source" ย่อมไม่กระทบ Right ⌥/⌘ (2) การกดค้าง Right Option ระหว่างผู้ใช้จะกด Option+คีย์อื่นเพื่อพิมพ์อักขระพิเศษ — ต้องยกเลิก hold-to-talk เมื่อมี keyDown อื่นแทรกระหว่างถือ modifier (VoiceInk ทำแบบนี้: `isInterruptedByAdditionalKeyDown` คืน `true` เสมอสำหรับ `.modifierOnly` — [Shortcut.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/Shortcut.swift)) (3) Wispr Flow ไม่รองรับการผสมซ้าย+ขวาของ modifier เดียวกัน ("Left/right modifier mixing … unsupported") ([Wispr Flow help](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts))

---

## 4. ไลบรารีและแอปอ้างอิง (ตรวจ source จริง)

### 4.1 sindresorhus/KeyboardShortcuts

- **รองรับ key-up/hold**: ใช่ — มี public API `KeyboardShortcuts.onKeyDown(for:)` และ `onKeyUp(for:)` ([KeyboardShortcuts.swift](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Sources/KeyboardShortcuts/KeyboardShortcuts.swift)) ภายในลงทะเบียนด้วย Carbon `RegisterEventHotKey` + `InstallEventHandler` ดักทั้ง `kEventHotKeyPressed` และ `kEventHotKeyReleased` ([HotKey.swift](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Sources/KeyboardShortcuts/HotKey.swift)) → ทำ hold-to-talk แบบ "key + modifier" ได้ทันที ไม่มี permission dialog ([readme FAQ](https://github.com/sindresorhus/KeyboardShortcuts#faq))
- **ข้อจำกัด**: ไม่รองรับ modifier-only/Fn — FAQ ตอบเรื่อง Caps Lock ตรง ๆ ว่า "Caps Lock is a modifier key and cannot be directly listened to using this package's standard event methods. If you need to detect Caps Lock events, you'll need to use lower-level APIs like `CGEvent.tapCreate`" และ recorder ตัด `.function` ออกจาก shortcut (comment ใน [Shortcut.swift](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Sources/KeyboardShortcuts/Shortcut.swift)) → **ใช้เป็น hotkey หลักแบบ Fn-hold ไม่ได้** เหมาะเป็นเส้นทาง custom combo เสริม
- ประเด็น Sequoia: `RegisterEventHotKey` เคยปฏิเสธ hotkey ที่มีแค่ ⌥/⇧ ใน macOS 15.0–15.1 (error -9868) — Apple Frameworks Engineer: "This was an intentional change in macOS Sequoia to limit the ability of key-logging malware…" และผ่อนปรนใน 15.2 Beta 2 ให้ Option/Option-Shift ใช้ได้อีกครั้ง ([thread 763878](https://developer.apple.com/forums/thread/763878))

### 4.2 VoiceInk (open-source dictation app — "alternative to Superwhisper & Wispr Flow")

- กลไก: **CGEventTap `.defaultTap` ตัวเดียวจับทั้ง `keyDown`/`keyUp`/`flagsChanged`** ที่ `.cgSessionEventTap` + `.headInsertEventTap`, suppress event ได้ (คืน `nil`), จัดการ `.tapDisabledByTimeout/.tapDisabledByUserInput` ด้วยการ reset state + `tapEnable` ([ShortcutMonitor.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/ShortcutMonitor.swift))
- Shortcut รองรับ 2 ชนิด: `.key` (ปุ่ม+modifiers) และ `.modifierOnly` (เช่น Right Command เดี่ยว, Fn เดี่ยว — `modifierKeyCodes` ครอบคลุม kVK ทั้ง 9 ตัวข้างบน) ([Shortcut.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/Shortcut.swift))
- Permission ที่ขอ: Microphone + Accessibility + Screen Recording — **ไม่ขอ Input Monitoring** ([OnboardingPermissionController.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Views/Onboarding/OnboardingPermissionController.swift))

### 4.3 open-wispr (open-source "Hold a key, speak, release" สำหรับ macOS)

- กลไก: **`NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged])`**; ปุ่ม modifier เดี่ยวจับผ่าน `flagsChanged` + เทียบ `event.keyCode`; permission ขอแค่ `AXIsProcessTrustedWithOptions` (Accessibility) ([HotkeyManager.swift](https://github.com/human37/open-wispr/blob/main/Sources/OpenWisprLib/HotkeyManager.swift), [Permissions.swift](https://github.com/human37/open-wispr/blob/main/Sources/OpenWisprLib/Permissions.swift))
- Default = Globe/Fn (keyCode 63) hold-to-talk, ทางเลือกที่แนะนำในเอกสารคือ Right Option (61), มี `toggleMode` เป็น option ([README](https://github.com/human37/open-wispr))
- จุดอ่อนที่เห็นจาก source (บทเรียนให้ pood): มันแค่ toggle boolean ทุกครั้งที่เห็น `flagsChanged` ของ keyCode เป้าหมาย — ไม่ได้ตรวจว่า flag กำลังติดหรือดับ ถ้า event หายไปหนึ่งครั้ง (secure input/monitor หลุด) สถานะจะกลับด้าน (การวิเคราะห์ของผู้วิจัยจาก [HotkeyManager.swift](https://github.com/human37/open-wispr/blob/main/Sources/OpenWisprLib/HotkeyManager.swift))

### 4.4 Wispr Flow (closed source — อ้างได้เฉพาะเอกสาร help ทางการ)

- Push-to-talk: "Hold key to dictate" default Mac = **Fn**; Hands-free: double-tap shortcut หรือปุ่มแยก (default Mac = Fn+Space); รองรับ modifiers Ctrl/Cmd/Alt/Shift/Fn และปุ่มเมาส์ middle/4–10; จำกัดสูงสุด 3 ปุ่ม; ไม่รองรับ Caps Lock และการผสม modifier ซ้าย+ขวา ([Supported & Unsupported Keyboard Hotkey Shortcuts](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts))

---

## 5. Edge cases

1. **กดสั้นเกินไป (tap แทน hold)** — pattern ที่ดีที่สุดที่พบใน source จริงคือ **hybrid mode ของ VoiceInk**: keyDown → เริ่มอัดทันที; ตอน keyUp วัด `pressDuration` — ถ้า `>= hybridPressThreshold` (**0.5 วินาที**) ถือเป็น push-to-talk → หยุดและส่งถอดความ; ถ้าสั้นกว่า ถือเป็น toggle → อัดต่อจนกดอีกครั้ง พร้อม `shortcutPressCooldown` 0.5 วินาทีกัน double-trigger ([RecordingShortcutManager.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/RecordingShortcutManager.swift)) — วิธีนี้ทำให้ "กดสั้น" ไม่กลายเป็นการอัดเสียง 0.2 วินาทีที่ถอดความไม่ได้ และไม่ต้องมี minimum-hold ที่ทิ้งเสียงผู้ใช้; ฝั่ง Wispr Flow เอกสารยืนยันว่ามีพฤติกรรม 2 โหมด (hold = push-to-talk, double-tap = hands-free) แต่ไม่เปิดเผยตัวเลข threshold ([help](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts))
2. **Key-up หาย (display sleep / screen lock / app switch / secure input / tap timeout)** — สาเหตุ documented: secure input หยุดส่ง keyboard events ให้ intercept process ([TN2150](https://developer.apple.com/library/archive/technotes/tn2150/_index.html)) และ tap ถูก disable ด้วย timeout/user input ([CGEvent.tapEnable](https://developer.apple.com/documentation/coregraphics/cgevent/tapenable(tap:enable:))) — VoiceInk ตอบโจทย์ด้วยการ **reset สถานะ "ปุ่มกดค้าง" ทุกครั้งที่ tap ถูก interrupt** ([ShortcutMonitor.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/ShortcutMonitor.swift)); นโยบายเสริมที่ควรมี (engineering judgment): ยกเลิก/จบการอัดเมื่อ session lock/sleep และกำหนดเพดานเวลาอัดสูงสุด เผื่อ key-up ไม่มาถึงเลย
3. **กด modifier อื่นร่วม / keyDown อื่นแทรก** — สำหรับ shortcut แบบ `.modifierOnly` VoiceInk ยกเลิกการจับคู่ทันทีเมื่อมี keyDown ของปุ่มธรรมดาแทรกระหว่างถือ modifier (`isInterruptedByAdditionalKeyDown` → interrupt) เพื่อไม่ให้ Right ⌥ + V (ผู้ใช้ตั้งใจพิมพ์อักขระพิเศษ) กลายเป็นสั่งอัดเสียง ([Shortcut.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/Shortcut.swift)); และ match ด้วย normalized flags แบบ "เท่ากันเป๊ะ" ไม่ใช่ superset เพื่อกัน modifier เกิน
4. **Key repeat** — ถ้า hotkey เป็นปุ่มธรรมดา (ไม่ใช่ modifier) การกดค้างจะยิง keyDown ซ้ำรัว ๆ: ฝั่ง NSEvent เช็ค [`isARepeat`](https://developer.apple.com/documentation/appkit/nsevent/isarepeat) ("Contains true if the key event is a repeat caused by the user holding the key down"), ฝั่ง CGEvent อ่าน field [`keyboardEventAutorepeat`](https://developer.apple.com/documentation/coregraphics/cgeventfield/keyboardeventautorepeat) ("non-zero when this is an autorepeat of a key-down") แล้ว ignore; ปุ่ม modifier/`flagsChanged` ไม่มี autorepeat จึงไม่เจอปัญหานี้ (ธรรมชาติของ event ชนิดนี้ — ไม่มีเอกสารระบุตรง ๆ)
5. **Fn ถูกระบบผูก action** — ถ้าผู้ใช้ไม่ตั้ง "Do Nothing" การปล่อยปุ่ม Fn จะเปิด emoji picker/dictation ของ macOS ซ้อน ([Apple Support kbdm162](https://support.apple.com/guide/mac-help/change-keyboard-settings-kbdm162/mac)); แอปควรตรวจจับกรณีนี้ตอน onboarding แล้วพาผู้ใช้ไปตั้งค่า (open-wispr ใส่คำแนะนำนี้ใน README ตรง ๆ — [link](https://github.com/human37/open-wispr)); หมายเหตุ: active tap ที่ suppress event ของ Fn ไม่ได้ช่วย เพราะ `flagsChanged` ของ Fn ที่ถูกกลืนยังคงกระทบ state ระบบไม่เหมือน keyDown ปกติ (ไม่มีเอกสารยืนยันว่า suppress Fn ผ่าน tap จะกันระบบเปิด emoji picker ได้ — ดู gaps)

---

## สิ่งที่ตรวจสอบ/ยืนยันไม่ได้ (Explicit gaps)

1. **Mapping "`.defaultTap` → Accessibility prompt / `.listenOnly` → Input Monitoring prompt"** — ไม่มีเอกสาร Apple ระบุ; แหล่งที่ชัดสุดคือคำตอบ community ใน [thread 122492](https://developer.apple.com/forums/thread/122492) + พฤติกรรมจริงของ VoiceInk — **ต้องเขียน spike ทดสอบบนเครื่องจริง (macOS ปัจจุบัน) ก่อน fix สถาปัตยกรรม permission** เพราะ TCC เปลี่ยนพฤติกรรมได้ทุก major release (เช่นกรณี Sequoia กับ RegisterEventHotKey)
2. **"Accessibility implies Input Monitoring"** — ยืนยันจากคำตอบ community thread เดียวกัน + ภาคสนาม (VoiceInk/espanso/Hammerspoon ขอ Accessibility ตัวเดียวแล้ว tap คีย์บอร์ดทำงาน) — Apple ไม่เคย document
3. **NSEvent global monitor กับ keyUp บางกรณี** (เช่น keyUp ขณะถือ ⌘ ไม่ถูกส่งให้ global monitor) — เป็น field report ที่กระจัดกระจาย ไม่พบ primary source; ถ้าเลือกเส้นทาง NSEvent ต้องทดสอบเอง
4. **พฤติกรรม flagsChanged ระหว่าง Secure Input** — TN2150 พูดถึง "keyboard events" รวม ๆ ไม่แยกชนิด; ไม่ทราบว่า flagsChanged ของ modifier โดนบล็อกด้วยหรือไม่ — ต้องทดสอบ (เปิด Terminal > Secure Keyboard Entry แล้วลอง)
5. **การ suppress Fn ผ่าน active tap กันระบบเปิด emoji picker ได้หรือไม่** — ไม่มีเอกสาร/โค้ดอ้างอิงที่ยืนยัน; ทางที่ปลอดภัยคือแนะนำผู้ใช้ตั้ง "Do Nothing"
6. **ตัวเลข minimum-hold / threshold ของ Wispr Flow** — closed source; ตัวเลขจริงที่อ้างได้คือของ VoiceInk (0.5 s hybrid threshold + 0.5 s cooldown)
7. **`RegisterEventHotKey` กลืน keystroke ไม่ให้ถึงแอปหน้า** — เป็นพฤติกรรมที่รู้กันทั่วไปแต่ header/เอกสารไม่เขียนตรง ๆ

---

## คำแนะนำสำหรับ spec

### กลไก

| ลำดับ | กลไก | เหตุผล |
|---|---|---|
| **Primary** | **`CGEventTap`**: `CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: keyDown\|keyUp\|flagsChanged)` | กลไกเดียวที่ (1) จับ modifier-only key ทั้งกด/ปล่อยได้ (2) เห็น event แม้แอปเรา focus เอง (3) suppress hotkey ที่เป็นปุ่มธรรมดาได้ (4) ใช้ `.defaultTap` แล้วอยู่บนสิทธิ์ Accessibility — ตรง pattern VoiceInk ([ShortcutMonitor.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/ShortcutMonitor.swift)) |
| ในตัว callback | เช็ค `.tapDisabledByTimeout`/`.tapDisabledByUserInput` → reset สถานะปุ่มค้าง + `CGEvent.tapEnable(tap:, enable: true)`; งานหนักห้ามทำใน callback | [CGEvent.tapEnable](https://developer.apple.com/documentation/coregraphics/cgevent/tapenable(tap:enable:)) |
| ไม่ใช้ | `NSEvent.addGlobalMonitorForEvents` เป็น primary (ไม่เห็น event ของแอปตัวเอง, suppress ไม่ได้, keyUp มีข้อครหา) และ `RegisterEventHotKey` เป็น primary (ทำ Fn/modifier-only ไม่ได้) | [docs](https://developer.apple.com/documentation/appkit/nsevent/1535472-addglobalmonitorforevents), [CarbonEvents.h](https://github.com/phracker/MacOSX-SDKs/blob/master/MacOSX10.13.sdk/System/Library/Frameworks/Carbon.framework/Versions/A/Frameworks/HIToolbox.framework/Versions/A/Headers/CarbonEvents.h) |
| Optional เสริม | ถ้าจะให้ผู้ใช้ตั้ง combo ปกติ (เช่น ⌥⌘D) จะใช้ [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) (`onKeyDown`/`onKeyUp`) ก็ได้ — แต่เมื่อมี tap อยู่แล้ว รองรับ `.key` kind ใน tap เดียวกันแบบ VoiceInk จะลดชิ้นส่วนกว่า | [HotKey.swift](https://github.com/sindresorhus/KeyboardShortcuts/blob/main/Sources/KeyboardShortcuts/HotKey.swift) |

### ปุ่ม default

- **Default: Fn/Globe (keyCode 63)** — ตรงกับ Wispr Flow (default Mac PTT = Fn) และ open-wispr; จับผ่าน `flagsChanged` + keyCode 63 + flag `.maskSecondaryFn`
- **ทางเลือกใน settings: Right Command (54) และ Right Option (61)** — สำหรับคีย์บอร์ดนอกที่ไม่มี Apple Fn ([Wispr Flow help](https://docs.wisprflow.ai/articles/2612050838-supported-unsupported-keyboard-hotkey-shortcuts)); VoiceInk เองก็มี preset `rightCommand`
- **Onboarding ต้องมี step**: ถ้าผู้ใช้เลือก Fn ให้แนะนำตั้ง System Settings > Keyboard > "Press 🌐 key to" = **Do Nothing** (ลิงก์เปิด pane ให้เลย) ([Apple Support](https://support.apple.com/guide/mac-help/change-keyboard-settings-kbdm162/mac), [open-wispr README](https://github.com/human37/open-wispr))

### Permission (ตอบเป้า "Microphone + Accessibility เท่านั้น")

- **เป้านี้เป็นจริงได้** ด้วย `CGEventTap` แบบ `.defaultTap`: ภาคสนามยืนยัน (VoiceInk ship จริงด้วย Mic + Accessibility ไม่มี Input Monitoring — [OnboardingPermissionController.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Views/Onboarding/OnboardingPermissionController.swift)) และสอดคล้องเอกสาร tapCreate ("Access for assistive devices is enabled" → tap ได้ key events)
- ห้ามใช้ `.listenOnly` และห้ามเรียก `CGRequestListenEventAccess()` — สองอย่างนี้คือสิ่งที่ดึงแอปเข้า pane Input Monitoring ([thread 122492](https://developer.apple.com/forums/thread/122492), [CGRequestListenEventAccess](https://developer.apple.com/documentation/coregraphics/cgrequestlisteneventaccess()))
- ขอ Accessibility ตอน onboarding ด้วย `AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt: true])` (สิทธิ์เดียวกับที่ 002 ต้องใช้แทรกข้อความอยู่แล้ว — ไม่มี prompt เพิ่ม), Microphone ตอนอัดครั้งแรก
- **Blocking task ก่อนเขียน spec ตายตัว**: spike 1 วัน ทดสอบบน macOS เวอร์ชันเป้าหมายว่า `.defaultTap` + Accessibility อย่างเดียวรับ `flagsChanged`/`keyDown`/`keyUp` ได้จริง (mapping นี้ Apple ไม่ document — gap ข้อ 1)

### นโยบาย edge cases

1. **Hybrid press**: keyDown → เริ่มอัดทันที; keyUp ภายใน < 0.5 s → สลับเป็นโหมด toggle (อัดต่อ กดซ้ำเพื่อหยุด); keyUp ≥ 0.5 s → หยุด+ส่งถอดความ; cooldown 0.5 s กัน double-trigger (ตัวเลขจาก [VoiceInk RecordingShortcutManager.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/RecordingShortcutManager.swift))
2. **Ignore key repeat**: ทิ้ง keyDown ที่ `keyboardEventAutorepeat != 0` ([docs](https://developer.apple.com/documentation/coregraphics/cgeventfield/keyboardeventautorepeat))
3. **Interrupt rule**: ระหว่างถือ modifier-only hotkey ถ้ามี keyDown ปุ่มอื่นแทรก → ยกเลิกการนับ hold นั้น (กันชนกับการพิมพ์ Option+key) — pattern จาก [VoiceInk Shortcut.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Shortcuts/Shortcut.swift)
4. **Failsafe key-up หาย**: reset สถานะ hold เมื่อ tap ถูก disable/re-enable; ยกเลิกหรือ finalize การอัดเมื่อ screen lock/sleep; ตั้งเพดานความยาวอัดสูงสุด (config ได้) เผื่อไม่เห็น key-up เลย ([TN2150](https://developer.apple.com/library/archive/technotes/tn2150/_index.html), [CGEvent.tapEnable](https://developer.apple.com/documentation/coregraphics/cgevent/tapenable(tap:enable:)))
5. **สถานะกด/ปล่อยต้องอิง flag จริง ไม่ใช่ toggle boolean**: ตัดสิน "กด" เมื่อ flag ของ modifier ปรากฏ และ "ปล่อย" เมื่อ flag หาย — กัน state กลับด้านแบบจุดอ่อนของ open-wispr (ดู 4.3)
