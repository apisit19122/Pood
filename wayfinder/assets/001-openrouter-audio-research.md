# งานวิจัย: Audio Input บน OpenRouter สำหรับแอป Dictation ไทย+อังกฤษ

> วันที่ค้นคว้า: 2026-07-15 — อ้างอิงเฉพาะแหล่งข้อมูล primary (เอกสารทางการของ OpenRouter, models API ของ OpenRouter, เอกสาร Google Gemini, เอกสาร OpenAI, เอกสาร Mistral) ทุกข้อมูลมีลิงก์กำกับ สิ่งที่ตรวจสอบไม่ได้จะระบุไว้ชัดเจน

## สรุปและคำแนะนำ (สำหรับ Thai+English code-switching dictation)

| อันดับ | โมเดล | เหตุผล |
|---|---|---|
| 1 | `google/gemini-2.5-flash` | รองรับภาษาไทยตามเอกสาร Google อย่างเป็นทางการ, ราคา audio input $1.00/M tokens (~$0.001 ต่อคลิป 30 วิ), รองรับไฟล์ WAV/MP3/AAC/OGG/FLAC, สถานะ stable (GA) ไม่ใช่ preview |
| 2 | `google/gemini-2.5-flash-lite` | ถูกที่สุดในตระกูล Gemini ที่เป็น GA (audio $0.30/M tokens ≈ $0.0003 ต่อคลิป 30 วิ) เหมาะถ้าเน้น dictation ปริมาณมากและยอมรับความแม่นยำต่ำกว่า Flash เล็กน้อย — ควรทำ eval กับเสียงไทยจริงก่อนตัดสิน |
| 3 (สำรอง) | `openai/gpt-audio-mini` | ราคาบน OpenRouter ถูกมาก (audio $0.60/M tokens) และ Thai อยู่ในรายชื่อภาษา speech-to-text ของ OpenAI แต่รับเฉพาะ `wav`/`mp3` และตัวเลข token-ต่อวินาทีของ audio ฝั่ง OpenAI ไม่มีเอกสารยืนยัน (ดูหมายเหตุข้อ 3) |

