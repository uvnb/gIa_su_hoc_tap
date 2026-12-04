"""Gom các câu CỐ ĐỊNH Einstein nói (chuỗi viết sẵn trong code) → lib/core/common_phrases.g.dart.

App tạo sẵn giọng cho các câu này ở nền (TtsService.warmUp) → lần sau Einstein nói là phát ngay,
chữ và tiếng ra cùng lúc. Chạy lại khi thêm/sửa lời thoại:
    python tool/gen_common_phrases.py
"""
from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LIB = ROOT / "lib"
OUT = LIB / "core" / "common_phrases.g.dart"

# chuỗi trong nháy đơn, không có biến ($…) – có thể nối nhiều chuỗi liền nhau ('a' 'b')
_LIT = r"'((?:[^'\\$\n]|\\.)*)'"
_LITS = rf"{_LIT}(?:\s*{_LIT})*"
PATTERNS = [
    rf"(?<![\w])_?say\(\s*({_LITS})",          # tts.say('…'), _say('…'), say('…')
    rf"\bsayEnglish\(\s*({_LITS})",            # (bỏ qua bên dưới – tiếng Anh do Android đọc)
    rf"\bstartLab\(\s*({_LITS})",              # lời giới thiệu phòng thí nghiệm
    rf"\b_owl(?:Say)?\(\s*({_LITS})",          # tin nhắn Einstein (gia sư, tâm sự)
    rf"\bconst msg = ({_LITS})",
    rf"\bOwlSpeech\(\s*text:\s*({_LITS})",
    rf"\bLabMission\(\s*{_LIT}\s*,\s*{_LIT}\s*,\s*({_LITS})\s*,\s*({_LITS})",  # nhiệm vụ: lời nói + giải thích
]


def _join(lits: str) -> str:
    parts = re.findall(_LIT, lits)
    return "".join(parts).replace("\\'", "'").replace("\\n", " ")


def main() -> None:
    phrases: list[str] = []
    seen: set[str] = set()
    for f in sorted(LIB.rglob("*.dart")):
        if f.name.endswith(".g.dart"):
            continue
        src = f.read_text(encoding="utf-8")
        for pat in PATTERNS:
            if "sayEnglish" in pat:
                continue
            for m in re.finditer(pat, src):
                for g in m.groups():
                    if not g or not g.startswith("'"):
                        continue
                    t = _join(g).strip()
                    if len(t) < 4 or not re.search(r"[^\W\d_]", t) or t in seen:
                        continue
                    seen.add(t)
                    phrases.append(t)
    body = "\n".join(f"  {repr_dart(p)}," for p in phrases)
    OUT.write_text(
        "// TỰ SINH bởi tool/gen_common_phrases.py – đừng sửa tay.\n"
        "// Các câu cố định Einstein nói: app tạo sẵn giọng ở nền để chữ và tiếng ra cùng lúc.\n\n"
        f"const kCommonPhrases = <String>[\n{body}\n];\n",
        encoding="utf-8",
    )
    print(f"{len(phrases)} câu → {OUT.relative_to(ROOT)}")


def repr_dart(s: str) -> str:
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$") + "'"


if __name__ == "__main__":
    main()
