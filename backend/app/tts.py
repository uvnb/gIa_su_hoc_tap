"""Giọng Einstein tự nhiên tạo trên máy chủ: mô hình mã nguồn mở Piper "vi_VN-vais1000-medium" (MIT,
dữ liệu VAIS-1000 CC BY 4.0) chạy bằng sherpa-onnx (Apache-2.0).

Máy tính bảng của bé (chip Cortex-A53) tạo giọng này quá chậm (1 giây giọng mất ~3 giây), còn máy chủ chỉ
mất ~0,1 giây – nên app xin máy chủ đọc từng câu rồi lưu lại file WAV; mất mạng thì app tự tạo trên máy.

Mô hình (64 MB) không nằm trong git: khi triển khai, scripts/deploy_vercel.py chép từ app/assets/tts/vi
(tải bằng app/tool/fetch_tts_model.py) vào app/tts_model/.
"""
from __future__ import annotations

import logging
import os
import struct
import threading
import time
from collections import OrderedDict
from pathlib import Path

log = logging.getLogger("cu.tts")

_HERE = Path(__file__).resolve().parent
_CANDIDATES = [
    Path(os.environ["TTS_MODEL_DIR"]) if os.environ.get("TTS_MODEL_DIR") else None,
    _HERE / "tts_model",
    _HERE.parent.parent / "app" / "assets" / "tts" / "vi",  # chạy từ kho mã trên máy tính
]

_lock = threading.Lock()
_engine = None
_failed = False
_cache: OrderedDict[tuple, bytes] = OrderedDict()
_CACHE_MAX = 300


def model_dir() -> Path | None:
    for d in _CANDIDATES:
        if d is not None and (d / "vi.onnx").exists() and (d / "tokens.txt").exists():
            return d
    return None


_preloaded = False


def _sherpa():
    """import sherpa_onnx. Trên Vercel, các thư viện .so đi kèm gói (libonnxruntime, libasound) bị bỏ khi
    đóng gói → scripts/deploy_vercel.py chép chúng vào app/tts_lib/, nạp trước ở đây (RTLD_GLOBAL)."""
    global _preloaded
    if not _preloaded:
        _preloaded = True
        lib = _HERE / "tts_lib"
        if lib.is_dir():
            import ctypes

            for pattern in ("libasound*", "libonnxruntime.so*"):
                for f in sorted(lib.glob(pattern)):
                    try:
                        ctypes.CDLL(str(f), mode=ctypes.RTLD_GLOBAL)
                    except OSError as e:
                        log.warning("Không nạp được %s: %s", f.name, e)
    import sherpa_onnx

    return sherpa_onnx


def available() -> bool:
    if _failed or model_dir() is None:
        return False
    try:
        _sherpa()
    except Exception:  # noqa: BLE001
        return False
    return True


def status() -> dict:
    """Tình trạng giọng tự nhiên (cho /v1/health) – không lộ đường dẫn máy chủ."""
    d = model_dir()
    try:
        _sherpa()
        lib = "ok"
    except Exception as e:  # noqa: BLE001
        lib = f"{type(e).__name__}: {e}"[:160]
    return {"model": d is not None, "lib": lib, "loaded": _engine is not None, "failed": _failed}


_warming = False


def warm_async() -> None:
    """Nạp sẵn mô hình giọng ở nền (gọi từ /v1/ping) để câu đầu tiên Einstein nói không phải chờ nạp."""
    global _warming
    if _warming or _engine is not None or _failed or model_dir() is None:
        return
    _warming = True

    def run():
        try:
            with _gen_lock:
                _get_engine()
        except Exception as e:  # noqa: BLE001
            log.warning("Nạp sẵn giọng lỗi: %s", e)

    threading.Thread(target=run, daemon=True).start()


