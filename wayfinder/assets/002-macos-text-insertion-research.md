# งานวิจัย: กลไกแทรกข้อความ (Text Insertion) บน macOS สำหรับแอป Dictation ไทย+อังกฤษ

> วันที่ค้นคว้า: 2026-07-15 — อ้างอิงแหล่งข้อมูล primary: เอกสารทางการของ Apple (Core Graphics, ApplicationServices/AX, AVFoundation, TN2150), คำตอบของ Quinn "The Eskimo!" (Apple DTS) บน Apple Developer Forums, ข้อตกลง nspasteboard.org และ **source code จริง**ของโปรเจกต์ open source ที่ทำงานแบบเดียวกัน (espanso, Hammerspoon, VoiceInk, Electron) ทุกข้อมูลมีลิงก์กำกับ สิ่งที่ตรวจสอบไม่ได้ระบุไว้ชัดเจนในหัวข้อท้ายเอกสาร

## สรุปเปรียบเทียบ 3 แนวทาง

| | 1. CGEvent (`CGEventKeyboardSetUnicodeString`) | 2. Clipboard + จำลอง Cmd+V | 3. Accessibility API (`AXUIElement`) |
|---|---|---|---|
| หลักการ | สร้าง keyboard event สังเคราะห์แล้วยัด Unicode string ทับ | เขียนข้อความลง `NSPasteboard` แล้วยิง Cmd+V สังเคราะห์ | เขียนค่าเข้า attribute ของ focused element โดยตรง |
| ความเข้ากันได้กับแอปปลายทาง | สูง (แอปที่รับ key event ได้ก็มักรับได้) แต่ Apple เตือนว่า framework อาจ ignore string ที่ยัดมา | สูงสุด — ทุกแอปที่รองรับ Paste | ต่ำสุด — Electron/web content เสียบ่อย |
| ข้อความยาว + ไทยปนอังกฤษ | ต้อง chunk (limit จริง ~20 UTF-16 units/event) ช้าเมื่อยาว | ดีที่สุด ส่งทั้งก้อนอะตอมมิก ไม่ผ่านชั้นแปลง keyboard | ดีถ้าแอปรองรับ แต่รองรับไม่ทั่วถึง |
| ผลข้างเคียง | รบกวน modifier state ของผู้ใช้ได้ | แตะ clipboard ของผู้ใช้ (ต้อง save/restore + mark transient) | ไม่แตะ clipboard/keyboard เลย |
| Permission | Accessibility (TCC `PostEvent` — โผล่ใน pane Accessibility) | Accessibility (เพราะยิง CGEvent Cmd+V) — ตัว NSPasteboard เองไม่ต้องขอ | Accessibility (`AXIsProcessTrusted`) |

**คำตอบสั้น:** ใช้ **Clipboard + Cmd+V เป็น primary** และ **CGEventKeyboardSetUnicodeString (chunked) เป็น fallback** — ตรงกับที่แอป dictation/text-expander จริงในตลาดทำ (VoiceInk ใช้ clipboard+Cmd+V เป็นทางหลัก, espanso สลับไป clipboard backend อัตโนมัติเมื่อข้อความยาวเกิน 100 ตัวอักษร) — เหตุผลเต็มดูหัวข้อ "คำแนะนำสำหรับ spec" ท้ายเอกสาร

---

## 1. CGEvent — `CGEventKeyboardSetUnicodeString`

### 1.1 พฤติกรรมตามเอกสาร Apple

