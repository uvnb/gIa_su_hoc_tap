"""Bản Python của chuẩn hóa / tách câu phải GIỐNG HỆT app (app/test/neural_tts_test.dart)."""
from pathlib import Path

from app import tts


def test_chuan_hoa_giong_app():
    cases = {
        "15 + 6 = 21": "15 cộng 6 bằng 21", "15 - 6 = ?": "15 trừ 6 bằng ?", "15-6=9": "15 trừ 6 bằng 9",
        "5 × 3": "5 nhân 3", "5 x 3": "5 nhân 3", "12 : 3 = 4": "12 chia 3 bằng 4",
        "3/4 cái bánh": "3 phần 4 cái bánh", "1,5 kg": "1 phẩy 5 ki-lô-gam", "1.000.000 đ": "1000000 đồng",
        "8 > 5": "8 lớn hơn 5", "dài 12 cm": "dài 12 xăng-ti-mét", "50%": "50 phần trăm",
        "Câu 1: Mẹ có 5 quả cam": "Câu 1: Mẹ có 5 quả cam", "lúc 10:30": "lúc 10:30", "lớp 2-3 tuổi": "lớp 2-3 tuổi",
        "5 mét": "5 mét", "**Giỏi lắm!**": "Giỏi lắm!",
        "Einstein nghe đây!": "Anh xờ tanh nghe đây!",
        "Chào mừng đến Albert Einstein.": "Chào mừng đến An bớt Anh xờ tanh.",
    }
    for src, want in cases.items():
        assert tts.normalize_vietnamese(src) == want, src


def test_tach_cau_giong_app():
    assert tts.split_sentences("Chào bạn nhỏ! Tớ là Einstein Tò Mò. Hôm nay mình cùng học nhé.") == [
        "Chào bạn nhỏ!", "Tớ là Einstein Tò Mò.", "Hôm nay mình cùng học nhé."]
    assert tts.split_sentences("Giỏi quá!") == ["Giỏi quá!"]
    assert tts.split_sentences("  ...  ") == []
    assert tts.split_sentences("Số 1.5 nhé, rồi bạn nghĩ tiếp.") == ["Số 1.5 nhé, rồi bạn nghĩ tiếp."]


def test_bo_emoji_va_khong_tao_khi_thieu_giong(monkeypatch):
    assert tts.speech_parts("Bạn tự tìm ra rồi! 🎉 Bạn kể Einstein nghe vì sao nhé?") == [
        "Bạn tự tìm ra rồi!", "Bạn kể Anh xờ tanh nghe vì sao nhé?"]
    called = []
    monkeypatch.setattr(tts, "synth_wav", lambda *a: called.append(a))
    tts.prefetch("Xin chào bạn nhỏ.")  # không có x-voice → không làm gì
    assert called == []


def test_cau_dang_tao_thi_cho_khong_tao_lai(monkeypatch):
    import threading
    import time as _t

    calls = []

    class FakeEngine:
        def generate(self, text, sid=0, speed=1.0):
            calls.append(text)
            _t.sleep(0.3)

            class A:
                samples = [0.0] * 100
                sample_rate = 22050
            return A()

    monkeypatch.setattr(tts, "_get_engine", lambda kind="f": FakeEngine())
    tts._cache.clear()
    out = []
    th = [threading.Thread(target=lambda: out.append(tts.synth_wav("Câu thử.", 0.9, 1.1))) for _ in range(3)]
    for t in th:
        t.start()
    for t in th:
        t.join()
    assert len(calls) == 1 and len(out) == 3 and out[0] == out[1] == out[2]


def test_ma_giong_nam_nu(monkeypatch):
    """"m45" = giọng nam vivos người đọc 45; máy chủ chưa có giọng nam / mã sai → giọng nữ."""
    real = tts.model_dir
    monkeypatch.setattr(tts, "model_dir", lambda kind="f": None if kind == "m" else real("f"))
    assert tts.parse_voice_id("m45") == ("f", 0)
    monkeypatch.setattr(tts, "model_dir", lambda kind="f": Path("."))
    assert tts.parse_voice_id("m45") == ("m", 45)
    assert tts.parse_voice_id("m99") == ("f", 0)
    assert tts.parse_voice_id("x") == ("f", 0)
    assert tts.parse_voice_id(None) == ("f", 0)


def test_giong_khac_nhau_khong_dung_chung_bo_dem(monkeypatch):
    used = []

    class FakeEngine:
        def __init__(self, kind):
            self.kind = kind

        def generate(self, text, sid=0, speed=1.0):
            used.append((self.kind, sid))

            class A:
                samples = [0.1 if self.kind == "m" else 0.0] * 100
                sample_rate = 16000 if self.kind == "m" else 22050
            return A()

    monkeypatch.setattr(tts, "model_dir", lambda kind="f": Path("."))
    monkeypatch.setattr(tts, "_get_engine", lambda kind="f": FakeEngine(kind))
    tts._cache.clear()
    a = tts.synth_wav("Câu giống nhau.", 1.0, 1.0, "f")
    b = tts.synth_wav("Câu giống nhau.", 1.0, 1.0, "m45")
    c = tts.synth_wav("Câu giống nhau.", 1.0, 1.0, "m45")
    assert used == [("f", 0), ("m", 45)] and a != b and b == c


def test_gui_kem_tieng_cau_dau(monkeypatch):
    """Có x-voice → câu trả lời kèm tiếng câu đầu (base64 WAV) đúng câu app sẽ đọc; câu sau tạo nền."""
    import base64

    made = []

    class FakeEngine:
        def generate(self, text, sid=0, speed=1.0):
            made.append(text)

            class A:
                samples = [0.1] * 160
                sample_rate = 16000
            return A()

    monkeypatch.setattr(tts, "model_dir", lambda kind="f": Path("."))
    monkeypatch.setattr(tts, "_get_engine", lambda kind="f": FakeEngine())
    tts._cache.clear()
    say = "Bạn giỏi quá! 🎉 Bạn kể Einstein nghe vì sao nhé?"
    assert tts.inline_first(say) == {}  # app cũ (không gửi x-voice) → không kèm
    tok = tts.voice_ctx.set((1.0, 1.0, "m45"))
    try:
        v = tts.inline_first(say)
    finally:
        tts.voice_ctx.reset(tok)
    assert v["audio_text"] == "Bạn giỏi quá!" == tts.speech_parts(say)[0]
    wav = base64.b64decode(v["audio"])
    assert wav[:4] == b"RIFF" and "Bạn giỏi quá!" in made
