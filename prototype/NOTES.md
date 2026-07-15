# NOTES — คำตอบจาก prototype (สรุปแล้ว 2026-07-15)

> คำถามจาก ticket [004](../wayfinder/tickets/004-prototype-transcription-quality.md):
> โมเดลตัวเต็ง (`google/gemini-2.5-flash`, `google/gemini-2.5-flash-lite`, `openai/gpt-audio-mini`)
> ตัวไหนถอดเสียงไทย+อังกฤษปนกันได้ดีที่สุด และ prompt แบบไหนให้ผล
> "เก็บคำพูดเดิม ลบ filler เติมวรรคตอน" ได้ตรงใจ?

หลักฐานดิบอยู่ใน `results.md` (5 คลิป × 3 โมเดล พร้อมคะแนนจากเจ้าของ, latency, cost)

## คำตอบ

- **โมเดล default:** `google/gemini-2.5-flash-lite` — คะแนนจากเจ้าของ 10, 10, 10, 9 ใน prompt `v2-strict` (ตัดคำไทยถูก, สะกดศัพท์เทคนิคตาม dictionary เป๊ะ เช่น CGEventTap) — คำตัดสินของเจ้าของ: "ส่วนตัวชอบ google/gemini-2.5-flash-lite ใน strict"
- **โมเดลสำรอง:** `openai/gpt-audio-mini` — เร็วสุด (1.8–2.3 วิ) คะแนนรองลงมา (4–10, เฉลี่ย 6.4) จุดอ่อนคือชื่อเฉพาะภาษาไทยเพี้ยน (ยี่ → Lee/G) / ส่วน `gemini-2.5-flash` ตกรอบเพราะแทรกช่องว่างระหว่างคำไทยทุกคำ (คะแนน 4 ทุกคลิป)
- **Prompt variant ที่ชนะ:** `v2-strict` (ดูข้อความเต็มใน `proto_lib.py` / resolution ของ ticket 004) — `v1-minimal` ทำ flash-lite ล้มเหลวทั้งรอบ (ตอบ "Hello I" usage 0/0)
- **วิธี inject custom dictionary:** ต่อท้าย system prompt เป็นรายการคำ — "คำศัพท์เฉพาะที่อาจปรากฏในเสียง — ถ้าได้ยินคำเหล่านี้ให้สะกดตามนี้เป๊ะ ๆ: pood, OpenRouter, ..." — ได้ผลจริง (CGEventTap สะกดถูกทุกครั้งที่โมเดลหลักถอด)
- **Latency จริง (คลิป 12–25 วิ):**
  - `gemini-2.5-flash-lite`: **4.5–6.4 วิ** (ช้าสุดแต่คุณภาพดีสุด — เจ้าของยอมรับ trade-off นี้)
  - `gemini-2.5-flash`: 2.2–2.8 วิ
  - `gpt-audio-mini`: 1.8–2.3 วิ
- **Cost จริง:** flash-lite ~$0.00012–0.00022 ต่อคลิป (ถูกสุด), gpt-audio-mini ~$0.0003, flash ~$0.0004–0.0008
- **ข้อสังเกตอื่น:**
  - เจอ request ล้มเหลวแบบเงียบ 1 ครั้ง (flash-lite + v1-minimal คืนข้อความกุด usage 0/0) → แอปจริงต้องมี retry/ตรวจผลว่าง
  - การลบ filler ไม่สมบูรณ์ 100% — "เอ่อ" หลุดมาบ้าง (clip-005) แต่เจ้าของยังให้ 9-10
  - gpt-audio-mini เกลาข้อความเกินคำพูดจริงเล็กน้อย (เช่น "I'm go" → "I am") — ผิดหลัก verbatim แต่ผู้ใช้บางกรณีอาจชอบ
