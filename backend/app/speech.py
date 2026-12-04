"""🎤 Chép lời nói của bé thành chữ (khi máy tính bảng không có dịch vụ nhận giọng nói – ví dụ ứng dụng Google
bị tắt). App ghi âm lúc bé giữ nút micro, thả tay thì gửi lên đây.

Dùng OpenAI gpt-4o-mini-transcribe (rẻ, tiếng Việt tốt); lỗi thì thử whisper-1. KHÔNG lưu âm thanh: chỉ dùng
trong yêu cầu này rồi bỏ; log chỉ ghi độ dài.
"""
from __future__ import annotations

import logging
import os
import time

from . import timing

log = logging.getLogger("cutomo.speech")

MODELS = [os.getenv("STT_MODEL", "gpt-4o-mini-transcribe"), "whisper-1"]
# Gợi ý ngữ cảnh: bé tiểu học nói về bài học → chép số bằng chữ số, đúng chính tả tiếng Việt.
PROMPT_VI = ("Học sinh tiểu học Việt Nam đang trả lời gia sư Einstein về bài học: toán, tiếng Việt, khoa học. "
             "Viết số bằng chữ số, ví dụ 12 cộng 5 bằng 17.")
PROMPT_EN = "A Vietnamese primary-school child practising simple English words and sentences."

_client = None


def _openai():
    global _client
    if _client is None:
        from openai import OpenAI

        _client = OpenAI(timeout=20.0, max_retries=0)
    return _client


def available() -> bool:
    return bool(os.getenv("OPENAI_API_KEY"))


def transcribe(audio: bytes, filename: str = "speech.wav", lang: str = "vi") -> str:
    lang = "en" if lang == "en" else "vi"
    last: Exception | None = None
    for model in MODELS:
        t0 = time.perf_counter()
        try:
            r = _openai().audio.transcriptions.create(
                model=model, file=(filename, audio), language=lang,
                prompt=PROMPT_EN if lang == "en" else PROMPT_VI)
            timing.record("stt", time.perf_counter() - t0, model)
            text = (getattr(r, "text", "") or "").strip()
            log.info("stt %s: %d byte → %d ký tự", model, len(audio), len(text))
            return text
        except Exception as e:  # noqa: BLE001
            timing.record("stt-err", time.perf_counter() - t0, model)
            log.warning("stt %s lỗi: %s", model, e)
            last = e
    raise RuntimeError(f"không chép được lời nói: {last}")
