---
title: "Prototype: ทดสอบถอดเสียงไทย+อังกฤษจริงผ่าน OpenRouter และเลือกโมเดล"
labels: [wayfinder:prototype]
status: closed
assignee: oat
blocked-by: ["001-research-openrouter-audio.md"]
parent: ../MAP.md
---

## Question

โมเดลตัวเต็งจาก [Research: OpenRouter รองรับ audio input ยังไงบ้าง](001-research-openrouter-audio.md) ตัวไหนถอดเสียงไทย+อังกฤษปนกันได้ดีที่สุดในการใช้งานจริง และ prompt แบบไหนให้ผล "เก็บคำพูดเดิม ลบ filler เติมวรรคตอน" ได้ตรงใจ?

แนวทาง: เขียนสคริปต์เล็ก ๆ (ภาษาอะไรก็ได้ที่เร็วสุด) อัด/ใช้คลิปเสียงตัวอย่างที่พูดไทยปนอังกฤษหลาย ๆ แบบ (ศัพท์เทคนิค, ชื่อโปรเจกต์, ประโยคยาว) ส่งให้แต่ละโมเดลเทียบกัน โดยผู้ใช้เป็นคนตัดสินคุณภาพ (HITL)

ต้องได้คำตอบ:
- โมเดล default ของแอป + โมเดลสำรอง
- ร่าง system prompt สำหรับถอด+ลบ filler+เติมวรรคตอน และวิธี inject custom dictionary เข้า prompt
- ตัวเลข latency จริงต่อความยาวเสียง (ใช้ตัดสินใจนโยบาย timeout/loading ต่อ)

ผลลัพธ์: สคริปต์ prototype + สรุปผลเทียบโมเดล แนบลิงก์ในตั๋ว

---

**สถานะ (2026-07-15):** สร้าง prototype harness แล้วที่ [`prototype/`](../../prototype/README.md) — รัน `python3 prototype/transcribe_compare.py` อัดเสียง/ส่งไฟล์ให้ 3 โมเดลพร้อมกัน วัด latency+cost บันทึกทุกรอบลง `prototype/results.md` รอเจ้าของทดสอบด้วยเสียงจริงและตัดสินคุณภาพ (HITL) แล้วเติมคำตอบใน `prototype/NOTES.md` ก่อนปิด ticket

---

## Resolution (2026-07-15)

ทดสอบจริง 5 คลิป (ยาว 12–25 วิ, ไทยปนอังกฤษ + ศัพท์เทคนิค + ชื่อเฉพาะ) × 3 โมเดล เจ้าของให้คะแนนทุกผล — หลักฐานดิบ: [`prototype/results.md`](../../prototype/results.md), สรุป: [`prototype/NOTES.md`](../../prototype/NOTES.md)

- **โมเดล default: `google/gemini-2.5-flash-lite`** — คะแนน 10, 10, 10, 9 ใน prompt strict; ตัดคำไทยถูกต้อง สะกดศัพท์จาก dictionary เป๊ะ (CGEventTap); คำตัดสินเจ้าของ: "ส่วนตัวชอบ google/gemini-2.5-flash-lite ใน strict" — ยอมรับ trade-off ที่ช้ากว่า
- **โมเดลสำรอง: `openai/gpt-audio-mini`** — เร็วสุด (1.8–2.3 วิ) คะแนนรอง (เฉลี่ย 6.4); จุดอ่อน: ชื่อเฉพาะไทยเพี้ยน (ยี่ → Lee/G) และเกลาคำพูดเกิน verbatim เล็กน้อย
- **ตัดทิ้ง: `google/gemini-2.5-flash`** — แทรกช่องว่างระหว่างคำไทยทุกคำ ใช้เป็น dictation ไม่ได้ (คะแนน 4 ทุกคลิป)
- **Prompt ที่ชนะ: `v2-strict`** (bullet list สไตล์ "You are a dictation transcription engine" + กติกา verbatim/ห้ามแปล/ลบ filler/เติมวรรคตอน/เสียงเงียบตอบว่าง/ตอบเฉพาะ transcript — ข้อความเต็มใน [`prototype/proto_lib.py`](../../prototype/proto_lib.py)) — ส่วน `v1-minimal` ทำ flash-lite ล้มเหลวทั้งรอบ (ตอบกุด "Hello I", usage 0/0)
- **Custom dictionary:** inject ต่อท้าย system prompt เป็นรายการคำ ("คำศัพท์เฉพาะที่อาจปรากฏในเสียง — ถ้าได้ยินคำเหล่านี้ให้สะกดตามนี้เป๊ะ ๆ: ...") — ยืนยันว่าได้ผลจริง
- **Latency จริง (คลิป 12–25 วิ):** flash-lite 4.5–6.4 วิ / gpt-audio-mini 1.8–2.3 วิ / flash 2.2–2.8 วิ — ตัวเลขนี้ใช้เคาะนโยบาย timeout/loading ต่อ
- **Cost จริง:** flash-lite ถูกสุด ~$0.0001–0.0002 ต่อคลิป
- **ข้อค้นพบแถม:** เจอ request ล้มเหลวแบบเงียบ 1 ครั้ง (ข้อความกุด + usage 0/0) → spec ต้องมีการตรวจผลว่าง/retry