**ตัดออก:** `mistralai/voxtral-small-24b-2507` — เอกสาร Mistral ระบุรองรับ 13 ภาษา และ**ไม่มีภาษาไทย**ในรายการที่พบ ([Mistral audio docs](https://docs.mistral.ai/capabilities/audio/)) / `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free` — ฟรีแต่ติด rate limit ของ free tier (50 req/วัน ถ้าไม่เคยเติมเครดิต) จึงไม่เหมาะกับแอป dictation ใช้งานจริง

หมายเหตุ: รุ่นใหม่กว่าอย่าง `google/gemini-3-flash-preview`, `google/gemini-3.1-flash-lite`, `google/gemini-3.5-flash` ก็รับ audio เช่นกัน (ดูตารางข้อ 1) แต่หลายตัวยังเป็น preview และแพงกว่า — ใช้เป็นตัว upgrade path ได้

---

## 1. โมเดลบน OpenRouter ที่รับ Audio Input

ตรวจจาก [OpenRouter models API](https://openrouter.ai/api/v1/models) (public, ไม่ต้องใช้ API key) โดยกรอง `architecture.input_modalities` ที่มี `"audio"` — ณ วันที่ 2026-07-15 พบ **19 รายการ** (ตัดตัวซ้ำ/alias เช่น `~google/gemini-flash-latest`, `~google/gemini-pro-latest` และ `openrouter/auto` ออก) ที่น่าสนใจ:

| Model ID | Context | Input modalities | หมายเหตุ |
|---|---|---|---|
| `google/gemini-2.5-flash` | 1,048,576 | text, image, file, audio, video | GA |
| `google/gemini-2.5-flash-lite` | 1,048,576 | text, image, file, audio, video | GA, ถูกสุดของ Google |
| `google/gemini-2.5-pro` (และ preview 05-06 / 06-05) | 1,048,576 | text, image, file, audio, video | GA |
| `google/gemini-3-flash-preview` | 1,048,576 | text, image, file, audio, video | Preview |
| `google/gemini-3.1-flash-lite` (และ `-preview`) | 1,048,576 | text, image, file, audio, video | |
| `google/gemini-3.1-pro-preview` (และ `-customtools`) | 1,048,576 | text, audio, image, video, file | Preview |
| `google/gemini-3.5-flash` | 1,048,576 | text, image, video, file, audio | รุ่นล่าสุดตระกูล Flash |
| `openai/gpt-audio` | 128,000 | text, audio (output: text, audio) | |
| `openai/gpt-audio-mini` | 128,000 | text, audio (output: text, audio) | |
| `mistralai/voxtral-small-24b-2507` | 32,000 | text, audio, file | ไม่รองรับไทย |
| `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning:free` | 256,000 | text, audio, image, video | ฟรี, ติด free-tier limits |
| `xiaomi/mimo-v2.5` | 1,048,576 | text, audio, image, video | ไม่มีราคา audio แยก, ยังไม่พบเอกสาร primary เรื่องภาษาไทย |

- ไม่พบ `gpt-4o-audio-preview` ใน list ปัจจุบันของ OpenRouter (ฝั่ง OpenAI เองก็ย้ายไปแนะนำตระกูล `gpt-audio` แล้ว — หน้า [Audio and speech guide](https://developers.openai.com/api/docs/guides/audio) ปัจจุบันอ้างถึง `gpt-audio-1.5` เป็นหลัก) และไม่พบ Qwen-audio / Phi-multimodal ที่ประกาศ `audio` ใน `input_modalities` บน OpenRouter ณ วันนี้
- หน้าเว็บกรองโมเดลตาม modality: <https://openrouter.ai/models?fmt=cards&input_modalities=audio>

## 2. รูปแบบ API Request สำหรับส่ง Audio

จากเอกสารทางการ [OpenRouter — Audio Inputs](https://openrouter.ai/docs/features/multimodal/audio):

- ส่งผ่าน endpoint `POST /api/v1/chat/completions` โดยใช้ content part ชนิด **`input_audio`**
- ฟิลด์บังคับ: `input_audio.data` = ไฟล์เสียงเข้ารหัส **base64** และ `input_audio.format` = ชื่อ format
- เอกสารระบุชัด: *"Audio files must be base64-encoded — direct URLs are not supported for audio content"* (ส่ง URL ตรง ๆ ไม่ได้)

```json
{
  "model": "google/gemini-2.5-flash",
  "messages": [{
    "role": "user",
    "content": [
      { "type": "text", "text": "ถอดเสียงเป็นข้อความ (ไทยปนอังกฤษ)" },
      {
        "type": "input_audio",
        "input_audio": { "data": "<base64>", "format": "wav" }
      }
    ]
  }]
}
```

**Format ที่รองรับ** — OpenRouter ระบุรายการกลาง: `wav, mp3, aiff, aac, ogg, flac, m4a, pcm16, pcm24` พร้อมคำเตือนว่า *"Check your model's documentation to confirm which audio formats it supports"* ([OpenRouter audio docs](https://openrouter.ai/docs/features/multimodal/audio)) — ข้อจำกัดรายโมเดลจากเอกสาร first-party:

- **Gemini**: MIME ที่รองรับ = `audio/wav`, `audio/mp3`, `audio/aiff`, `audio/aac`, `audio/ogg` (Vorbis), `audio/flac`; เสียงถูก downsample เป็น 16 Kbps และรวม multi-channel เป็น mono ([Google — Audio understanding](https://ai.google.dev/gemini-api/docs/audio)) ⚠️ ไม่มี `m4a` ในรายการของ Google
- **OpenAI (gpt-audio / gpt-audio-mini)**: `input_audio.format` รองรับเฉพาะ **`wav` และ `mp3`** ([OpenAI — Chat Completions API reference](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create), [Audio guide](https://developers.openai.com/api/docs/guides/audio))

**ขนาด request**: OpenRouter ไม่ได้ระบุ limit ขนาด payload ในเอกสาร audio/limits ที่ตรวจ (ตรวจสอบไม่ได้ — ดูข้อ "สิ่งที่ยืนยันไม่ได้") แต่ฝั่ง Google ระบุว่า inline data ทั้ง request ต้อง **ไม่เกิน 20 MB** ([Google audio docs](https://ai.google.dev/gemini-api/docs/audio)) ซึ่งเป็นเพดานที่ควรยึดเมื่อยิงผ่าน OpenRouter ไปยัง Gemini / คลิปเสียง 30 วิ–2 นาทีแบบ mp3/wav 16kHz อยู่ต่ำกว่าเพดานนี้มาก

**Sample rate**: ไม่มีข้อบังคับ sample rate สำหรับ audio input แบบไฟล์ในเอกสาร OpenRouter/Gemini (Gemini downsample ให้เอง) — ส่วนตัวเลข *16-bit PCM 16kHz* เป็นข้อกำหนดของ **Gemini Live API** (realtime) เท่านั้น ([Gemini Live API](https://ai.google.dev/gemini-api/docs/live-api))

## 3. ราคา และประมาณการต่อคลิป

ราคาจาก [OpenRouter models API](https://openrouter.ai/api/v1/models) (ฟิลด์ `pricing` เป็น USD ต่อ token/หน่วย ตาม [เอกสาร models schema](https://openrouter.ai/docs/models)) แปลงเป็นต่อ 1M tokens:

| โมเดล | Text in | **Audio in** | Output | หมายเหตุ |
|---|---|---|---|---|
| `google/gemini-2.5-flash-lite` | $0.10 | **$0.30** | $0.40 | |
| `google/gemini-2.5-flash` | $0.30 | **$1.00** | $2.50 | |
| `google/gemini-3-flash-preview` | $0.50 | **$1.00** | $3.00 | |
| `google/gemini-3.1-flash-lite` | $0.25 | **$0.50** | $1.50 | |
| `google/gemini-3.5-flash` | $1.50 | **$3.00** | $9.00 | |
| `google/gemini-2.5-pro` | $1.25 | **$1.25** | $10.00 | |
| `openai/gpt-audio` | $2.50 | **$32.00** | $10.00 (audio out $64.00) | |
| `openai/gpt-audio-mini` | $0.60 | **$0.60** | $2.40 (audio out $2.40) | ดูหมายเหตุ ⚠️ ด้านล่าง |
| `mistralai/voxtral-small-24b-2507` | $0.10 | **$100.00** (หน่วยไม่ชัดเจน ⚠️) | $0.30 | |
| `nvidia/nemotron-3-nano-omni...:free` | $0 | $0 | $0 | free tier limits |

**สมมติฐาน token ต่อวินาทีเสียง:**
- **Gemini: 32 tokens/วินาที** — ยืนยันจากเอกสาร Google: *"32 tokens per second of audio (1 minute = 1,920 tokens)"* ([Google audio docs](https://ai.google.dev/gemini-api/docs/audio)) → 30 วิ = 960 tokens, 2 นาที = 3,840 tokens
- **OpenAI: ~10 tokens/วินาที** — ⚠️ **ยืนยันจากเอกสาร primary ไม่ได้** ทั้งหน้า [audio guide](https://developers.openai.com/api/docs/guides/audio) และหน้าโมเดล [gpt-audio-mini](https://developers.openai.com/api/docs/models/gpt-audio-mini) ไม่ระบุอัตรา token ต่อวินาทีของ audio input ตัวเลข 10 tok/s เป็นค่าประมาณที่ใช้กันทั่วไปสำหรับตระกูล GPT-4o audio — โปรดถือเป็น estimate เท่านั้น

ประมาณการต่อคลิป (audio input + text prompt ~20 tokens + output ~100 tokens สำหรับ 30 วิ / ~350 tokens สำหรับ 2 นาที):

| โมเดล | คลิป 30 วิ | คลิป 2 นาที |
|---|---|---|
| `gemini-2.5-flash-lite` | ~$0.00033 | ~$0.0013 |
| `gemini-3.1-flash-lite` | ~$0.00063 | ~$0.0025 |
| `gemini-2.5-flash` | ~$0.0012 | ~$0.0047 |
| `gemini-3-flash-preview` | ~$0.0013 | ~$0.0049 |
| `gemini-3.5-flash` | ~$0.0038 | ~$0.0147 |
| `gpt-audio-mini` (สมมติ 10 tok/s ⚠️) | ~$0.0004 | ~$0.0016 |
| `gpt-audio` (สมมติ 10 tok/s ⚠️) | ~$0.011 | ~$0.042 |

⚠️ **หมายเหตุความไม่แน่นอนด้านราคา:**
- `gpt-audio-mini`: OpenRouter ตั้งราคา audio input = $0.60/M (เท่า text) แต่หน้าโมเดลของ OpenAI เองแสดงเฉพาะราคา text ($0.60/$2.40 ต่อ 1M) ไม่แสดงราคา audio แยก ([OpenAI gpt-audio-mini](https://developers.openai.com/api/docs/models/gpt-audio-mini)) — ตัวเลขที่เรียกเก็บจริงบน OpenRouter คือค่าที่ API ของ OpenRouter รายงาน
- `voxtral-small`: ฟิลด์ `audio: 0.0001` บน OpenRouter — [เอกสาร Pricing Object ของ OpenRouter](https://openrouter.ai/docs/models) ระบุแค่ว่าค่าเป็น *"USD per token/request/unit"* และไม่ได้นิยามฟิลด์ `audio` ไว้ชัด จึง**สรุปหน่วยแน่นอนไม่ได้** (ถ้าเป็นต่อ audio token จะแพงมากผิดปกติ; ถ้าเป็นต่อวินาที ≈ $0.006/นาที)

## 4. Latency

- **ไม่พบตัวเลข latency ที่เป็นเอกสาร** ทั้งจากเอกสาร OpenRouter และหน้าโมเดล — หน้าโมเดลบน openrouter.ai มี section "Performance" (throughput = tokens/sec, latency = round-trip time) แต่ตัวเลขเรนเดอร์ฝั่ง client จึงดึงยืนยันไม่ได้ และ [endpoints API](https://openrouter.ai/api/v1/models/google/gemini-2.5-flash/endpoints) มีฟิลด์ `latency_last_30m` / `throughput_last_30m` แต่คืนค่า `null` เมื่อเรียกแบบไม่ auth (ตรวจเมื่อ 2026-07-15)
- ในทางปฏิบัติ: latency ของงานถอดเสียงสั้นจะ ≈ TTFT ของ provider + เวลา generate output (~100–400 tokens) — แนะนำวัดจริงกับ endpoint ที่เลือก และใช้ streaming เพื่อให้ผู้ใช้เห็นข้อความเร็วขึ้น (ข้อสังเกตของผู้วิจัย ไม่ใช่ตัวเลขจากเอกสาร)

## 5. ข้อจำกัด (Duration / Rate limits)

**ความยาวเสียงสูงสุดต่อ request:**
- Gemini: **9.5 ชั่วโมงต่อ prompt** และ inline request รวมไม่เกิน **20 MB** ([Google audio docs](https://ai.google.dev/gemini-api/docs/audio)) — เกินพอสำหรับ dictation
- OpenAI gpt-audio: ไม่พบ limit ความยาว/ขนาดที่ระบุในเอกสาร chat completions (ตัวเลข 25 MB ที่พบเป็นของ endpoint `transcriptions/translations` เท่านั้น — [Speech-to-text guide](https://developers.openai.com/api/docs/guides/speech-to-text)) แต่ context 128k ของ gpt-audio จำกัดความยาวเสียงโดยอ้อม
- Voxtral Small: context 32k บน OpenRouter; เอกสาร Mistral ระบุ "up to 3 hours" เฉพาะรุ่น Mini Transcribe 2 (batch) — ไม่พบตัวเลขสำหรับ Voxtral Small ([Mistral audio docs](https://docs.mistral.ai/capabilities/audio/))

**Rate limits บน OpenRouter** ([OpenRouter — Limits](https://openrouter.ai/docs/api-reference/limits)):
- โมเดล `:free`: **20 requests/นาที** และ **50 requests/วัน** ถ้าไม่เคยซื้อเครดิต; เพิ่มเป็น **1,000 requests/วัน** เมื่อเคยซื้อเครดิตรวม ≥ **$10**
- โมเดลจ่ายเงิน: จำกัดด้วยยอดเครดิต (หมดเครดิต → HTTP 402) และ limit ฝั่ง upstream provider (เกิน → HTTP 429); OpenRouter ไม่ประกาศ RPM ตายตัวสำหรับโมเดลจ่ายเงินในเอกสารนี้
- เช็คเครดิตคงเหลือได้ที่ `GET /api/v1/key` (ฟิลด์ `limit_remaining`)

## 6. ความเหมาะกับ Thai+English Code-switching

- **Gemini (แนะนำ):** เอกสาร Google Cloud ระบุรายชื่อภาษาที่ Gemini models "understand and respond" ซึ่ง**มี Thai** อยู่ในรายการ (Arabic, Bengali, …, Thai, Turkish, Ukrainian, Vietnamese) — [หน้าโมเดล Gemini 2.5 Flash บน Google Cloud](https://docs.cloud.google.com/vertex-ai/generative-ai/docs/models/gemini/2-5-flash) และ [Gemini 2.5 Flash Model Card (PDF)](https://storage.googleapis.com/deepmind-media/Model-Cards/Gemini-2-5-Flash-Model-Card.pdf); ฝั่งเสียงแบบ realtime เอกสาร [Gemini Live API](https://ai.google.dev/gemini-api/docs/live-api) ระบุ "Converse in 70 supported languages" และมีไทย (ภาษาไทย) ในตัวเลือกภาษา ⚠️ อย่างไรก็ตาม [หน้า audio understanding](https://ai.google.dev/gemini-api/docs/audio) ไม่ได้ enumerate รายชื่อภาษาสำหรับ audio input โดยเฉพาะ (ระบุแค่ความสามารถ language detection / translation) — ควรทำ eval กับเสียงไทยปนอังกฤษจริง
- **OpenAI:** รายชื่อภาษา speech-to-text ของ OpenAI **มี Thai** ([Speech-to-text guide](https://developers.openai.com/api/docs/guides/speech-to-text)) ⚠️ แต่รายการนี้ผูกกับโมเดล `whisper-1` / `gpt-4o(-mini)-transcribe` — ไม่พบ statement รายชื่อภาษาที่ระบุเจาะจงสำหรับ `gpt-audio`/`gpt-audio-mini` ในโหมด chat completions
- **Voxtral:** เอกสาร Mistral อ้าง "accuracy across 13 languages" และ**ไม่พบ Thai** ในเอกสารที่ตรวจ ([Mistral audio docs](https://docs.mistral.ai/capabilities/audio/)) → ไม่แนะนำสำหรับงานนี้
- ข้อดีของแนวทาง LLM-native audio สำหรับ code-switching: สั่งผ่าน prompt ได้โดยตรง (เช่น "คงคำอังกฤษเป็นตัวสะกดอังกฤษ อย่าแปล") ต่างจาก STT แบบ fix ภาษาเดียว (ข้อสังเกตของผู้วิจัย)

## สิ่งที่ตรวจสอบ/ยืนยันไม่ได้ (Explicit gaps)

1. **อัตรา audio tokens/วินาทีของ OpenAI** — ไม่มีในเอกสาร OpenAI ที่ตรวจ ตัวเลขต้นทุน gpt-audio/gpt-audio-mini ในข้อ 3 จึงเป็น estimate จากสมมติฐาน 10 tok/s
2. **ตัวเลข latency/throughput ราย provider บน OpenRouter** — API คืน `null` เมื่อไม่ auth และหน้าเว็บเรนเดอร์ฝั่ง client
3. **Limit ขนาด request body ฝั่ง OpenRouter** — ไม่ระบุในเอกสาร limits/audio
4. **หน่วยของ `pricing.audio` ของ Voxtral บน OpenRouter** — เอกสาร schema ไม่ได้นิยามฟิลด์ `audio`
5. **รายชื่อภาษาแบบ enumerate สำหรับ "audio understanding" ของ Gemini โดยเฉพาะ** — ยืนยันได้เพียงว่า Thai อยู่ในภาษาที่ Gemini รองรับโดยรวม และอยู่ใน 70 ภาษาของ Live API
6. **ราคา audio input ฝั่ง OpenAI ของ gpt-audio-mini** — หน้าโมเดล OpenAI ไม่แสดงราคา audio แยก; ใช้ตัวเลขจาก OpenRouter API เป็นหลักสำหรับการคิดเงินบน OpenRouter
7. **การรองรับภาษาไทยของ `xiaomi/mimo-v2.5` และ `nvidia/nemotron-3-nano-omni`** — ไม่ได้ตรวจเอกสาร first-party ของสองรุ่นนี้
