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

        _client = OpenAI(timeout=9.0, max_retries=0)
    return _client


_POOL = None


def available() -> bool:
    return bool(os.getenv("OPENAI_API_KEY"))


def _one(model: str, audio: bytes, filename: str, lang: str) -> str:
    t0 = time.perf_counter()
    try:
        r = _openai().audio.transcriptions.create(
            model=model, file=(filename, audio), language=lang,
            prompt=PROMPT_EN if lang == "en" else PROMPT_VI)
    except Exception:
        timing.record("stt-err", time.perf_counter() - t0, model)
        raise
    timing.record("stt", time.perf_counter() - t0, model)
    text = (getattr(r, "text", "") or "").strip()
    log.info("stt %s: %d byte → %d ký tự", model, len(audio), len(text))
    return text


def transcribe(audio: bytes, filename: str = "speech.wav", lang: str = "vi") -> str:
    """Hai mô hình chạy ĐUA (đo 04/12: có lần một mô hình mất 17 giây) – lấy kết quả về trước, tối đa ~9 giây."""
    global _POOL
    import contextvars
    from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait

    lang = "en" if lang == "en" else "vi"
    if _POOL is None:
        _POOL = ThreadPoolExecutor(max_workers=8, thread_name_prefix="stt")
    futs = {_POOL.submit(contextvars.copy_context().run, _one, m, audio, filename, lang): m for m in MODELS}
    pending = set(futs)
    best = MODELS[0]  # nghe tiếng Việt tốt hơn → về sau một chút vẫn ưu tiên
    last: Exception | None = None
    fallback: str | None = None
    deadline = time.perf_counter() + 10
    while pending:
        done, pending = wait(pending, timeout=max(0.05, deadline - time.perf_counter()), return_when=FIRST_COMPLETED)
        if not done:
            break
        for f in done:
            try:
                text = f.result()
            except Exception as e:  # noqa: BLE001
                log.warning("stt lỗi: %s", e)
                last = e
                continue
            if futs[f] == best and text:
                return text
            if text and fallback is None:
                fallback = text
                deadline = min(deadline, time.perf_counter() + 0.8)  # chờ bản tốt hơn thêm tối đa 0,8 s
    if fallback is not None:
        return fallback
    if last is None:
        return ""  # cả hai đều không nghe ra chữ nào
    raise RuntimeError(f"không chép được lời nói: {last}")
