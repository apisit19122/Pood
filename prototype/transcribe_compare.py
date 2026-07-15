#!/usr/bin/env python3
"""PROTOTYPE — TUI shell เปรียบเทียบการถอดเสียงไทย+อังกฤษผ่าน OpenRouter (ทิ้งได้ทั้งไฟล์)

รัน: python3 prototype/transcribe_compare.py
"""

import base64
import concurrent.futures
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import proto_lib

PROTO_DIR = Path(__file__).resolve().parent
CLIPS_DIR = PROTO_DIR / "clips"
KEY_FILE = PROTO_DIR / ".openrouter_key"
DICT_FILE = PROTO_DIR / "dictionary.txt"
RESULTS_FILE = PROTO_DIR / "results.md"

BOLD = "\x1b[1m"
DIM = "\x1b[2m"
RESET = "\x1b[0m"


# ---------- config / IO ----------

def load_api_key():
    import os

    key = os.environ.get("OPENROUTER_API_KEY", "").strip()
    if key:
        return key
    if KEY_FILE.exists():
        key = KEY_FILE.read_text().strip()
        if key:
            return key
    key = input("วาง OpenRouter API key (จะเก็บไว้ใน prototype/.openrouter_key): ").strip()
    if not key:
        print("ไม่มี key — ออกจากโปรแกรม")
        sys.exit(1)
    KEY_FILE.write_text(key + "\n")
    return key


def load_dictionary():
    if not DICT_FILE.exists():
        return []
    terms = []
    for line in DICT_FILE.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            terms.append(line)
    return terms


def record_clip():
    CLIPS_DIR.mkdir(exist_ok=True)
    n = len(list(CLIPS_DIR.glob("clip-*.wav"))) + 1
    path = CLIPS_DIR / f"clip-{n:03d}.wav"
    import subprocess

    result = subprocess.run(["swift", str(PROTO_DIR / "record.swift"), str(path)])
    if result.returncode != 0 or not path.exists():
        print("อัดเสียงไม่สำเร็จ")
        return None
    return path


# ---------- OpenRouter call ----------

def call_model(api_key, model, system_prompt, audio_b64, audio_format):
    body = proto_lib.build_request_body(model, system_prompt, audio_b64, audio_format)
    req = urllib.request.Request(
        proto_lib.OPENROUTER_ENDPOINT,
        data=json.dumps(body).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
        },
    )
    start = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            data = json.loads(resp.read().decode("utf-8"))
        latency = time.monotonic() - start
        return {
            "model": model,
            "ok": True,
            "latency_s": latency,
            "transcript": proto_lib.extract_transcript(data),
            "usage": proto_lib.extract_usage(data),
        }
    except urllib.error.HTTPError as e:
        detail = e.read().decode("utf-8", errors="replace")[:300]
        return {"model": model, "ok": False, "latency_s": time.monotonic() - start,
                "error": f"HTTP {e.code}: {detail}"}
    except Exception as e:  # timeout, network ฯลฯ — prototype จับรวบ
        return {"model": model, "ok": False, "latency_s": time.monotonic() - start,
                "error": str(e)}


def run_round(state, clip_path):
    audio_format = "mp3" if clip_path.suffix.lower() == ".mp3" else "wav"
    audio_b64 = base64.b64encode(clip_path.read_bytes()).decode("ascii")
    system_prompt = proto_lib.build_system_prompt(state["variant"], state["dictionary"])
    models = [m for m in proto_lib.CANDIDATE_MODELS if m in state["enabled_models"]]
    print(f"\nส่งคลิป {clip_path.name} ({len(audio_b64) // 1024} KB base64) "
          f"ไปยัง {len(models)} โมเดลพร้อมกัน...")
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(models)) as pool:
        futures = [
            pool.submit(call_model, state["api_key"], m, system_prompt, audio_b64, audio_format)
            for m in models
        ]
        results = [f.result() for f in futures]
    state["last_clip"] = clip_path
    state["last_results"] = results
    append_results(state, clip_path, results)


# ---------- results log ----------

def append_results(state, clip_path, results):
    lines = [f"\n## {clip_path.name} — prompt `{state['variant']}`, "
             f"dictionary {len(state['dictionary'])} คำ\n"]
    for r in results:
        lines.append(f"### {r['model']} — {r['latency_s']:.2f}s")
        if r["ok"]:
            u = r["usage"]
            cost = f"${u['cost_usd']:.6f}" if u.get("cost_usd") is not None else "?"
            lines.append(f"tokens in/out: {u['prompt_tokens']}/{u['completion_tokens']}, cost: {cost}")
            lines.append(f"\n> {r['transcript']}\n")
        else:
            lines.append(f"\nERROR: {r['error']}\n")
        lines.append("**คะแนน/ความเห็น:** _(เติมเอง)_\n")
    with RESULTS_FILE.open("a", encoding="utf-8") as f:
        f.write("\n".join(lines))


