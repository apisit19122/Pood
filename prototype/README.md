# PROTOTYPE — ทดสอบถอดเสียงไทย+อังกฤษผ่าน OpenRouter (โค้ดทิ้งได้)

> ตอบคำถามของ ticket [004-prototype-transcription-quality](../wayfinder/tickets/004-prototype-transcription-quality.md):
> โมเดลไหนถอดเสียงไทยปนอังกฤษได้ดีสุด, prompt แบบไหนให้ผล "เก็บคำพูดเดิม ลบ filler เติมวรรคตอน" ตรงใจ,
> inject custom dictionary ยังไง, และ latency จริงเท่าไหร่
>
> **โค้ดชุดนี้เป็น prototype ใช้แล้วทิ้ง** — คำตอบถูกบันทึกใน [NOTES.md](NOTES.md) แล้วลบโฟลเดอร์นี้ได้เลย

## วิธีรัน (คำสั่งเดียว)

```sh
python3 prototype/transcribe_compare.py
```

รันจาก root ของ repo — สคริปต์จะถาม OpenRouter API key ครั้งแรก (เก็บลง `prototype/.openrouter_key`)

## ใช้ยังไง

- กด `r` เพื่ออัดเสียงจากไมค์ (พูดไทยปนอังกฤษ) — กด Enter เพื่อหยุดอัด แล้วคลิปจะถูกส่งให้ทุกโมเดลพร้อมกัน
- กด `f` เพื่อส่งไฟล์เสียงที่มีอยู่แล้ว (wav/mp3)
- กด `p` สลับ prompt variant, `m` เปิด/ปิดโมเดล, `d` ดู custom dictionary
- ผลทุกรอบถูก append ลง `prototype/results.md` — เขียนความเห็น/คะแนนต่อท้ายแต่ละรอบได้เลย
- แก้คำศัพท์เฉพาะได้ที่ `prototype/dictionary.txt` (บรรทัดละคำ, `#` = comment)

## ไฟล์

- `transcribe_compare.py` — TUI shell (ทิ้ง)
- `proto_lib.py` — logic ล้วน: prompt variants, การ inject dictionary, การประกอบ request (ส่วนนี้ยกไปใช้ต่อใน spec/แอปจริงได้)
- `record.swift` — ตัวอัดเสียงจิ๋ว wav 16kHz mono (ทิ้ง)
- `clips/` — เสียงที่อัดไว้, `results.md` — ผลเปรียบเทียบ
