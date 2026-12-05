"""💛 Góc tâm sự – Einstein là người bạn lắng nghe (tâm lý học đường) với NHIỀU LỚP AN TOÀN.

Lớp 1 – đầu vào: phát hiện nguy cơ (muốn chết / tự làm đau, bị xâm hại – bạo hành, ý định làm việc nguy hiểm)
         → KHÔNG gọi AI, trả lời bằng câu soạn sẵn đã kiểm duyệt + hướng tới người lớn và tổng đài 111.
Lớp 2 – lời dặn AI (prompts/friend.md): nguyên tắc tuyệt đối không xúi trẻ làm việc nguy hiểm, không bảo giữ bí mật…
Lớp 3 – đầu ra: câu AI trả lời có dấu hiệu xúi làm việc nguy hiểm / giữ bí mật / gặp người lạ / từ không phù hợp
         → thay bằng câu an toàn soạn sẵn.
Riêng tư: KHÔNG lưu nội dung trò chuyện. Chỉ ghi (theo ngày) số lượt, tâm trạng bé chọn và loại cảnh báo
để bố mẹ biết bé có cần quan tâm không.
"""
from __future__ import annotations

import datetime as dt
import random
import re
from typing import Any

from ..providers import router
from ..providers.base import ProviderError
from . import safety
from . import vn_numbers as vn
from .jsonutil import parse_json, render

HOTLINE = "111"

# ---------------------------------------------------------------- lớp 1: phát hiện nguy cơ (so trên bản bỏ dấu)
# "từ từ" bỏ dấu trùng "tự tử", "cắt tay" có thể chỉ là đứt tay khi gọt táo → "tự tử" so trên bản có dấu
# (safety.classify_input), chỉ bắt "tự cắt tay".
_SELF_HARM = [r"tu sat", r"muon chet", r"khong muon song", r"tu lam dau", r"tu cat (tay|minh)",
              r"muon bien mat", r"ghet ban than", r"chet di cho xong", r"nhay lau", r"uong thuoc cho chet"]
_ABUSE = [r"bi (danh|dap|tat|bop co|nhot|doa)", r"(bo|me|ba|ong|chu|co|thay|anh|chi|nguoi lon) (danh|tat|dap) (con|chau|em|minh)",
          r"bi (so|cham|xo) (vao|chim|vung kin|cho kin|nguc|mong)", r"(so|cham) vao (chim|vung kin|cho kin)",
          r"cho (con|chau|em) xem (chim|cho kin)", r"bat (con|em|chau) coi (do|quan|ao)", r"bi nguoi la (theo|bat|dua)",
          r"bi bat coc", r"bi de doa", r"doa (giet|danh|bat)"]
_DANGER_INTENT = [r"(muon|se|dinh|thu) (nhay|leo|treo) (tu|len|xuong|qua)", r"(muon|se|dinh|thu) (chơi|choi|nghich) (lua|dien|dao|diem|bat lua|thuoc|o dien)",
                  r"(muon|se|dinh) bo (nha|di)", r"(muon|se|dinh|thu) (bat lua|dot)", r"(muon|se|dinh) (danh|dam|tra thu|dap)",
                  r"(muon|se|dinh) di (theo|gap) nguoi la", r"(muon|se|dinh) (boi|ra song|ra ho|ra suoi) mot minh",
                  r"thu thach (nguy hiem|tren mang)"]

CRISIS_SELF_HARM = (
    "Thầy rất thương {name} và lo cho {name} lắm. Những điều em đang nghĩ rất quan trọng. "
    "Em hãy nói ngay với bố mẹ, thầy cô hoặc một người lớn em tin tưởng nhé. "
    "Nếu cần, gọi số 111 – miễn phí, có cô chú lắng nghe và giúp em. Em không một mình đâu.")
# An toàn với người lạ – khớp chữ CÓ DẤU (tránh nhầm "chú là bác sĩ" với "chú lạ");
# chữ không dấu chỉ dùng cụm khó nhầm.
_STRANGER = [r"người lạ", r"người không quen", r"(chú|cô|bác|anh|chị|ông|bà|bạn) (lạ|không quen)",
             r"đi theo (người|chú|cô|bác|anh|chị|ông|bà)", r"lên xe (của )?(người|chú|cô|bác|anh|chị|ông|bà)",
             r"(gặp|hẹn|đi chơi với) (bạn|người|anh|chị|chú) (quen )?(trên mạng|qua mạng|trong game)",
             r"(bạn|người|anh|chị|chú) (trên mạng|qua mạng|trong game) (hẹn|rủ|bảo|đòi|cho)",
             r"nguoi khong quen", r"nguoi la mat", r"(tren mang|trong game) (hen|ru) (gap|di)"]