# ---------- rendering ----------

def render(state):
    print("\x1b[2J\x1b[H", end="")
    print(f"{BOLD}pood prototype — เปรียบเทียบถอดเสียงไทย+อังกฤษ (OpenRouter){RESET}")
    print(f"{DIM}prompt variant:{RESET} {state['variant']}   "
          f"{DIM}dictionary:{RESET} {len(state['dictionary'])} คำ")
    for m in proto_lib.CANDIDATE_MODELS:
        mark = "✅" if m in state["enabled_models"] else "⬜"
        print(f"  {mark} {m}")
    render_last_results(state)
    print(f"\n{BOLD}[r]{RESET}{DIM} อัดเสียงแล้วส่ง  {RESET}"
          f"{BOLD}[f]{RESET}{DIM} ส่งไฟล์เสียง  {RESET}"
          f"{BOLD}[p]{RESET}{DIM} สลับ prompt  {RESET}"
          f"{BOLD}[m]{RESET}{DIM} เปิด/ปิดโมเดล  {RESET}"
          f"{BOLD}[d]{RESET}{DIM} ดู dictionary  {RESET}"
          f"{BOLD}[q]{RESET}{DIM} ออก{RESET}")


def render_last_results(state):
    if not state["last_results"]:
        print(f"\n{DIM}ยังไม่มีผล — กด r เพื่ออัดเสียงคลิปแรก{RESET}")
        return
    print(f"\n{BOLD}ผลล่าสุด — {state['last_clip'].name}{RESET} "
          f"{DIM}(บันทึกลง results.md แล้ว){RESET}")
    for r in state["last_results"]:
        print(f"\n  {BOLD}{r['model']}{RESET}  {DIM}{r['latency_s']:.2f}s{RESET}")
        if r["ok"]:
            u = r["usage"]
            cost = f"${u['cost_usd']:.6f}" if u.get("cost_usd") is not None else "?"
            print(f"  {DIM}tokens {u['prompt_tokens']}/{u['completion_tokens']} cost {cost}{RESET}")
            print(f"  {r['transcript']}")
        else:
            print(f"  ❌ {r['error']}")


# ---------- command handlers ----------

def handle_record(state):
    clip = record_clip()
    if clip:
        run_round(state, clip)


def handle_file(state):
    raw = input("path ไฟล์เสียง (wav/mp3): ").strip()
    path = Path(raw).expanduser()
    if not path.exists():
        input(f"ไม่พบไฟล์ {path} — Enter เพื่อกลับ")
        return
    run_round(state, path)


def handle_prompt(state):
    keys = list(proto_lib.PROMPT_VARIANTS.keys())
    for i, k in enumerate(keys, 1):
        print(f"  [{i}] {k}")
    choice = input("เลือก variant: ").strip()
    if choice.isdigit() and 1 <= int(choice) <= len(keys):
        state["variant"] = keys[int(choice) - 1]


def handle_models(state):
    for i, m in enumerate(proto_lib.CANDIDATE_MODELS, 1):
        mark = "✅" if m in state["enabled_models"] else "⬜"
        print(f"  [{i}] {mark} {m}")
    choice = input("เลขโมเดลที่จะสลับ on/off: ").strip()
    if choice.isdigit() and 1 <= int(choice) <= len(proto_lib.CANDIDATE_MODELS):
        m = proto_lib.CANDIDATE_MODELS[int(choice) - 1]
        if m in state["enabled_models"]:
            state["enabled_models"].discard(m)
        else:
            state["enabled_models"].add(m)


def handle_dictionary(state):
    state["dictionary"] = load_dictionary()
    print(f"dictionary ({DICT_FILE.name}) — {len(state['dictionary'])} คำ:")
    for t in state["dictionary"]:
        print(f"  - {t}")
    input("แก้ไฟล์ได้เลยแล้วกลับมา (โหลดใหม่ให้แล้ว) — Enter เพื่อกลับ")


def main():
    state = {
        "api_key": load_api_key(),
        "variant": proto_lib.DEFAULT_VARIANT,
        "dictionary": load_dictionary(),
        "enabled_models": set(proto_lib.CANDIDATE_MODELS),
        "last_clip": None,
        "last_results": [],
    }
    handlers = {
        "r": handle_record,
        "f": handle_file,
        "p": handle_prompt,
        "m": handle_models,
        "d": handle_dictionary,
    }
    while True:
        render(state)
        cmd = input("\n> ").strip().lower()
        if cmd == "q":
            break
        handler = handlers.get(cmd)
        if handler:
            handler(state)


if __name__ == "__main__":
    main()
