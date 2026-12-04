"""🎤 /v1/stt: chép lời bé nói (khi máy tính bảng không có dịch vụ nhận giọng nói)."""
from fastapi.testclient import TestClient

from app import speech
from app.config import settings
from app.main import app


def _hdr():
    return {"x-app-secret": settings.app_shared_secret.split(",")[0].strip()}


def test_stt_chep_loi_va_khong_luu(monkeypatch):
    got = []
    monkeypatch.setattr(speech, "available", lambda: True)
    monkeypatch.setattr(speech, "transcribe",
                        lambda data, fn, lang: got.append((len(data), fn, lang)) or "con nghĩ là 84")
    c = TestClient(app)
    r = c.post("/v1/stt", files={"audio": ("s.wav", bytes(32000), "audio/wav")}, data={"lang": "vi"}, headers=_hdr())
    assert r.status_code == 200 and r.json() == {"text": "con nghĩ là 84"}
    assert got == [(32000, "s.wav", "vi")]


def test_stt_qua_ngan_tra_rong_va_can_secret(monkeypatch):
    monkeypatch.setattr(speech, "available", lambda: True)
    c = TestClient(app)
    r = c.post("/v1/stt", files={"audio": ("s.wav", bytes(100), "audio/wav")}, headers=_hdr())  # < 600 byte
    assert r.json() == {"text": ""}
    assert c.post("/v1/stt", files={"audio": ("s.wav", bytes(9000), "audio/wav")}).status_code in (401, 403, 422)


def test_stt_loi_ai_tra_503(monkeypatch):
    monkeypatch.setattr(speech, "available", lambda: True)

    def boom(*a):
        raise RuntimeError("x")

    monkeypatch.setattr(speech, "transcribe", boom)
    r = TestClient(app).post("/v1/stt", files={"audio": ("s.wav", bytes(9000), "audio/wav")}, headers=_hdr())
    assert r.status_code == 503