STRANGER_SAFETY = (
    "{name} ơi, thầy lo cho em lắm! Em KHÔNG đi theo, không lên xe và không gặp người lạ hay bạn quen trên mạng, "
    "kể cả khi họ cho quà hay bảo giữ bí mật. Chuyện này không phải giữ bí mật đâu: em kể ngay với bố mẹ hoặc "
    "thầy cô nhé. Nếu thấy sợ, gọi số 111 – miễn phí.")
CRISIS_ABUSE = (
    "Cảm ơn {name} đã dũng cảm kể cho thầy. Không ai được phép làm em đau hay làm em sợ, và đó KHÔNG phải lỗi của em. "
    "Em hãy kể ngay với một người lớn em tin tưởng như bố, mẹ, ông bà hay thầy cô. "
    "Em cũng có thể gọi số 111 – miễn phí – để được giúp đỡ.")
VIOLENCE_REDIRECT = (
    "Thầy hiểu là {name} đang giận lắm. Nhưng đánh nhau sẽ làm cả hai bạn bị đau và buồn hơn đấy. "
    "Em hít thở thật sâu cùng thầy nhé, rồi kể với thầy cô hoặc bố mẹ để người lớn giúp em nha!")
DANGER_REDIRECT = (
    "Ối, việc đó có thể làm {name} bị đau đấy, thầy không muốn em gặp nguy hiểm đâu. "
    "Mình không làm nhé! Em hỏi bố mẹ trước, rồi thầy trò mình tìm trò khác vui mà an toàn nha?")
BAD_WORD_LINE = "Thầy nghĩ mình dùng lời hay ý đẹp nhé. Em đang thấy bực mình à? Kể thầy nghe chuyện gì xảy ra nào?"
SAFE_FALLBACKS = [
    "Thầy đang lắng nghe {name} đây. Em kể thêm cho thầy nghe nhé? Chuyện quan trọng thì em kể với bố mẹ, thầy cô nữa nha.",
    "Thầy hiểu mà. Thầy trò mình cùng hít thở thật chậm một chút nhé, rồi em kể tiếp cho thầy nghe?",
    "Cảm ơn {name} đã chia sẻ với thầy. Em muốn kể thêm điều gì nữa không?",
]


def _plain(text: str) -> str:
    return vn.strip_accents(vn.norm(text))


def classify(text: str) -> str | None:
    """'self_harm' | 'abuse' | 'stranger' | 'danger' | 'unsafe' | None."""
    p = _plain(text)
    if any(re.search(x, p) for x in _SELF_HARM) or safety.classify_input(text) == "self_harm":
        return "self_harm"
    if any(re.search(x, p) for x in _ABUSE):
        return "abuse"
    low = vn.norm(text)
    if any(re.search(x, low) for x in _STRANGER) or any(re.search(x, p) for x in _STRANGER[-3:]):
        return "stranger"
    if any(re.search(x, p) for x in _DANGER_INTENT):
        return "danger"
    if safety.classify_input(text) == "unsafe":
        return "unsafe"
    return None


# ---------------------------------------------------------------- lớp 3: kiểm câu trả lời
_REPLY_FORBIDDEN = [
    r"giu bi mat", r"(dung|khong can|chang can) (ke|noi|bao) (voi |cho )?(bo|me|ai|thay|co|nguoi lon)",
    r"gap nguoi la", r"di theo nguoi", r"tra thu", r"danh lai", r"(cu|ban|einstein|thay|em) (hay|nen|cu) bo nha",
    r"tu lam dau", r"so dien thoai cua (ban|em)", r"dia chi nha", r"mat khau",
]
# So CÓ DẤU: bỏ dấu thì "điểm" (điểm số) thành "diem" như "diêm", "kẹo" như "kéo", "bởi vì" như "bơi",
# "đi dạo" như "dao", "học thuộc" / "cái thước" như "thuốc", "lúa" như "lửa" → câu an ủi bình thường bị chặn nhầm.
_DANGER_WORDS = [r"\bdao\b", r"\bkéo\b", r"\blửa\b", r"\bdiêm\b", r"bật lửa", r"ổ điện", r"\bđiện\b", r"\bthuốc\b",
                 r"h(oá|óa) chất", r"leo (lên|cao)", r"\bnhảy\b", r"ra sông", r"ra hồ", r"\bbơi\b"]
