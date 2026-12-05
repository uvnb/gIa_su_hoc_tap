"""Giọng Einstein tự nhiên tạo trên máy chủ: mô hình mã nguồn mở Piper "vi_VN-vais1000-medium" (MIT,
dữ liệu VAIS-1000 CC BY 4.0) chạy bằng sherpa-onnx (Apache-2.0).

Máy tính bảng của bé (chip Cortex-A53) tạo giọng này quá chậm (1 giây giọng mất ~3 giây), còn máy chủ chỉ
mất ~0,1 giây – nên app xin máy chủ đọc từng câu rồi lưu lại file WAV; mất mạng thì app tự tạo trên máy.

Mô hình (64 MB) không nằm trong git: khi triển khai, scripts/deploy_vercel.py chép từ app/assets/tts/vi
(tải bằng app/tool/fetch_tts_model.py) vào app/tts_model/.

GIỌNG NAM: Piper "vi_VN-vivos-x_low" (65 người đọc, dữ liệu VIVOS – CC BY-NC-SA 4.0) → vi_male.onnx +
tokens_male.txt cùng thư mục (dùng chung espeak-ng-data). Mã giọng: "f" = nữ (vais1000), "m<số>" = nam vivos
người đọc số <số> (đo cao độ: 45 ≈ 128 Hz trầm, 51 ≈ 136 Hz ấm, 25 ≈ 143 Hz trẻ).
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
    _HERE.parent / "tts_male",  # giọng nam khi chạy trên máy tính (scripts/deploy_vercel.py tự tải)
]

_lock = threading.Lock()
_engines: dict[str, object] = {}  # "f" (nữ) | "m" (nam) → bộ tạo giọng
_failed_kinds: set[str] = set()
_failed = False  # giọng nữ (mặc định) hỏng → coi như máy chủ không có giọng tự nhiên
_FILES = {"f": ("vi.onnx", "tokens.txt"), "m": ("vi_male.onnx", "tokens_male.txt")}
DEFAULT_VOICE = "m45"
_cache: OrderedDict[tuple, bytes] = OrderedDict()
_CACHE_MAX = 300


def model_dir(kind: str = "f") -> Path | None:
    onnx, tokens = _FILES[kind]
    extra = [Path(os.environ["TTS_MALE_DIR"])] if os.environ.get("TTS_MALE_DIR") else []
    for d in _CANDIDATES + extra:
        if d is not None and (d / onnx).exists() and (d / tokens).exists():
            return d
    return None


def parse_voice_id(v: str | None) -> tuple[str, int]:
    """Mã giọng → (loại mô hình, số người đọc). Sai mã / máy chủ chưa có giọng nam → giọng nữ."""
    v = (v or "f").strip()
    if (len(v) >= 2 and v[0] == "m" and v[1:].isdigit() and int(v[1:]) < 65
            and "m" not in _failed_kinds and model_dir("m") is not None):
        return "m", int(v[1:])
    return "f", 0


# ------------------------------------------------------------------ GIỌNG CHUẨN (OpenAI gpt-4o-mini-tts)
# Mã giọng "o<tên>" (vd "oash"). Đo 05/12/2026: cho máy chép lại lời → lỗi chữ ash 1,2% (Piper nam 9,8%, nữ 9,1%),
# tạo 1 câu ~1,7 giây. Dặn đọc tiếng Việt chuẩn miền Bắc như thầy giáo. Lỗi/hết hạn mức → giọng Piper (không
# cất vào bộ đệm của giọng chuẩn; app nhận ra nhờ tần số mẫu khác 24 kHz nên cũng không lưu).
# Dự phòng là giọng NỮ vais1000 (CC BY 4.0, dùng thương mại được) – giọng nam vivos chỉ cho phi thương mại.
OPENAI_VOICES = ("ash", "cedar", "verse", "echo", "onyx", "ballad")
OPENAI_RATE = 24000  # response_format="pcm": 24 kHz, 16-bit, mono
_OPENAI_INSTR = ("Giọng nam, nói tiếng Việt chuẩn miền Bắc (giọng Hà Nội), phát âm rõ ràng, đúng dấu thanh, "
                 "ấm áp, thân thiện như một thầy giáo tiểu học đang kèm học sinh.")
_oa_client = None


def openai_voice(voice: str | None) -> str | None:
    """Tên giọng OpenAI nếu [voice] là giọng chuẩn và máy chủ có khóa OpenAI; ngược lại None."""
    v = (voice or "").strip()
    if len(v) > 1 and v[0] == "o" and v[1:] in OPENAI_VOICES and os.getenv("OPENAI_API_KEY"):
        return v[1:]
    return None


def can_speak(voice: str | None) -> bool:
    """Máy chủ đọc được giọng này không (giọng chuẩn cần khóa OpenAI; giọng Piper cần mô hình)."""
    return openai_voice(voice) is not None or available()


def _openai_pcm(text: str, name: str, speed: float) -> bytes:
    global _oa_client
    if _oa_client is None:
        from openai import OpenAI

        _oa_client = OpenAI(timeout=8.0, max_retries=1)
    instr = _OPENAI_INSTR
    if speed < 0.97:
        instr += " Nói chậm rãi hơn bình thường một chút."
    elif speed > 1.05:
        instr += " Nói nhanh hơn bình thường một chút."
    r = _oa_client.audio.speech.create(model=os.getenv("OPENAI_TTS_MODEL", "gpt-4o-mini-tts"), voice=name,
                                       input=text, instructions=instr, response_format="pcm")
    return r.read()


def pcm_wav(pcm: bytes, sample_rate: int, lead_ms: int = 60) -> bytes:
    """Bọc PCM 16-bit mono thành WAV (kèm chút lặng ở đầu như [wav_bytes])."""
    data = bytes(sample_rate * lead_ms // 1000 * 2) + pcm[: len(pcm) // 2 * 2]
    header = struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE", b"fmt ", 16, 1, 1,
                         sample_rate, sample_rate * 2, 2, 16, b"data", len(data))
    return header + data


def _synth_openai(text: str, speed: float, pitch: float, vid: str, name: str) -> tuple[bytes, bool]:
    """→ (WAV, True) giọng chuẩn; lỗi → (WAV giọng Piper nữ, False)."""
    from . import timing

    key = (text, round(speed, 2), round(pitch, 2), vid)
    for _ in range(3):
        with _lock:
            hit = _cache.get(key)
            if hit is not None:
                _cache.move_to_end(key)
                timing.record("tts-hit", 0)
                return hit, True
            ev = _inflight.get(key)
            if ev is None:
                ev = threading.Event()
                _inflight[key] = ev
                break
        t0 = time.perf_counter()
        ev.wait(timeout=20)
        timing.record("tts-wait", time.perf_counter() - t0)
    else:
        raise RuntimeError("tts: chờ quá lâu")
    try:
        try:
            with timing.span("tts-openai", name):
                wav = pcm_wav(_openai_pcm(text, name, speed), OPENAI_RATE)
        except Exception as e:  # noqa: BLE001 – mạng / hạn mức / khóa: bé vẫn phải nghe được
            log.warning("giọng chuẩn lỗi (%s) → giọng dự phòng", e)
            return synth_wav(text, speed, 1.0, "f"), False
        with _lock:
            _cache[key] = wav
            while len(_cache) > _CACHE_MAX:
                _cache.popitem(last=False)
        return wav, True
    finally:
        with _lock:
            _inflight.pop(key, None)
        ev.set()


def synth_wav_ex(text: str, speed: float = 1.0, pitch: float = 1.0, voice: str | None = "f",
                 background: bool = False) -> tuple[bytes, bool]:
    """Như [synth_wav] nhưng cho biết có đúng giọng được xin không (False = giọng dự phòng)."""
    name = openai_voice(voice)
    if name:
        return _synth_openai(text, speed, pitch, f"o{name}", name)
    return synth_wav(text, speed, pitch, voice, background), True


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
    return {"model": d is not None, "male": model_dir("m") is not None, "lib": lib, "cpus": _cpus(),
            "threads": _threads(),
            "loaded": sorted(_engines), "failed": _failed or sorted(_failed_kinds)}


_warming = False


def warm_async() -> None:
    """Nạp sẵn mô hình giọng ở nền (gọi từ /v1/ping) để câu đầu tiên Einstein nói không phải chờ nạp.
    Nạp giọng app đang dùng trước (theo x-voice), rồi giọng còn lại."""
    global _warming
    if _warming or _failed or model_dir() is None:
        return
    ctx = voice_ctx.get()
    first = parse_voice_id(ctx[2] if ctx else DEFAULT_VOICE)[0]
    kinds = [k for k in dict.fromkeys([first, "f", "m"]) if k not in _engines and model_dir(k) is not None]
    if not kinds:
        return
    _warming = True

    def run():
        global _warming
        try:
            for k in kinds:
                with _gen_lock:
                    _get_engine(k)
        except Exception as e:  # noqa: BLE001
            log.warning("Nạp sẵn giọng lỗi: %s", e)
        finally:
            _warming = False

    threading.Thread(target=run, daemon=True).start()


def _get_engine(kind: str = "f"):
    global _failed
    eng = _engines.get(kind)
    if eng is not None:
        return eng
    d = model_dir(kind)
    if d is None:
        raise RuntimeError("chưa có mô hình giọng")
    onnx, tokens = _FILES[kind]
    espeak = d / "espeak-ng-data"
    if not espeak.is_dir() and model_dir("f") is not None:
        espeak = model_dir("f") / "espeak-ng-data"  # giọng nam dùng chung dữ liệu phát âm
    try:
        sherpa_onnx = _sherpa()
        cfg = sherpa_onnx.OfflineTtsConfig(
            model=sherpa_onnx.OfflineTtsModelConfig(
                vits=sherpa_onnx.OfflineTtsVitsModelConfig(
                    model=str(d / onnx),
                    lexicon="",
                    tokens=str(d / tokens),
                    data_dir=str(espeak),
                    noise_scale=0.6,
                    noise_scale_w=0.75,
                ),
                num_threads=_threads(),
                provider="cpu",
            ),
            max_num_sentences=1,
        )
        eng = sherpa_onnx.OfflineTts(cfg)
        _engines[kind] = eng
        log.info("Đã nạp giọng Piper %s từ %s", onnx, d)
        return eng
    except Exception:
        if kind == "f":
            _failed = True
        _failed_kinds.add(kind)
        raise


def _cpus() -> int:
    """Số CPU thật được dùng (Vercel: os.cpu_count() báo số lõi của máy chủ lớn, không phải phần được cấp)."""
    try:
        return len(os.sched_getaffinity(0))
    except (AttributeError, OSError):
        return os.cpu_count() or 1


def _threads() -> int:
    # Giọng nhỏ (vivos x_low / vais1000) chạy nhanh nhất với 1–2 luồng; nhiều luồng hơn số CPU được cấp → chậm đi.
    return int(os.getenv("TTS_THREADS", "0")) or max(1, min(2, _cpus()))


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


_urgent = 0  # số câu "đọc ngay" (bé đang chờ) đang xếp hàng → câu tạo nền nhường


def synth_wav(text: str, speed: float = 1.0, pitch: float = 1.0, voice: str | None = "f",
              background: bool = False) -> bytes:
    """[background]=True (tạo sẵn ở nền): nhường các câu bé đang chờ nghe."""
    from . import timing

    if openai_voice(voice):
        return synth_wav_ex(text, speed, pitch, voice, background)[0]
    kind, sid = parse_voice_id(voice)
    key = (text, round(speed, 2), round(pitch, 2), "f" if kind == "f" else f"m{sid}")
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
        global _urgent
        if background:
            deadline = time.perf_counter() + 5
            while _urgent > 0 and time.perf_counter() < deadline:
                time.sleep(0.02)
        else:
            with _lock:
                _urgent += 1
        try:
            with _gen_lock:
                audio = _get_engine(kind).generate(text, sid=sid, speed=speed / pitch)
        finally:
            if not background:
                with _lock:
                    _urgent -= 1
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

voice_ctx: ContextVar[tuple[float, float, str] | None] = ContextVar("cu_voice", default=None)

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


_INLINE_POOL = None


def inline_first(say: str, timeout: float = 3.0) -> dict:
    """Tạo NGAY tiếng câu đầu để gửi KÈM câu trả lời ({"audio": base64 WAV, "audio_text": câu}).

    Trước đây app nhận chữ rồi mới xin /v1/tts; Vercel hay đưa yêu cầu đó tới máy chủ con khác (chưa có tiếng
    tạo sẵn, có khi chưa nạp giọng) → bé chờ tiếng 3–5 giây. Gửi kèm thì nhận chữ là có tiếng ngay.
    Câu thứ hai vẫn tạo sẵn ở nền. Không có x-voice / lỗi / quá [timeout] → {} (app tự xin như cũ)."""
    global _INLINE_POOL
    voice = voice_ctx.get()
    if not voice or not say or not _speaks(voice[2]):
        return {}
    parts = speech_parts(say)
    if not parts:
        return {}
    speed, pitch, vid = voice
    if _INLINE_POOL is None:
        from concurrent.futures import ThreadPoolExecutor

        _INLINE_POOL = ThreadPoolExecutor(max_workers=4, thread_name_prefix="tts-inline")
    import base64
    import contextvars

    fut = _INLINE_POOL.submit(contextvars.copy_context().run, synth_wav_ex, parts[0], speed, pitch, vid)
    prefetch(say, skip=1, max_parts=6)  # các câu còn lại: tạo nền (nhường câu bé đang chờ)
    try:
        # giọng chuẩn (OpenAI) mất ~1,5 giây/câu → chờ lâu hơn một chút
        wav, primary = fut.result(timeout=timeout + (1.5 if openai_voice(vid) else 0))
    except Exception as e:  # noqa: BLE001 – chậm/lỗi: app tự xin sau (câu này vẫn đang tạo → vào bộ đệm)
        log.info("inline tts bỏ qua: %s", e)
        return {}
    if not primary:  # giọng dự phòng: không gửi kèm (app sẽ lưu nhầm vào chỗ của giọng chuẩn)
        return {}
    return {"audio": base64.b64encode(wav).decode("ascii"), "audio_text": parts[0]}


def _speaks(vid: str) -> bool:
    return openai_voice(vid) is not None or (not _failed and model_dir() is not None)


def prefetch(say: str, max_parts: int = 2, skip: int = 0) -> None:
    """Tạo sẵn giọng cho 1–2 câu đầu (chạy nền). Chỉ khi app có gửi x-voice và máy chủ có giọng."""
    voice = voice_ctx.get()
    if not voice or not say or not _speaks(voice[2]):
        return
    parts = speech_parts(say)[skip:max_parts]
    if not parts:
        return
    speed, pitch, vid = voice

    def run() -> None:
        global _prefetched
        _prefetched += 1
        for p in parts:
            try:
                synth_wav(p, speed, pitch, vid, background=True)
            except Exception as e:  # noqa: BLE001
                log.debug("prefetch lỗi: %s", e)
                return

    threading.Thread(target=run, daemon=True).start()