def _get_engine():
    global _engine, _failed
    if _engine is not None:
        return _engine
    d = model_dir()
    if d is None:
        raise RuntimeError("chưa có mô hình giọng")
    try:
        sherpa_onnx = _sherpa()
        cfg = sherpa_onnx.OfflineTtsConfig(
            model=sherpa_onnx.OfflineTtsModelConfig(
                vits=sherpa_onnx.OfflineTtsVitsModelConfig(
                    model=str(d / "vi.onnx"),
                    lexicon="",
                    tokens=str(d / "tokens.txt"),
                    data_dir=str(d / "espeak-ng-data"),
                    noise_scale=0.6,
                    noise_scale_w=0.75,
                ),
                num_threads=max(1, min(4, os.cpu_count() or 1)),
                provider="cpu",
            ),
            max_num_sentences=1,
        )
        _engine = sherpa_onnx.OfflineTts(cfg)
        log.info("Đã nạp giọng Piper vais1000 từ %s", d)
        return _engine
    except Exception:
        _failed = True
        raise


def resample(samples, factor: float) -> list[float]:
    """"Đọc nhanh" các mẫu theo hệ số [factor] → giọng cao hơn (giống app)."""
    n_in = len(samples)
    if abs(factor - 1.0) < 0.01 or n_in == 0:
        return list(samples)
    n = int(n_in / factor)
    out = [0.0] * n
    for i in range(n):
        x = i * factor
        j = int(x)
        t = x - j
        a = samples[j]
        b = samples[j + 1] if j + 1 < n_in else a
        out[i] = a + (b - a) * t
    return out


def wav_bytes(samples, sample_rate: int, lead_ms: int = 60) -> bytes:
    """WAV PCM 16-bit mono; thêm một chút lặng ở đầu để loa không "nuốt" chữ đầu."""
    lead = sample_rate * lead_ms // 1000
    pcm = bytearray(lead * 2)
    pcm += struct.pack(f"<{len(samples)}h", *(max(-32768, min(32767, round(v * 32767))) for v in samples))
    header = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(pcm), b"WAVE", b"fmt ", 16, 1, 1,
                         sample_rate, sample_rate * 2, 2, 16, b"data", len(pcm))
    return header + bytes(pcm)


_gen_lock = threading.Lock()  # bộ tạo giọng: mỗi lúc một câu
_inflight: dict[tuple, threading.Event] = {}  # câu đang được tạo → yêu cầu trùng chờ, không tạo lại


def synth_wav(text: str, speed: float = 1.0, pitch: float = 1.0) -> bytes:
    from . import timing

    key = (text, round(speed, 2), round(pitch, 2))
    for _ in range(3):
        with _lock:
            hit = _cache.get(key)
            if hit is not None:
                _cache.move_to_end(key)
                timing.record("tts-hit", 0)
                return hit
            ev = _inflight.get(key)
            if ev is None:
                ev = threading.Event()
                _inflight[key] = ev
                break  # mình là người tạo câu này
        # câu đang được tạo sẵn (prefetch) → chờ xong rồi lấy, khỏi tạo lại
        t0 = time.perf_counter()
        ev.wait(timeout=20)
        timing.record("tts-wait", time.perf_counter() - t0)
    else:
        raise RuntimeError("tts: chờ quá lâu")
    try:
        with _gen_lock:
            audio = _get_engine().generate(text, sid=0, speed=speed / pitch)
        wav = wav_bytes(resample(audio.samples, pitch), audio.sample_rate)
        with _lock:
            _cache[key] = wav
            while len(_cache) > _CACHE_MAX:
                _cache.popitem(last=False)
        return wav
    finally:
        with _lock:
            _inflight.pop(key, None)
        ev.set()


# ------------------------------------------------------------------ tạo sẵn giọng đọc (prefetch)
# App đọc lời Einstein theo: _clean (bỏ emoji) → normalizeVietnamese → splitSentences (lib/core/*.dart), mỗi câu
# xin /v1/tts với (speed, pitch) gửi trong header x-voice. Máy chủ làm Y HỆT ngay khi có câu trả lời,
# tạo sẵn WAV vào bộ nhớ đệm → yêu cầu /v1/tts của app tới sau ~0,2 s là có ngay (đỡ ~1 s mỗi lượt).
import re as _re
from contextvars import ContextVar

voice_ctx: ContextVar[tuple[float, float] | None] = ContextVar("cu_voice", default=None)

_EMOJI = _re.compile("[\U0001F300-\U0001FAFF☀-➿️‍]")
_UNITS = {"cm²": "xăng-ti-mét vuông", "m²": "mét vuông", "km": "ki-lô-mét", "cm": "xăng-ti-mét",
          "mm": "mi-li-mét", "dm": "đề-xi-mét", "kg": "ki-lô-gam", "g": "gam", "m": "mét", "l": "lít",
          "ml": "mi-li-lít", "đ": "đồng"}


