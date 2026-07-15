---
title: "Research: OpenRouter รองรับ audio input ยังไงบ้าง"
labels: [wayfinder:research]
status: closed
assignee: oat (claude session)
closed: 2026-07-15
blocked-by: []
parent: ../MAP.md
---

## Question

OpenRouter รับ audio input ได้ผ่านโมเดลไหนบ้าง และเงื่อนไขการใช้งานเป็นยังไง? ต้องรู้ก่อนตัดสินใจเลือกโมเดลและออกแบบ audio pipeline:

- โมเดลไหนบน OpenRouter รับ audio ได้ (Gemini 2.x Flash, GPT-4o-audio, อื่น ๆ) และตัวไหนน่าจะถอดไทย+อังกฤษปนกันได้ดี
- รูปแบบการส่ง audio ใน API (base64 ใน message? รองรับ format อะไร — wav/mp3/m4a, sample rate, ขนาดไฟล์สูงสุด)
- ราคาโดยประมาณต่อการถอดเสียง 30 วินาที – 2 นาที ของแต่ละโมเดลตัวเต็ง
- Latency ที่คาดหวังได้ (จากเอกสาร/รายงานผู้ใช้ — ตัวเลขจริงจะวัดใน prototype)
- ข้อจำกัดอื่น เช่น rate limit, ความยาวเสียงสูงสุด

ผลลัพธ์: สรุปเป็นไฟล์ markdown แนบลิงก์ไว้ในตั๋วนี้ พร้อมรายชื่อโมเดลตัวเต็ง 2–3 ตัวสำหรับเอาไปทดสอบจริงใน [ทดสอบถอดเสียงไทย+อังกฤษจริงและเลือกโมเดล](004-prototype-transcription-quality.md)

## Resolution (2026-07-15)

รายงานฉบับเต็ม (ทุกข้ออ้างอิง primary source): [001-openrouter-audio-research.md](../assets/001-openrouter-audio-research.md)

**โมเดลตัวเต็งสำหรับ prototype:**
1. `google/gemini-2.5-flash` — ตัวหลัก: Thai อยู่ในรายชื่อภาษาที่ Google รองรับทางการ, GA, รับ WAV/MP3/AAC/OGG/FLAC, ~$0.0012/คลิป 30 วิ, ~$0.0047/2 นาที
2. `google/gemini-2.5-flash-lite` — ตัวประหยัด: ~$0.0003/คลิป 30 วิ ต้อง eval เสียงไทยจริงก่อน
3. `openai/gpt-audio-mini` — สำรอง: ถูก แต่รับเฉพาะ wav/mp3 และอัตรา audio token/วินาทีไม่มีเอกสารยืนยัน

**ข้อเท็จจริงสำคัญสำหรับ spec:**
- ส่ง audio ผ่าน `/api/v1/chat/completions` ด้วย content part `input_audio` (base64 + field `format`)
- อัตรา audio token ของ Gemini: 32 tokens/วินาที (เอกสาร Google)
- Gemini รับเสียง inline สูงสุด 20 MB ต่อ request (ยาวเกินพอสำหรับ dictation)
- Rate limit: โมเดลจ่ายเงินจำกัดด้วยเครดิตเป็นหลัก (free tier 50 req/วัน ไม่เกี่ยวถ้าใช้โมเดลจ่ายเงิน)
- ตัดทิ้ง: Voxtral (ไม่รองรับไทย)
- ยืนยันไม่ได้จากเอกสาร: ตัวเลข latency ราย provider → วัดจริงใน prototype
