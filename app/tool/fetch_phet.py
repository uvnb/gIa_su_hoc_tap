"""Tải các mô phỏng PhET (bản TIẾNG VIỆT, HTML5 một file) vào assets/phet/ để chạy ngay trên máy tính bảng,
không cần mạng.

PhET Interactive Simulations – University of Colorado Boulder (https://phet.colorado.edu),
mã nguồn https://github.com/phetsims, giấy phép CC BY 4.0. Mỗi mô phỏng ~3–4 MB.

Chạy:  python tool/fetch_phet.py      (CI chạy trước khi build APK; file không đưa vào git)
Ghi assets/phet/sims.json = danh sách mô phỏng tải được (app chỉ hiện những mô phỏng có trong danh sách).
"""
from __future__ import annotations

import json
import time
import urllib.request
from pathlib import Path

# Giữ cùng thứ tự với phetSims trong lib/features/physics/phet_sims.dart
SIMS = [
    "circuit-construction-kit-dc",
    "balancing-act",
    "buoyancy-basics",
    "forces-and-motion-basics",
    "friction",
    "energy-skate-park-basics",
    "gravity-and-orbits",
    "my-solar-system",
    "states-of-matter-basics",
    "color-vision",
    "balloons-and-static-electricity",
    "faradays-electromagnetic-lab",
    "pendulum-lab",
    "wave-on-a-string",
]
URL = "https://phet.colorado.edu/sims/html/{id}/latest/{id}_vi.html"
OUT = Path(__file__).resolve().parents[1] / "assets" / "phet"


def ok_file(p: Path) -> bool:
    if not p.exists() or p.stat().st_size < 200_000:
        return False
    head = p.read_bytes()[:4000].lower()
    return b"<!doctype html" in head or b"<html" in head


def fetch(sim: str) -> bool:
    dest = OUT / f"{sim}.html"
    if ok_file(dest):
        return True
    tmp = dest.with_suffix(".tmp")
    for attempt in range(3):
        try:
            req = urllib.request.Request(URL.format(id=sim), headers={"User-Agent": "albert-einstein-app-build"})
            with urllib.request.urlopen(req, timeout=180) as r, open(tmp, "wb") as f:
                while chunk := r.read(1 << 16):
                    f.write(chunk)
            tmp.replace(dest)
            if ok_file(dest):
                return True
            dest.unlink(missing_ok=True)
        except Exception as e:  # noqa: BLE001
            print(f"  {sim}: lỗi lần {attempt + 1}: {e}")
            time.sleep(3)
    tmp.unlink(missing_ok=True)
    return False


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    got = []
    for sim in SIMS:
        if fetch(sim):
            got.append(sim)
            print(f"OK  {sim} ({(OUT / f'{sim}.html').stat().st_size // 1024} KB)")
        else:
            print(f"BỎ {sim} (không tải được)")
    (OUT / "sims.json").write_text(json.dumps(got), encoding="utf-8")
    print(f"{len(got)}/{len(SIMS)} mô phỏng → {OUT}")


if __name__ == "__main__":
    main()