def clean_text(text: str) -> str:
    return _EMOJI.sub("", text).strip()


def normalize_vietnamese(s: str) -> str:
    """Bản Python của normalizeVietnamese (app/lib/core/neural_tts.dart) – phải giữ GIỐNG HỆT."""
    s = s.replace("Albert", "An bớt").replace("Einstein", "Anh xờ tanh")
    s = _re.sub(r"[*_#`]{2,}|[*#`]", " ", s)
    for _ in range(3):
        s = _re.sub(r"([0-9])\.([0-9]{3})(?![0-9])", r"\1\2", s)
    s = _re.sub(r"([0-9]),([0-9])", r"\1 phẩy \2", s)
    s = _re.sub(r"([0-9])\s*/\s*([0-9])", r"\1 phần \2", s)
    s = _re.sub(r"([0-9]|\?)\s*[x×✕*]\s*(?=[0-9]|\?)", r"\1 nhân ", s)
    s = _re.sub(r"([0-9]|\?)\s+:\s+(?=[0-9]|\?)", r"\1 chia ", s)
    s = _re.sub(r"([0-9]|\?)\s*÷\s*(?=[0-9]|\?)", r"\1 chia ", s)
    minus = r"([0-9]|\?)\s*[-–−]\s*(?=[0-9]|\?)" if "=" in s else r"([0-9]|\?)\s+[-–−]\s+(?=[0-9]|\?)"
    s = _re.sub(minus, r"\1 trừ ", s)
    s = s.replace("+", " cộng ")
    s = _re.sub(r"\s*=\s*", " bằng ", s)
    s = _re.sub(r"\s*≤\s*", " bé hơn hoặc bằng ", s)
    s = _re.sub(r"\s*≥\s*", " lớn hơn hoặc bằng ", s)
    s = _re.sub(r"\s*<\s*", " bé hơn ", s)
    s = _re.sub(r"\s*>\s*", " lớn hơn ", s)
    s = s.replace("%", " phần trăm")
    s = _re.sub(r"([0-9])\s*(cm²|m²|km|cm|mm|dm|kg|ml|g|m|l|đ)(?![^\W_])", lambda m: f"{m.group(1)} {_UNITS[m.group(2)]}", s)
    s = s.replace("?", "? ").replace("…", ". ")
    s = _re.sub(r"[“”\"()\[\]{}]", " ", s)
    return _re.sub(r"[ \t]+", " ", s).strip()


def split_sentences(text: str) -> list[str]:
    """Bản Python của splitSentences (app/lib/core/neural_tts.dart)."""
    parts: list[str] = []
    buf: list[str] = []

    def flush() -> None:
        t = "".join(buf).strip()
        if t:
            parts.append(t)
        buf.clear()

    for i, ch in enumerate(text):
        buf.append(ch)
        nxt = text[i + 1] if i + 1 < len(text) else " "
        at_break = nxt.strip() == ""
        n = len("".join(buf).strip())
        if ch in ".!?…;\n" and at_break and n > 12:
            flush()
        elif ch == "," and at_break and n > 45:
            flush()
    flush()
    return [p for p in parts if _re.search(r"[^\W_]", p)]


def speech_parts(say: str) -> list[str]:
    return split_sentences(normalize_vietnamese(clean_text(say)))


_prefetched = 0


def cache_size() -> int:
    return len(_cache)


def prefetch_count() -> int:
    return _prefetched


def prefetch(say: str, max_parts: int = 2) -> None:
    """Tạo sẵn giọng cho 1–2 câu đầu (chạy nền). Chỉ khi app có gửi x-voice và máy chủ có giọng."""
    voice = voice_ctx.get()
    if not voice or not say or _failed or model_dir() is None:
        return
    parts = speech_parts(say)[:max_parts]
    if not parts:
        return
    speed, pitch = voice

    def run() -> None:
        global _prefetched
        _prefetched += 1
        for p in parts:
            try:
                synth_wav(p, speed, pitch)
            except Exception as e:  # noqa: BLE001
                log.debug("prefetch lỗi: %s", e)
                return

    threading.Thread(target=run, daemon=True).start()
