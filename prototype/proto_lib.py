"""PROTOTYPE — logic ล้วนสำหรับทดสอบถอดเสียงผ่าน OpenRouter

ส่วนนี้คือของที่ "เก็บได้" จาก prototype: prompt variants, วิธี inject custom dictionary,
และรูปแบบ request body — เมื่อได้ข้อสรุปแล้วยกไปเขียนลง spec/แอปจริง ส่วน TUI ทิ้งทั้งหมด

ห้ามมี I/O หรือโค้ด terminal ในไฟล์นี้
"""

OPENROUTER_ENDPOINT = "https://openrouter.ai/api/v1/chat/completions"

# โมเดลตัวเต็งจาก wayfinder/assets/001-openrouter-audio-research.md
CANDIDATE_MODELS = [
    "google/gemini-2.5-flash",
    "google/gemini-2.5-flash-lite",
    "openai/gpt-audio-mini",
]

# ร่าง system prompt — เพิ่ม variant ใหม่ได้เลย TUI จะเห็นเองอัตโนมัติ
PROMPT_VARIANTS = {
    "v1-minimal": (
        "ถอดเสียงพูดต่อไปนี้เป็นข้อความ ผู้พูดพูดไทยปนอังกฤษ "
        "คำที่พูดเป็นภาษาอังกฤษให้สะกดเป็นภาษาอังกฤษ ห้ามแปล "
        "ลบคำอืมอา (เอ่อ อ่า อืม um uh) เติมวรรคตอนให้เหมาะสม "
        "ตอบเฉพาะข้อความที่ถอดได้เท่านั้น"
    ),
    "v2-strict": (
        "You are a dictation transcription engine.\n"
        "- ผู้พูดพูดภาษาไทยปนอังกฤษ (code-switching) ถอดตามที่พูดจริงทุกคำ\n"
        "- คำที่พูดเป็นภาษาอังกฤษ ให้สะกดเป็นภาษาอังกฤษ ห้ามแปลเป็นไทย\n"
        "- ลบเฉพาะ filler words: เอ่อ, อ่า, อืม, แบบว่า, um, uh, like\n"
        "- เติมวรรคตอนและเว้นวรรคให้อ่านง่าย แต่ห้ามแก้คำ ห้ามสรุป ห้ามเพิ่มเนื้อหา\n"
        "- ถ้าเสียงเงียบหรือไม่มีคำพูด ให้ตอบข้อความว่าง\n"
        "- ตอบเฉพาะ transcript เท่านั้น ห้ามมีคำอธิบายหรือ markdown"
    ),
}

DEFAULT_VARIANT = "v2-strict"


def build_system_prompt(variant_key, dictionary_terms):
    """ประกอบ system prompt + inject custom dictionary ต่อท้าย"""
    prompt = PROMPT_VARIANTS[variant_key]
    if dictionary_terms:
        terms = ", ".join(dictionary_terms)
        prompt += (
            "\n\nคำศัพท์เฉพาะที่อาจปรากฏในเสียง — ถ้าได้ยินคำเหล่านี้ให้สะกดตามนี้เป๊ะ ๆ: "
            + terms
        )
    return prompt


def build_request_body(model, system_prompt, audio_b64, audio_format):
    """request body ตามเอกสาร OpenRouter audio input (input_audio + base64)"""
    return {
        "model": model,
        "messages": [
            {"role": "system", "content": system_prompt},
            {
                "role": "user",
                "content": [
                    {"type": "text", "text": "ถอดเสียงไฟล์นี้"},
                    {
                        "type": "input_audio",
                        "input_audio": {"data": audio_b64, "format": audio_format},
                    },
                ],
            },
        ],
        # ขอ usage/cost กลับมาด้วยเพื่อดูต้นทุนจริงต่อคลิป
        "usage": {"include": True},
    }


def extract_transcript(response_json):
    """ดึงข้อความถอดเสียงจาก response ของ chat completions"""
    choices = response_json.get("choices") or []
    if not choices:
        return ""
    message = choices[0].get("message") or {}
    return (message.get("content") or "").strip()


def extract_usage(response_json):
    """ดึง token usage + cost (ถ้ามี) เป็น dict สรุปสั้น ๆ"""
    usage = response_json.get("usage") or {}
    return {
        "prompt_tokens": usage.get("prompt_tokens"),
        "completion_tokens": usage.get("completion_tokens"),
        "cost_usd": usage.get("cost"),
    }
