"""Giọng Einstein tự nhiên trên máy chủ (/v1/tts)."""
import struct

from fastapi.testclient import TestClient

from app import tts
from app.main import app
from app.config import settings


def _hdr():
    return {"x-app-secret": settings.app_shared_secret.split(",")[0].strip()}


def test_wav_header_and_length():
    wav = tts.wav_bytes([0.0, 0.5, -0.5, 1.0, -1.0], 22050, lead_ms=0)
    assert wav[:4] == b"RIFF" and wav[8:12] == b"WAVE" and wav[36:40] == b"data"
    assert struct.unpack("<I", wav[40:44])[0] == 10
    assert struct.unpack("<5h", wav[44:])[3] == 32767


def test_resample_shortens_and_raises_pitch():
    s = [float(i % 10) for i in range(1000)]
    assert len(tts.resample(s, 1.1)) == int(1000 / 1.1)
    assert tts.resample(s, 1.0) == s


def test_endpoint_requires_secret_and_validates():
    c = TestClient(app)
    assert c.post("/v1/tts", json={"text": "xin chào"}).status_code in (401, 403)
    assert c.post("/v1/tts", json={"text": ""}, headers=_hdr()).status_code == 422
    assert c.post("/v1/tts", json={"text": "a", "speed": 9}, headers=_hdr()).status_code == 422


def test_endpoint_returns_wav_or_503(monkeypatch):
    c = TestClient(app)
    monkeypatch.setattr(tts, "available", lambda: True)
    got = []
    monkeypatch.setattr(tts, "synth_wav",
                        lambda text, speed, pitch, voice: got.append(voice) or tts.wav_bytes([0.1] * 100, 22050))
    r = c.post("/v1/tts", json={"text": "Xin chào bạn nhỏ.", "speed": 0.9, "pitch": 1.1}, headers=_hdr())
    assert r.status_code == 200 and r.headers["content-type"] == "audio/wav" and r.content[:4] == b"RIFF"
    r = c.post("/v1/tts", json={"text": "Xin chào.", "voice": "m45"}, headers=_hdr())
    assert r.status_code == 200 and got == ["f", "m45"]  # app cũ không gửi giọng → giọng nữ
    assert c.post("/v1/tts", json={"text": "Xin chào.", "voice": "../x"}, headers=_hdr()).status_code == 422
    monkeypatch.setattr(tts, "available", lambda: False)
    assert c.post("/v1/tts", json={"text": "Xin chào."}, headers=_hdr()).status_code == 503


def test_server_timing_header_is_ascii():
    from app import timing
    h = timing.header([("ai-tutor", 1.5, "gemini-3.1-flash-lite"), ("hedge", 2.5, "chậm → gọi dự phòng")], 3.0)
    h.encode("latin-1")  # không được ném lỗi
    assert "ai-tutor;dur=1500" in h and "total;dur=3000" in h


def test_giong_chuan_openai_dung_dinh_dang_va_bo_dem(monkeypatch):
    monkeypatch.setenv("OPENAI_API_KEY", "sk-test")
    calls = []
    monkeypatch.setattr(tts, "_openai_pcm", lambda text, name, speed: calls.append((text, name, speed)) or b"\x01\x00" * 2400)
    assert tts.openai_voice("oash") == "ash" and tts.openai_voice("oxyz") is None and tts.openai_voice("m45") is None
    wav, ok = tts.synth_wav_ex("Chào em, thầy là Einstein.", 0.91, 1.0, "oash")
    assert ok and wav[:4] == b"RIFF" and struct.unpack("<I", wav[24:28])[0] == 24000
    assert struct.unpack("<I", wav[40:44])[0] == 4800 + 24000 * 60 // 1000 * 2  # 0,1 s âm thanh + 60 ms lặng đầu
    assert tts.synth_wav("Chào em, thầy là Einstein.", 0.91, 1.0, "oash") == wav and len(calls) == 1  # lần 2: bộ đệm


def test_giong_chuan_loi_thi_dung_giong_du_phong_khong_luu(monkeypatch):
    monkeypatch.setenv("OPENAI_API_KEY", "sk-test")

    def boom(*a):
        raise RuntimeError("hết hạn mức")

    monkeypatch.setattr(tts, "_openai_pcm", boom)
    piper = []
    real = tts.synth_wav

    def fake_synth(text, speed=1.0, pitch=1.0, voice="f", background=False):
        if voice == "m45":
            piper.append(text)
            return tts.wav_bytes([0.1] * 50, 16000)
        return real(text, speed, pitch, voice, background)

    monkeypatch.setattr(tts, "synth_wav", fake_synth)
    wav, ok = tts.synth_wav_ex("Câu thử dự phòng.", 1.0, 1.0, "ocedar")
    assert not ok and piper == ["Câu thử dự phòng."] and struct.unpack("<I", wav[24:28])[0] == 16000
    assert ("Câu thử dự phòng.", 1.0, 1.0, "ocedar") not in tts._cache  # không lưu nhầm


def test_endpoint_nhan_ma_giong_chuan(monkeypatch):
    c = TestClient(app)
    monkeypatch.setenv("OPENAI_API_KEY", "sk-test")
    monkeypatch.setattr(tts, "available", lambda: False)  # không có Piper vẫn đọc được giọng chuẩn
    monkeypatch.setattr(tts, "synth_wav", lambda text, speed, pitch, voice: tts.pcm_wav(b"\x00\x00" * 10, 24000))
    assert c.post("/v1/tts", json={"text": "Chào em.", "voice": "oash"}, headers=_hdr()).status_code == 200
    assert c.post("/v1/tts", json={"text": "Chào em.", "voice": "m45"}, headers=_hdr()).status_code == 503
