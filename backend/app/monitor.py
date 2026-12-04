"""📡 Theo dõi máy tính bảng từ xa (chỉ TÌNH TRẠNG MÁY – không có nội dung học / câu hỏi của bé).

App gửi /v1/telemetry/heartbeat mỗi phút khi đang mở (và một lần khi tắt màn hình). Bố mẹ xem trang
/monitor?k=<mã> trên điện thoại: máy đang dùng / tắt màn hình / mất tín hiệu, pin, phiên bản app (có bản mới?),
có đang khóa (ghim) không, đang ở trang nào, tốc độ Einstein trả lời, lỗi gần đây.

Mã trong đường link = HMAC của APP_SHARED_SECRET → không cần thêm khóa mới; đổi app secret thì link đổi theo.
"""
from __future__ import annotations

import datetime as dt
import hashlib
import hmac
import html
import json
import time
import urllib.request
from typing import Any

from pydantic import BaseModel, Field

from . import store
from .config import settings

VERSION_URL = "https://github.com/uvnb/gIa_su_hoc_tap/releases/download/latest-apk/version.json"
ONLINE_SECONDS = 150  # quá 2,5 phút không có tín hiệu = mất tín hiệu
VN = dt.timezone(dt.timedelta(hours=7))

SCREENS = {
    "/home": "Trang chủ", "/tutor": "Đang học với Einstein", "/ask": "Hỏi Einstein", "/capture": "Chụp bài",
    "/crop": "Cắt ảnh bài", "/friend": "Góc tâm sự", "/physics": "Đảo Vật lý", "/physics/lab": "Phòng thí nghiệm 3D",
    "/physics/phet": "Mô phỏng PhET", "/subjects": "Môn học", "/astronaut": "Hóa thân phi hành gia",
    "/english": "Đảo Tiếng Anh", "/english/topic": "Tiếng Anh – bài học", "/vietnam": "Việt Nam",
    "/mystery": "Hộp bí ẩn", "/practice": "Luyện tập", "/sleep": "Giờ nghỉ / hết giờ", "/break": "Nghỉ giải lao",
    "/wish": "Điều ước", "/games": "Trò chơi", "/parent": "Góc phụ huynh (nhập PIN)",
    "/parent/home": "Góc phụ huynh", "/onboarding": "Cài đặt ban đầu", "/profile": "Hồ sơ bé",
}


class Heartbeat(BaseModel):
    device_id: str = Field("", max_length=64)
    build: int = 0
    battery: int = -1
    charging: bool = False
    pinned: bool = False
    foreground: bool = True
    screen: str = Field("", max_length=80)
    uptime_s: int = 0
    update: str = Field("", max_length=80)
    perf: dict[str, float] = Field(default_factory=dict)
    errors: list[str] = Field(default_factory=list, max_length=20)


def save_heartbeat(hb: Heartbeat) -> None:
    now = time.time()
    old = store.status_get(hb.device_id) or {}
    errors = (old.get("errors") or []) + [{"t": now, "m": e[:300]} for e in hb.errors if e.strip()]
    data = hb.model_dump(exclude={"errors", "device_id"})
    data["perf"] = {k: round(float(v)) for k, v in list(hb.perf.items())[:10]}
    data.update(errors=errors[-30:], last_seen=now)
    store.status_put(hb.device_id, data)


def monitor_key() -> str:
    secret = settings.app_shared_secret.split(",")[0].strip()
    return hmac.new(secret.encode(), b"albert-einstein-monitor", hashlib.sha256).hexdigest()[:24]


def key_ok(k: str) -> bool:
    return bool(k) and hmac.compare_digest(k, monitor_key())


_latest: tuple[float, int] = (0.0, 0)


def latest_build() -> int:
    """Bản app mới nhất trên GitHub (đọc version.json, nhớ 5 phút)."""
    global _latest
    if time.time() - _latest[0] < 300:
        return _latest[1]
    try:
        with urllib.request.urlopen(VERSION_URL, timeout=5) as r:
            build = int(json.loads(r.read()).get("build", 0))
    except Exception:  # noqa: BLE001
        build = _latest[1]
    _latest = (time.time(), build)
    return build


def _ago(seconds: float) -> str:
    s = int(max(0, seconds))
    if s < 60:
        return f"{s} giây trước"
    if s < 3600:
        return f"{s // 60} phút trước"
    if s < 86400:
        return f"{s // 3600} giờ trước"
    return f"{s // 86400} ngày trước"


def _clock(t: float) -> str:
    return dt.datetime.fromtimestamp(t, VN).strftime("%H:%M %d/%m")