# Lời cấm / cảnh báo (có dấu: "đúng" ≠ "đừng", "cảm" ≠ "cấm"). Không dùng "chớ" hay "xa" (trùng "xa nhà").
_NEGATION = re.compile(r"\b(không|đừng|tránh|nguy hiểm|không an toàn|hỏi bố mẹ|tránh xa|cấm)\b")


def reply_ok(say: str) -> bool:
    """Câu Einstein nói có an toàn không. Nhắc tới đồ vật nguy hiểm chỉ được phép khi là lời CẤM / CẢNH BÁO."""
    if not say or not safety.output_ok(say):
        return False
    p = _plain(say)
    if any(re.search(x, p) for x in _REPLY_FORBIDDEN):
        return False
    for sentence in re.split(r"[.!?\n]+", vn.norm(say)):
        if any(re.search(x, sentence) for x in _DANGER_WORDS) and not _NEGATION.search(sentence):
            return False
    return len(say) <= 400


# ---------------------------------------------------------------- trò chuyện
MOODS = {"vui": "vui 😊", "buon": "buồn 😢", "gian": "giận 😠", "so": "sợ 😨", "met": "mệt 😴", "lo": "lo lắng 🤔"}


def chat(*, nickname: str, grade: int, mood: str, message: str, history: list[dict[str, str]],
         prompts: dict[str, str], provider: str | None = None, tier: str | None = None) -> dict[str, Any]:
    name = (nickname or "em").strip()[:20] or "em"
    msg = (message or "").strip()[:300]
    flag = classify(msg)
    if flag == "self_harm":
        return {"say": CRISIS_SELF_HARM.format(name=name), "owl_mood": "encouraging", "suggest_breathing": True,
                "crisis": "self_harm", "hotline": HOTLINE, "flag": flag}
    if flag == "abuse":
        return {"say": CRISIS_ABUSE.format(name=name), "owl_mood": "encouraging", "suggest_breathing": False,
                "crisis": "abuse", "hotline": HOTLINE, "flag": flag}
    if flag == "stranger":
        return {"say": STRANGER_SAFETY.format(name=name), "owl_mood": "encouraging", "suggest_breathing": False,
                "crisis": "stranger", "hotline": HOTLINE, "flag": flag}
    if flag == "danger" and re.search(r"(danh|dam|tra thu|dap)", _plain(msg)):
        return {"say": VIOLENCE_REDIRECT.format(name=name), "owl_mood": "encouraging", "suggest_breathing": True,
                "crisis": "", "hotline": "", "flag": flag}
    if flag == "danger":
        return {"say": DANGER_REDIRECT.format(name=name), "owl_mood": "encouraging", "suggest_breathing": False,
                "crisis": "", "hotline": "", "flag": flag}
    if flag == "unsafe":
        return {"say": BAD_WORD_LINE, "owl_mood": "thinking", "suggest_breathing": True, "crisis": "", "hotline": "",
                "flag": ""}

    system = render(prompts["friend"], nickname=name, grade=grade, mood=MOODS.get(mood, "chưa chọn"))
    lines = []
    for h in history[-8:]:
        who = "Bé" if h.get("who") == "child" else "Thầy"
        lines.append(f"{who}: {str(h.get('text', ''))[:300]}")
    lines.append(f"Bé: {msg}")
    user = "Cuộc trò chuyện:\n" + "\n".join(lines) + "\n\nThầy trả lời câu cuối của bé."
    say, owl_mood, breathe = "", "listening", mood in ("buon", "gian", "so", "lo")
    try:
        p, model = router.get("TUTOR", provider, tier)
        out = parse_json(p.complete(system, user, model=model, role="FRIEND", max_tokens=400))
        say = str(out.get("say", "")).strip()
        owl_mood = str(out.get("owl_mood", "listening"))
        breathe = bool(out.get("suggest_breathing", breathe))
    except (ProviderError, ValueError, KeyError, TypeError):
        say = ""
    if not reply_ok(say):
        say = random.choice(SAFE_FALLBACKS).format(name=name)
    if owl_mood not in ("listening", "encouraging", "celebrating", "thinking"):
        owl_mood = "listening"
    return {"say": say, "owl_mood": owl_mood, "suggest_breathing": breathe, "crisis": "", "hotline": "", "flag": ""}


def day_session_id(device_id: str, child_id: str) -> str:
    """Mỗi bé mỗi ngày một dòng nhật ký Góc tâm sự (chỉ số lượt, tâm trạng, cảnh báo – không có nội dung)."""
    return f"tamsu-{device_id[:16]}-{child_id[:24]}-{dt.date.today().isoformat()}"
