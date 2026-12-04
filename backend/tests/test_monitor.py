"""📡 Theo dõi từ xa: nhận tình trạng máy + trang theo dõi có mã."""
from fastapi.testclient import TestClient

from app import monitor, store
from app.config import settings
from app.main import app


def _hdr():
    return {"x-app-secret": settings.app_shared_secret.split(",")[0].strip()}


def test_nhip_tim_va_trang_theo_doi(monkeypatch, tmp_path):
    monkeypatch.setattr(settings, "db_path", str(tmp_path / "t.sqlite3"))  # không ghi vào CSDL thật
    store.reset_for_tests()
    monkeypatch.setattr(monitor, "latest_build", lambda: 60)
    c = TestClient(app)
    hb = {"device_id": "dev-abc-123", "build": 55, "battery": 76, "charging": True, "pinned": True,
          "screen": "/physics/phet", "perf": {"server": 1880, "voice": 95, "stt": 1600},
          "errors": ["Lỗi thử <script>"]}
    assert c.post("/v1/telemetry/heartbeat", json=hb).status_code in (401, 403)  # cần app secret
    assert c.post("/v1/telemetry/heartbeat", json=hb, headers=_hdr()).json() == {"ok": True}
    assert c.post("/v1/telemetry/heartbeat", json=dict(hb, errors=["Lỗi 2"]), headers=_hdr()).status_code == 200
    assert c.get("/monitor").status_code == 404 and c.get("/monitor?k=sai").status_code == 404
    page = c.get(f"/monitor?k={monitor.monitor_key()}").text
    assert "Đang dùng" in page and "Mô phỏng PhET" in page and "76%" in page and "có bản mới #60" in page
    assert "Lỗi 2" in page and "&lt;script&gt;" in page and "<script>" not in page  # chống chèn mã
    d = c.get(f"/monitor.json?k={monitor.monitor_key()}").json()[0]
    assert d["pinned"] and d["perf"]["server"] == 1880 and len(d["errors"]) == 2