เอกสาร [CGEventKeyboardSetUnicodeString](https://developer.apple.com/documentation/coregraphics/1456028-cgeventkeyboardsetunicodestring) ระบุ:

> "By default, the system translates the virtual key code in a keyboard event into a Unicode string based on the keyboard ID in the event source. This function allows you to manually override this string. **Note that application frameworks may ignore the Unicode string in a keyboard event and do their own translation based on the virtual keycode and perceived event state.**"

ประเด็นสำคัญ 2 ข้อจาก discussion นี้:
- string ที่ยัดเข้าไปจะ "override" การแปลง virtual keycode → text ของระบบ (จึงพิมพ์อักขระใดก็ได้รวมถึงไทย โดยไม่ขึ้นกับ keyboard layout ปัจจุบัน)
- **คำเตือนอย่างเป็นทางการ**: บางแอป/framework อาจทิ้ง Unicode string แล้วแปลเองจาก virtual keycode → ผลคือได้อักขระผิด (เช่นได้ตัวอักษรตาม layout แทนข้อความจริง) — นี่คือความเสี่ยงหลักของวิธีนี้กับข้อความไทย

พารามิเตอร์เป็น `UniCharCount stringLength, const UniChar *unicodeString` — `UniChar` คือ UTF-16 code unit ดังนั้นความยาวนับเป็นหน่วย UTF-16 ไม่ใช่ grapheme ([เอกสารเดียวกัน](https://developer.apple.com/documentation/coregraphics/1456028-cgeventkeyboardsetunicodestring))

### 1.2 Limit ความยาวต่อ event: เอกสารไม่ระบุ — ของจริงคือ ~20 UTF-16 units

- เอกสาร Apple **ไม่ระบุ limit ใด ๆ** ของ `stringLength`
- หลักฐานเชิงประจักษ์จาก source ของ espanso ([espanso-inject/src/mac/native.mm](https://github.com/espanso/espanso/blob/master/espanso-inject/src/mac/native.mm)) มี comment ในโค้ดว่า:

  > "Because of a bug ( or undocumented limit ) of the CGEventKeyboardSetUnicodeString method the string gets truncated after 20 characters, so we need to send multiple events."

  และโค้ดใช้ `int chunk_size = 20;` ส่งทีละ 20 UniChar พร้อม `usleep()` คั่นระหว่าง event
- Hammerspoon (`hs.eventtap.keyStrokes`) เลือกทางอนุรักษ์นิยมกว่า: ส่ง**ทีละ 1 อักขระ** (`CGEventKeyboardSetUnicodeString(keyDownEvent, 1, &buffer)` ใน loop) พร้อมเคลียร์ flags ทุก event ([extensions/eventtap/libeventtap.m](https://github.com/Hammerspoon/hammerspoon/blob/master/extensions/eventtap/libeventtap.m))

**วิธี chunk ที่ถูกต้อง** (ข้อสรุปของผู้วิจัยจากข้อมูลข้างบน): แบ่งไม่เกิน 20 UTF-16 units ต่อ event และ**ห้ามตัดกลาง surrogate pair หรือกลาง combining sequence** — ใน Swift ควรแบ่งตามขอบเขต `Character` (extended grapheme cluster) แล้วค่อยแปลงเป็น `[UInt16]` เพื่อไม่ให้สระ/วรรณยุกต์ไทยหลุดจากพยัญชนะต้นไปอยู่คนละ event (จุดนี้เป็น engineering judgment — ไม่มีเอกสาร primary ระบุพฤติกรรมเมื่อตัดกลาง sequence ดูหัวข้อ "สิ่งที่ยืนยันไม่ได้")

### 1.3 ภาษาไทย: สระลอย / วรรณยุกต์ / combining marks

- ข้อความไทยเก็บเป็น Unicode ตามลำดับ logical (พยัญชนะ → สระ/วรรณยุกต์เป็น code point แยก ช่วง U+0E30–U+0E4F เป็น combining/mark) การยัด string ผ่าน `CGEventKeyboardSetUnicodeString` เป็นการส่ง code point ตรง ๆ **ไม่ผ่าน input method** จึงไม่มีขั้นตอน compose แบบ IME — ตราบใดที่แอปปลายทางเคารพ Unicode string ใน event ข้อความจะคงลำดับเดิม
- **ไม่พบแหล่ง primary ที่ทดสอบ Thai + synthetic unicode injection โดยตรง** (ดูหัวข้อสิ่งที่ยืนยันไม่ได้) ความเสี่ยงที่ยืนยันได้จากเอกสารมี 2 ทาง:
  1. คำเตือนของ Apple ว่า framework ปลายทาง "may ignore the Unicode string ... and do their own translation" ([CGEventKeyboardSetUnicodeString](https://developer.apple.com/documentation/coregraphics/1456028-cgeventkeyboardsetunicodestring)) — ถ้าเกิดขึ้น ข้อความไทยจะเพี้ยนทั้งก้อน
  2. การ chunk ที่ตัดกลาง combining sequence อาจทำให้แอปที่ normalize/process ทีละ event แสดงสระลอยผิดตำแหน่ง (เหตุผลเชิงตรรกะ ไม่มีเอกสารยืนยัน)
- ฝั่ง **terminal** มีหลักฐานชัดว่าปัญหาไทยมักเป็นปัญหา *rendering/width ของ combining marks ที่ตัว terminal เอง* ไม่ใช่ที่กลไก injection — เช่น bug ของ Claude Code CLI เรื่อง "Thai text with combining characters (vowels/tone marks) renders incorrectly" ([anthropics/claude-code#19365](https://github.com/anthropics/claude-code/issues/19365), [#51444](https://github.com/anthropics/claude-code/issues/51444)) — แปลว่าต่อให้แทรกถูกวิธี ผลที่ตาเห็นใน terminal บางตัวก็ยังเพี้ยนได้

### 1.4 ความเข้ากันได้กับแอปปลายทาง

- แอป AppKit native: รับ key event สังเคราะห์ได้ตามปกติ (เส้นทาง event ปกติของระบบ — [CGEvent.post(tap:)](https://developer.apple.com/documentation/coregraphics/cgevent/post(tap:)): "This function posts the specified event immediately before any event taps instantiated for that location")
- ข้อควรระวังที่เจอจริงใน field: espanso ต้องใส่ workaround หลายอย่าง (ปล่อย shift ก่อน inject, ปล่อยปุ่ม space หลังแต่ละ chunk, ใส่ delay ระหว่าง event) เพื่อแก้ compatibility กับบางแอป ([native.mm](https://github.com/espanso/espanso/blob/master/espanso-inject/src/mac/native.mm)) และ default `inject_delay`/`key_delay` ของ espanso คือ 0–1 ms ต่อ event ([espanso options](https://espanso.org/docs/configuration/options/)) — ข้อความยาว (dictation ทั้งย่อหน้า) จะพิมพ์ช้าเห็นได้ชัด
- แอปที่ทำ translation เอง (ตามคำเตือนของ Apple ข้างบน) เช่นเกม, remote desktop, Java/VM บางตัว — มีความเสี่ยงข้อความเพี้ยน (Apple ระบุว่าเกิดได้ แต่ไม่มีรายชื่อแอปอย่างเป็นทางการ)

### 1.5 Permission ที่ต้องใช้

- **การ "post" synthetic event** (ทั้ง unicode-typing และ Cmd+V สังเคราะห์) ใช้ TCC privilege ชื่อ `PostEvent` ซึ่ง**แสดงใน System Settings > Privacy & Security > Accessibility** — Quinn (Apple DTS) ยืนยันตรง ๆ:

  > "There are two separate TCC privileges here: Accessibility [and] PostEvent. In System Settings these both appear under Privacy & Security > Accessibility but they *are* different privileges." ([Apple Developer Forums thread 727984](https://developer.apple.com/forums/thread/727984))

  API สำหรับ preflight/ขอสิทธิ์: [`CGPreflightPostEventAccess()` / `CGRequestPostEventAccess()`](https://developer.apple.com/documentation/coregraphics/cgrequestposteventaccess()) (macOS 10.15+)
- **การ "ดักฟัง" event (event tap แบบ active)** เป็นคนละสิทธิ์ — Input Monitoring: "There's a separate Input Monitoring privilege and that has its own mechanism to check for and request access (`CGPreflightListenEventAccess` and `CGRequestListenEventAccess`)" ([Quinn, thread เดียวกัน](https://developer.apple.com/forums/thread/727984); เอกสาร [CGRequestListenEventAccess](https://developer.apple.com/documentation/coregraphics/cgrequestlisteneventaccess()), [CGPreflightListenEventAccess](https://developer.apple.com/documentation/coregraphics/cgpreflightlisteneventaccess()); เงื่อนไขการรับ key event ของ tap ดู [CGEventTapCreate](https://developer.apple.com/documentation/coregraphics/1454426-cgeventtapcreate))
- **สรุปสำหรับแอปเรา: แค่ "แทรกข้อความ" ไม่ต้องขอ Input Monitoring** — Input Monitoring จำเป็นเฉพาะถ้าจะทำ global hotkey ด้วย `CGEventTap` (ถ้าใช้ `NSEvent.addGlobalMonitorForEvents` จะไปทาง Accessibility แทน — สรุปจากการอภิปรายใน [AeroSpace#1012](https://github.com/nikitabobko/AeroSpace/issues/1012) ที่อ้างคำตอบ Quinn)

---

## 2. Clipboard + จำลอง Cmd+V

### 2.1 Save/Restore clipboard เดิม

- ใช้ `NSPasteboard.general.changeCount` ตรวจว่ามีใครแตะ pasteboard ระหว่างรอ restore หรือไม่ — เอกสาร Apple: "The change count subsequently increments each time the pasteboard ownership changes. ... You can therefore record the value of changeCount at the time that you take ownership of the pasteboard and compare it with a later value" ([NSPasteboard.changeCount](https://developer.apple.com/documentation/appkit/nspasteboard/1533544-changecount)) → ถ้า `changeCount` เปลี่ยนไปจากค่าตอนเราวางข้อความ = ผู้ใช้/แอปอื่น copy อะไรใหม่แล้ว **ห้าม restore ทับ**
- ตอนวางข้อความชั่วคราว ให้ประกาศ type ตามข้อตกลง [nspasteboard.org](http://nspasteboard.org/):
  - `org.nspasteboard.TransientType` — "content will be on the pasteboard only momentarily. The pasteboard will either be restored to previous content, or the current content will be replaced within seconds." → clipboard manager ที่ทำตามข้อตกลงจะไม่เก็บลง history
  - `org.nspasteboard.AutoGeneratedType` — "content was generated by an application; the user had no intention to Copy this content"
  - ตัวอย่างจริง: VoiceInk set ทั้งสอง type เป็น empty `Data` ตอนวางข้อความ transcription ([VoiceInk ClipboardManager.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Paste/ClipboardManager.swift))
- ข้อจำกัดของการ restore ที่เจอจริง: ถ้า backup เฉพาะ string จะทำ**เนื้อหา clipboard ที่ไม่ใช่ข้อความหาย** เช่น screenshot/รูป — เป็น bug ที่ถูก report กับ espanso ตรง ๆ ([espanso#2059 "Espanso overwrites system clipboard contents when it contained a screenshot"](https://github.com/espanso/espanso/issues/2059)) → ควร snapshot ทุก `NSPasteboardItem` + ทุก type ไม่ใช่แค่ `.string`

### 2.2 แอป/สถานการณ์ที่มีปัญหา

- **Clipboard managers**: ตัวที่ไม่รองรับข้อตกลง nspasteboard จะเก็บข้อความ transcription เข้า history เสมอ (นี่คือเหตุผลที่ข้อตกลงนี้ถูกสร้าง — [nspasteboard.org](http://nspasteboard.org/) ระบุให้ "clipboard historians should exclude transient data") — ป้องกัน 100% ไม่ได้ ทำได้แค่ประกาศ type ให้ครบ
- **แอปที่อ่าน clipboard แบบ async / ช้า**: ถ้า restore เร็วเกิน แอปปลายทางอาจ paste ได้เนื้อหา *เก่า* ที่เพิ่ง restore — เป็นเหตุผลที่ทุก implementation จริงต้องมี delay (ดู 2.4); ไม่มีรายชื่อแอปปัญหาอย่างเป็นทางการจากแหล่ง primary
- Secure Input ทำให้การยิง Cmd+V สังเคราะห์ใช้ไม่ได้เช่นกัน (ดูหัวข้อ 5)

### 2.3 ความน่าเชื่อถือกับข้อความยาวไทย+อังกฤษ และแอป dictation จริงทำอะไร

- Paste ส่งข้อความ**ทั้งก้อนในครั้งเดียว** ไม่ผ่านชั้นแปลง keyboard event → ไม่มีปัญหา chunk, ไม่มีปัญหา framework แปล keycode เอง, combining marks ไปถึงแอปครบตามลำดับ (คุณสมบัติโดยธรรมชาติของ pasteboard; ความเพี้ยนที่เหลือเป็นเรื่อง rendering ของแอปปลายทาง เช่น terminal ตามข้อ 1.3)
- **VoiceInk** (แอป dictation open source บน macOS ที่วางตัวเป็น "open-source alternative to Superwhisper & Wispr Flow" — [repo](https://github.com/beingpax/VoiceInk)) ใช้ clipboard + Cmd+V เป็นกลไกหลัก: set clipboard (mark transient) → รอ `prePasteDelay` 0.10 วินาที → post Cmd+V ผ่าน `cghidEventTap` โดย guard ด้วย `AXIsProcessTrusted()` → restore clipboard หลัง ~0.25 วินาที; มี fallback เป็น AppleScript `System Events keystroke "v" using command down` สำหรับ layout ที่ remap ปุ่ม V ([CursorPaster.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Paste/CursorPaster.swift), [PasteMethod.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Paste/PasteMethod.swift)) — **ไม่ใช้ AXUIElement ในการแทรกข้อความ**
- **espanso** (text expander ที่เจอปัญหา injection ทุกแบบมาแล้ว): default `backend: auto` และสลับจาก key-injection ไปใช้ **clipboard backend อัตโนมัติเมื่อข้อความยาวเกิน `clipboard_threshold` = 100 ตัวอักษร** ([espanso options](https://espanso.org/docs/configuration/options/)) — สอดคล้องกับข้อสรุปว่า clipboard เชื่อถือได้กว่าสำหรับข้อความยาว
- Wisprflow / MacWhisper เป็น closed source — ยืนยันกลไกภายในจากแหล่ง primary ไม่ได้ (ดูหัวข้อสิ่งที่ยืนยันไม่ได้)

### 2.4 Timing

ไม่มีตัวเลขจากเอกสาร Apple — ตัวเลขที่ implementation จริงใช้:

| ขั้นตอน | espanso (default) | VoiceInk |
|---|---|---|
| หลัง set clipboard → ก่อนยิง Cmd+V | `pre_paste_delay` = **300 ms** ([docs](https://espanso.org/docs/configuration/options/)) | **100 ms** ([CursorPaster.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Paste/CursorPaster.swift)) |
| หลังยิง Cmd+V → restore clipboard | `restore_clipboard_delay` = **300 ms** ([docs](https://espanso.org/docs/configuration/options/)) | **~250 ms** ([CursorPaster.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Paste/CursorPaster.swift)) |

ข้อสังเกตของผู้วิจัย: ค่า 300/300 ms ของ espanso เป็นค่าที่ผ่านการใช้งานหลากหลายแอปมากกว่า — เริ่มที่ 300 ms แล้วให้ config ได้ปลอดภัยสุด และก่อน restore ต้องเช็ค `changeCount` ก่อนเสมอ (ข้อ 2.1)

---

## 3. Accessibility API (`AXUIElement`)

### 3.1 การเขียนค่าเข้า focused element

- API หลัก: [`AXUIElementSetAttributeValue(element, attribute, value)`](https://developer.apple.com/documentation/applicationservices/1460434-axuielementsetattributevalue) — คืน `AXError` เช่น [`kAXErrorAttributeUnsupported`](https://developer.apple.com/documentation/applicationservices/axerror/kaxerrorattributeunsupported) ("The specified AXUIElementRef does not support the specified attribute") และควรเช็คก่อนด้วย `AXUIElementIsAttributeSettable` (พาดพิงใน header [AXUIElement.h](https://github.com/cdelouya/champ/blob/master/sdk/MacOSX10.9.sdk/System/Library/Frameworks/ApplicationServices.framework/Versions/A/Frameworks/HIServices.framework/Versions/A/Headers/AXUIElement.h))
- **`kAXValueAttribute`**: การ set = **แทนที่เนื้อหาทั้ง field** → ไม่เหมาะกับการ "แทรกที่ cursor" (ต้องอ่านค่าเดิม + คำนวณตำแหน่ง + เขียนกลับทั้งก้อน — เสี่ยงชน undo history/แอปที่ sync ค่าเอง)
- **`kAXSelectedTextAttribute`**: เอกสาร Apple นิยามว่า "The currently selected text within this accessibility object. This attribute is required for all accessibility objects that represent editable text elements." ([kAXSelectedTextAttribute](https://developer.apple.com/documentation/applicationservices/kaxselectedtextattribute)) — เทคนิคที่ใช้กันจริงคือ set attribute นี้: ถ้า selection ว่าง (caret เฉย ๆ) ข้อความจะถูก**แทรกที่ตำแหน่ง cursor**; ถ้ามี selection จะแทนที่ selection → นี่คือ attribute เดียวที่ viable สำหรับ "แทรกที่ cursor" ⚠️ แต่ Swift binding ของ symbol แสดงเป็น `{ get }` และ Apple ไม่มีเอกสารยืนยันความ settable เป็นการทั่วไป — settability เป็นเรื่อง per-element ต้องตรวจ runtime ด้วย `AXUIElementIsAttributeSettable` (ดูหัวข้อสิ่งที่ยืนยันไม่ได้)

### 3.2 สภาพความรองรับจริงของแอปปลายทาง

- **Electron/Chromium ปิด accessibility tree โดย default** — ต้องมี assistive technology ไป set attribute `AXManualAccessibility` ก่อน tree จึงจะโผล่: "third-party assistive technology can toggle accessibility features by setting the `AXManualAccessibility` attribute" ([Electron docs — Accessibility](https://github.com/electron/electron/blob/main/docs/tutorial/accessibility.md)) และแม้แต่การ set attribute นี้เองก็เคยพังเป็น `kAXErrorAttributeUnsupported` ([electron#37465](https://github.com/electron/electron/issues/37465))
- Electron มี bug เรื่อง text selection ผ่าน AX ที่คลาดเคลื่อนเป็น off-by-one เมื่อบรรทัดขึ้นต้นด้วยช่องว่าง ฯลฯ ([electron#36337](https://github.com/electron/electron/issues/36337)) — สะท้อนว่า AX write/selection บน Electron เชื่อถือไม่ได้
- แอป web-content editor ใหญ่ ๆ (Google Docs, VSCode ฯลฯ) มีรายงานว่า `AXUIElementSetAttributeValue` **คืนค่า success แต่ค่าไม่เปลี่ยนจริง** (รายงานภาคสนาม — ไม่ใช่เอกสาร primary; สอดคล้องกับพฤติกรรม Chromium ข้างบน)
- ข้อดีที่ยังใช้ได้เสมอ: ใช้ AX แบบ **read-only** เพื่อหา focused element (`kAXFocusedUIElementAttribute`) และเช็ค role/subrole ว่าเป็น password field ก่อนแทรก — งานอ่านแบบนี้เสถียรกว่างานเขียนมาก (ข้อสังเกตของผู้วิจัยจากหลักฐานข้างบน)

### 3.3 Permission

- ต้องเป็น trusted accessibility client — ตรวจ/ขอด้วย [`AXIsProcessTrustedWithOptions`](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions): "Returns whether the current process is a trusted accessibility client" โดยส่ง option `kAXTrustedCheckOptionPrompt` = true เพื่อให้ระบบโชว์ dialog พาผู้ใช้ไปเปิดสิทธิ์ ("A CFBooleanRef indicating whether the user will be informed if the current process is untrusted. ... Prompting occurs asynchronously and does not affect the return value")
- สิทธิ์นี้คือ TCC `Accessibility` (pane เดียวกับ `PostEvent` แต่คนละ privilege — [Quinn, thread 727984](https://developer.apple.com/forums/thread/727984))

---

## 4. Permissions Matrix ของทั้งแอป

| ความสามารถ | TCC service | System Settings pane | API ตรวจ (preflight) | API ขอสิทธิ์ (prompt) |
|---|---|---|---|---|
| อัดเสียงไมค์ | Microphone | Privacy & Security > Microphone | `AVCaptureDevice.authorizationStatus(for: .audio)` | [`AVCaptureDevice.requestAccess(for: .audio)`](https://developer.apple.com/documentation/avfoundation/avcapturedevice/1624584-requestaccess) — **ต้องมี `NSMicrophoneUsageDescription` ใน Info.plist ไม่งั้น "raises an exception"** |
| Post synthetic events (Cmd+V, unicode typing) | `PostEvent` | Accessibility | [`CGPreflightPostEventAccess()`](https://developer.apple.com/documentation/coregraphics/cgrequestposteventaccess()) | `CGRequestPostEventAccess()` (macOS 10.15+) |
| AX read/write (focused element, secure-field detection) | `Accessibility` | Accessibility | `AXIsProcessTrusted()` | [`AXIsProcessTrustedWithOptions`](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions) + `kAXTrustedCheckOptionPrompt` |
| Global hotkey ผ่าน `CGEventTap` (ถ้าใช้) | `ListenEvent` (Input Monitoring) | Input Monitoring | [`CGPreflightListenEventAccess()`](https://developer.apple.com/documentation/coregraphics/cgpreflightlisteneventaccess()) หรือ [`IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)`](https://developer.apple.com/documentation/iokit/3181573-iohidcheckaccess) | [`CGRequestListenEventAccess()`](https://developer.apple.com/documentation/coregraphics/cgrequestlisteneventaccess()) หรือ [`IOHIDRequestAccess`](https://developer.apple.com/documentation/iokit/3181574-iohidrequestaccess) |

หมายเหตุสำคัญ:
- `Accessibility`, `PostEvent`, `ListenEvent` เป็น **3 privilege แยกกันใน TCC** แม้สองตัวแรกจะแสดงใน pane เดียวกัน ([Quinn, thread 727984](https://developer.apple.com/forums/thread/727984)) — Quinn เองบอกว่า "Presumably Accessibility subsumes PostEvent, but I've never tested that" → ในทางปฏิบัติแอปอย่าง VoiceInk ขอ Accessibility (ผ่าน `AXIsProcessTrusted`) ตัวเดียวแล้วทั้ง AX + CGEventPost ใช้งานได้ ([CursorPaster.swift](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Paste/CursorPaster.swift))
- ไมโครโฟน: ระบบจะ prompt เองอัตโนมัติครั้งแรกที่สร้าง `AVCaptureDeviceInput` หรือเรียก `requestAccess` เมื่อไหร่ก็ได้ตามจังหวะที่เราเลือก; ระบบจำคำตอบไว้ ไม่ถามซ้ำ ([AVCaptureDevice.requestAccess](https://developer.apple.com/documentation/avfoundation/avcapturedevice/1624584-requestaccess))
- **จังหวะขอสิทธิ์ (คำแนะนำของผู้วิจัย อิงพฤติกรรม API ที่ documented):** Accessibility ควรขอตอน onboarding เพราะการเปิดสิทธิ์ต้องไป System Settings แล้ว (บ่อยครั้ง) restart แอป — ถ้าไปขอตอนผู้ใช้เพิ่งพูดจบ ข้อความ transcription แรกจะแทรกไม่ได้และ UX พัง; ส่วน Microphone ขอตอนกดอัดครั้งแรกก็ได้เพราะ dialog ของระบบตอบแล้วมีผลทันที

---

## 5. Secure Input (`EnableSecureEventInput` / password fields)

จาก [TN2150 "Using Secure Event Input Fairly"](https://developer.apple.com/library/archive/technotes/tn2150/_index.html):

- Secure Event Input คือกลไกที่โปรเซส (เช่น field รหัสผ่าน — `NSSecureTextField` เปิดให้อัตโนมัติ, หรือ Terminal ที่เปิด "Secure Keyboard Entry") ใช้ป้องกันการดัก keyboard: เมื่อโปรเซสใดเปิดไว้ ระบบจะ "**stop passing keyboard events to any intercept process** whenever any process has enabled secure event input, whether that process is in the foreground or background"
- **การตรวจ**: ฟังก์ชัน `IsSecureEventInputEnabled()` (คู่กับ `EnableSecureEventInput`/`DisableSecureEventInput` — ทั้งสามตัว documented ใน TN2150; เป็น Carbon API ที่ยังใช้ได้) — poll ค่านี้ก่อนแทรกข้อความทุกครั้ง
- ผลต่อแต่ละกลไกของเรา:
  - **Event tap / การดักฟัง**: หยุดรับ keyboard events แน่นอน (ข้อความ TN2150 ข้างบน — กระทบ global hotkey แบบ tap)
  - **การ post / injection**: TN2150 เขียนถึงฝั่ง "intercept" เป็นหลัก — ผลที่แน่นอนต่อ `CGEventPost` ไม่มีเอกสาร Apple ระบุตรง ๆ (ดูหัวข้อสิ่งที่ยืนยันไม่ได้) แต่หลักฐานภาคสนามจาก espanso ระบุว่า Secure Input "prevents applications from performing all accessibility-related tasks, **including Espanso's expansions**, when inside a sensitive context, such as a password field" และตัวแอปหยุดทำงานจน Secure Input ถูกปิด ([espanso — SecureInput troubleshooting](https://espanso.org/docs/troubleshooting/secure-input/))
  - ปัญหาที่พบบ่อย: Secure Input "ค้าง" เพราะ password manager/เบราว์เซอร์เปิดทิ้งไว้เบื้องหลัง ([espanso docs หน้าเดียวกัน](https://espanso.org/docs/troubleshooting/secure-input/); ฝั่งผู้เปิดสิทธิ์ TN2150 กำชับว่า "Enable secure event input only when it is needed and disable it when it is no longer needed")
- **สิ่งที่แอปเราควรทำ** (คำแนะนำของผู้วิจัยจากข้อเท็จจริงข้างบน):
  1. เช็ค `IsSecureEventInputEnabled()` ก่อน insert ทุกครั้ง
  2. ถ้า active → **ไม่พยายาม inject อัตโนมัติ** (ทั้ง 3 วิธีไว้ใจไม่ได้ และการพิมพ์ transcription ลง password field ก็ไม่ใช่สิ่งที่ผู้ใช้ต้องการอยู่แล้ว)
  3. แจ้งผู้ใช้ผ่าน menu-bar icon/notification ว่าอยู่ในโหมด Secure Input พร้อมคงข้อความไว้ใน clipboard (แบบไม่ mark transient) ให้ผู้ใช้กด Cmd+V เอง — pattern เดียวกับที่ espanso เปลี่ยน icon แจ้งสถานะ

---

## สิ่งที่ตรวจสอบ/ยืนยันไม่ได้ (Explicit gaps)

1. **Limit 20 UniChar ของ `CGEventKeyboardSetUnicodeString`** — ไม่มีในเอกสาร Apple ใด ๆ; อ้างได้จาก comment + โค้ดจริงของ espanso เท่านั้น ("bug (or undocumented limit)") — ควรเขียน test ยิงสตริง >20 หน่วยยืนยันบนเครื่องจริงก่อน fix ค่า chunk
2. **พฤติกรรมสระ/วรรณยุกต์ไทยกับ synthetic unicode injection โดยเฉพาะ** — ไม่พบแหล่ง primary ที่ทดสอบ Thai ตรง ๆ (ทั้ง Apple docs, espanso issues, Hammerspoon issues) ข้อสรุปในข้อ 1.3 เป็นการอนุมานจากคำเตือนใน docs + ธรรมชาติของ Unicode — ต้อง eval กับแอปจริง (Notes, Chrome, Terminal, LINE) ก่อน ship
3. **กลไกภายในของ Wispr Flow / MacWhisper / Superwhisper** — closed source ทั้งหมด ยืนยันไม่ได้; ตัวแทนที่ตรวจ source ได้จริงคือ VoiceInk (ซึ่งประกาศตัวเป็น alternative ของสองตัวแรก)
4. **ผลที่แน่นอนของ Secure Input ต่อ "การ post" synthetic events** (`CGEventPost`/Cmd+V สังเคราะห์) — TN2150 ระบุชัดเฉพาะฝั่งการดักฟัง; ฝั่ง post อ้างได้จากพฤติกรรมจริงของ espanso เท่านั้น
5. **"Accessibility subsumes PostEvent" หรือไม่** — Quinn (Apple DTS) เองระบุว่าไม่เคยทดสอบ; แนวปฏิบัติของแอปจริง (VoiceInk) คือขอ Accessibility ตัวเดียว
6. **Settability ของ `kAXSelectedTextAttribute` เป็นการทั่วไป** — Swift symbol แสดง `{ get }`; การใช้ set เพื่อแทรกข้อความเป็น convention ภาคสนามที่ต้องตรวจ per-element ด้วย `AXUIElementIsAttributeSettable` และมีรายงานว่าบางแอปคืน success แต่ไม่มีผลจริง (รายงานจากบทความ/ฟอรัมนักพัฒนา ไม่ใช่เอกสาร Apple)
7. **ตัวเลข delay ที่ "ถูกต้อง" ก่อน paste/restore** — ไม่มีเอกสาร Apple; 100–300 ms เป็นค่า empirical จาก espanso/VoiceInk
8. **รายชื่อแอปที่ ignore Unicode string ใน keyboard event** — Apple ยืนยันว่ามีพฤติกรรมนี้แต่ไม่ระบุรายชื่อ

---

## คำแนะนำสำหรับ spec

### วิธีแทรกข้อความ

| ลำดับ | วิธี | เงื่อนไขการใช้ |
|---|---|---|
| **Primary** | **Clipboard + จำลอง Cmd+V** (post ผ่าน `cghidEventTap`) | ค่า default ทุกกรณี |
| **Fallback** | **`CGEventKeyboardSetUnicodeString` แบบ chunk ≤20 UTF-16 units** (แบ่งตามขอบ grapheme, delay ~1 ms/event) | เมื่อ paste ล้มเหลว/แอปปลายทางบล็อก paste หรือผู้ใช้เลือกโหมด "type-out" ใน settings |
| ไม่ใช้เป็นช่องทางเขียน | AXUIElement — ใช้ **read-only** เท่านั้น (หา focused element, ตรวจ secure/password field) | ตลอดเวลา ก่อน insert |

**เหตุผล:** (1) clipboard ส่งข้อความไทย+อังกฤษยาว ๆ ทั้งก้อนแบบอะตอมมิก ไม่เจอ limit 20 หน่วย/ไม่เจอความเสี่ยง framework แปล keycode เองตามคำเตือนใน [เอกสาร CGEventKeyboardSetUnicodeString](https://developer.apple.com/documentation/coregraphics/1456028-cgeventkeyboardsetunicodestring) (2) เป็นแนวทางเดียวกับแอปจริง: [VoiceInk ใช้ clipboard+Cmd+V เป็นหลัก](https://github.com/Beingpax/VoiceInk/blob/main/VoiceInk/Paste/CursorPaster.swift) และ [espanso สลับไป clipboard อัตโนมัติเมื่อเกิน 100 ตัวอักษร](https://espanso.org/docs/configuration/options/) (3) AX write พังบ่อยเกินไปบน Electron/web content ([Electron docs](https://github.com/electron/electron/blob/main/docs/tutorial/accessibility.md), [electron#36337](https://github.com/electron/electron/issues/36337)) จึงไม่ควรเป็นทั้ง primary และ fallback

**รายละเอียดบังคับของ primary path:**
1. Snapshot pasteboard เดิมทั้ง `NSPasteboardItem`/ทุก type (ไม่ใช่แค่ string — บทเรียนจาก [espanso#2059](https://github.com/espanso/espanso/issues/2059)) + จด `changeCount`
2. เขียนข้อความ + mark `org.nspasteboard.TransientType` และ `org.nspasteboard.AutoGeneratedType` ([nspasteboard.org](http://nspasteboard.org/))
3. รอ ~150–300 ms → post Cmd+V (`cghidEventTap`)
4. รอ ~300 ms → เช็ค `changeCount` ยังเป็นค่าของเรา → restore snapshot; ถ้าไม่ใช่ ห้ามแตะ ([NSPasteboard.changeCount](https://developer.apple.com/documentation/appkit/nspasteboard/1533544-changecount))
5. ก่อนทุก insert: เช็ค `IsSecureEventInputEnabled()` — ถ้า true ให้ระงับการ insert, คงข้อความใน clipboard (ไม่ mark transient), เปลี่ยนสถานะ icon + แจ้งผู้ใช้ ([TN2150](https://developer.apple.com/library/archive/technotes/tn2150/_index.html), [espanso secure-input](https://espanso.org/docs/troubleshooting/secure-input/)); และใช้ AX read ตรวจ role ของ focused element เพื่อกันการพิมพ์ลง password field

### แผนขอ Permission

| สิทธิ์ | เมื่อไหร่ | อย่างไร |
|---|---|---|
| **Microphone** | ครั้งแรกที่ผู้ใช้กดอัดเสียง | [`AVCaptureDevice.requestAccess(for: .audio)`](https://developer.apple.com/documentation/avfoundation/avcapturedevice/1624584-requestaccess) + ใส่ `NSMicrophoneUsageDescription` ใน Info.plist (บังคับ มิฉะนั้น exception) |
| **Accessibility** | ตอน onboarding (ก่อนใช้งานจริงครั้งแรก) เพราะต้องพาผู้ใช้ไป System Settings | [`AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt: true])`](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions) แล้ว poll `AXIsProcessTrusted()` จนผ่าน; ถ้าจะชัวร์เรื่อง `PostEvent` (ซึ่ง Apple ไม่ยืนยันว่าถูก subsume — [Quinn](https://developer.apple.com/forums/thread/727984)) ให้เรียก `CGPreflightPostEventAccess()` ตรวจเพิ่ม และ `CGRequestPostEventAccess()` ถ้ายังไม่ได้ |
| **Input Monitoring** | **ไม่ขอ** ตราบใดที่ hotkey ใช้ `RegisterEventHotKey`/`NSEvent` global monitor และเราไม่สร้าง event tap — การ "แทรก" ข้อความไม่ต้องใช้สิทธิ์นี้ ([Quinn/CGRequestListenEventAccess](https://developer.apple.com/documentation/coregraphics/cgrequestlisteneventaccess())) | — |