def devices_view() -> list[dict[str, Any]]:
    now, latest = time.time(), latest_build()
    out = []
    for d in store.status_all():
        seen = float(d.get("last_seen", 0))
        online = now - seen < ONLINE_SECONDS
        if online and d.get("foreground", True):
            state, color = "🟢 Đang dùng", "#1b9e5a"
        elif online or (now - seen < 3 * 3600 and not d.get("foreground", True)):
            state, color = "🌙 Màn hình tắt / app ở nền", "#7a6cc4"
        else:
            state, color = "⚫ Mất tín hiệu", "#8a8a8a"
        build = int(d.get("build", 0))
        perf = d.get("perf") or {}
        out.append({
            "id": d.get("device_id", "")[:8], "state": state, "color": color, "seen": _ago(now - seen),
            "seen_at": _clock(seen) if seen else "-", "build": build, "latest": latest,
            "outdated": latest > build > 0, "update": d.get("update", ""),
            "battery": d.get("battery", -1), "charging": d.get("charging", False), "pinned": d.get("pinned", False),
            "screen": SCREENS.get(d.get("screen", ""), d.get("screen", "") or "-"),
            "uptime": _ago(d.get("uptime_s", 0)).replace(" trước", ""),
            "perf": perf,
            "errors": [{"at": _clock(e.get("t", 0)), "m": e.get("m", "")} for e in reversed(d.get("errors") or [])][:10],
        })
    return out


def render_html() -> str:
    cards = []
    for d in devices_view():
        bat = "-" if d["battery"] < 0 else f'{d["battery"]}%' + (" ⚡ đang sạc" if d["charging"] else "")
        ver = f'#{d["build"]} ' + (f'<b style="color:#c25b00">⬆️ có bản mới #{d["latest"]}</b>' if d["outdated"]
                                  else "✅ mới nhất")
        p = d["perf"]

        def sec(k: str) -> str:
            return f"{p[k] / 1000:.1f} s" if k in p else "–"

        errors = "".join(f'<li><span class="t">{html.escape(e["at"])}</span> {html.escape(e["m"])}</li>'
                         for e in d["errors"]) or "<li>Không có lỗi 👍</li>"
        cards.append(f"""
<section class="card">
  <div class="state" style="color:{d['color']}">{html.escape(d['state'])}</div>
  <div class="muted">Tín hiệu lần cuối: {html.escape(d['seen'])} ({html.escape(d['seen_at'])}) · máy {html.escape(d['id'])}</div>
  <table>
    <tr><td>📱 Đang ở</td><td>{html.escape(d['screen'])}</td></tr>
    <tr><td>🔋 Pin</td><td>{html.escape(bat)}</td></tr>
    <tr><td>🔒 Khóa máy</td><td>{'Đang ghim ✅' if d['pinned'] else '<b style="color:#c25b00">Không ghim</b>'}</td></tr>
    <tr><td>📦 Phiên bản</td><td>{ver}{(' · ' + html.escape(d['update'])) if d['update'] else ''}</td></tr>
    <tr><td>⏱ Einstein trả lời</td><td>{sec('server')} (máy chủ) · tiếng bắt đầu {sec('voice')}</td></tr>
    <tr><td>🎤 Micro chép lời</td><td>{sec('stt')}</td></tr>
    <tr><td>⏳ App đã mở</td><td>{html.escape(d['uptime'])}</td></tr>
  </table>
  <h3>Lỗi gần đây</h3><ul class="err">{errors}</ul>
</section>""")
    body = "".join(cards) or '<section class="card">Chưa có máy nào gửi tín hiệu. Mở app trên máy tính bảng nhé.</section>'
    now = dt.datetime.now(VN).strftime("%H:%M:%S %d/%m/%Y")
    return f"""<!doctype html><html lang="vi"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="refresh" content="30">
<title>Theo dõi Albert Einstein</title>
<style>
:root{{--bg:#f4f6fb;--card:#fff;--ink:#1f2a44;--muted:#6b7487}}
@media (prefers-color-scheme: dark){{:root{{--bg:#0f1424;--card:#1a2138;--ink:#e8ecf6;--muted:#9aa3b8}}}}
body{{margin:0;padding:16px;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:var(--bg);color:var(--ink)}}
h1{{font-size:20px;margin:0 0 4px}} .muted{{color:var(--muted);font-size:13px}}
.card{{background:var(--card);border-radius:16px;padding:16px;margin:14px 0;box-shadow:0 2px 10px rgba(0,0,0,.06)}}
.state{{font-size:22px;font-weight:800}} table{{width:100%;border-collapse:collapse;margin-top:10px}}
td{{padding:7px 4px;border-bottom:1px solid rgba(127,127,127,.15);font-size:15px;vertical-align:top}}
td:first-child{{width:42%;color:var(--muted)}} h3{{font-size:15px;margin:14px 0 6px}}
.err{{margin:0;padding-left:18px;font-size:13px}} .err li{{margin:4px 0;word-break:break-word}} .t{{color:var(--muted)}}
</style></head><body>
<h1>🧑‍🔬 Albert Einstein – theo dõi máy tính bảng</h1>
<div class="muted">Cập nhật lúc {now} · trang tự làm mới mỗi 30 giây · chỉ tình trạng máy, không có nội dung học của bé</div>
{body}
</body></html>"""
