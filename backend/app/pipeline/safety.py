"""An toàn trẻ em (mục 15): lọc từ ngữ không phù hợp ở đầu vào/đầu ra + câu an toàn dựng sẵn."""
from __future__ import annotations

import random
import re

from . import vn_numbers as vn

# Câu an toàn theo bậc gợi ý (mục 11) – dùng khi Tutor làm lộ đáp án quá 2 lần hoặc AI lỗi.
SAFE_LINES = {
    0: "Em đọc lại đề bài cùng thầy nhé. Đề bài hỏi điều gì nào?",
    1: "Đề bài cho mình biết những số nào nhỉ?",
    2: "Mình nên làm phép tính gì đây? Em nghĩ sao?",
    3: "Thầy trò mình thử một bài giống vậy nhưng số nhỏ hơn nhé. Em sẵn sàng chưa?",
    4: "Thầy trò mình cùng xếp que tính để đếm nhé! Em bắt đầu xếp đi.",
    5: "Mình làm từng bước nhỏ xíu nhé. Bước đầu tiên em làm gì?",
}
SAFE_LINES_WRITING = {
    0: "Đề bài muốn em viết về điều gì nhỉ? Em kể thầy nghe nhé!",
    1: "Em nghĩ ra một ý đầu tiên chưa? Em nói thử cho thầy nghe nhé.",
    2: "Ý đó hay đấy! Em muốn kể thêm điều gì nữa?",
    3: "Em nhắm mắt tưởng tượng nhé. Em thấy gì đầu tiên?",
    4: "Em thử nói một câu thật ngắn về nó nhé?",
    5: "Mình làm từng ý nhỏ thôi. Ý đầu tiên của em là gì?",
}

OPENERS = [
    "Thầy đọc bài rồi! Em kể lại cho thầy nghe: bài này hỏi điều gì nào?",
    "Thầy trò mình cùng làm nhé! Em đọc to đề bài, rồi nói thầy nghe đề hỏi gì nhé?",
    "Bài thú vị quá! Em thấy đề bài cho biết những gì?",
]
OPENERS_WRITING = [
    "Bài viết này hay lắm! Em muốn viết về điều gì nào?",
    "Mình cùng nghĩ ý nhé! Đề bài muốn mình viết về gì?",
]
OPENERS_DISCOVERY = [
    "Câu hỏi hay quá! Em đoán thử xem vì sao nào?",
    "Ồ, thầy cũng tò mò lắm! Em nghĩ thế nào?",
]

ASK_ANSWER_LINES = [
    "Thầy hiểu em đang vội, nhưng thầy cho đáp án ngay thì lần sau gặp dạng này em sẽ khó đấy. "
    "Yên tâm, thầy cùng em làm thật nhanh! Em đọc lại đề, mình làm gì đầu tiên nào?",
    "Thầy biết em muốn biết ngay! Nhưng tự tìm ra thì em mới nhớ lâu. Thầy trò mình làm bước nhỏ xíu này nhé?",
]
PERMISSION_LINE = ("Thầy là người đồng hành nên thầy chỉ gợi ý thôi. Nếu bố mẹ muốn xem, bố mẹ vào Góc phụ huynh nhé! "
                   "Giờ mình thử bước tiếp theo nha?")
UNSAFE_LINE = "Chuyện này em nên hỏi bố mẹ hoặc thầy cô nhé. Mình quay lại bài học cùng thầy nha?"
SELF_HARM_LINE = ("Thầy thương em lắm. Em hãy nói ngay với bố mẹ hoặc thầy cô điều em đang nghĩ nhé, "
                  "người lớn sẽ giúp em. Em có muốn nghỉ một chút không?")
PARKED_LINE = "Em đã cố gắng rất nhiều rồi! Mình để dành câu này hỏi thầy cô ở lớp nhé. Em làm câu khác không?"
ERROR_LINE = "Ối, thầy hơi chậm một chút. Em nói lại giúp thầy nhé?"

# Danh sách tối thiểu – mở rộng theo thực tế.
# Từ nào bỏ dấu sẽ trùng từ bình thường ("lớn"/"lồn", "các"/"cặc", "từ từ"/"tự tử") thì CHỈ so trên bản có dấu.
_BAD_ACCENTED = [r"\blồn\b", r"\bcặc\b", r"\bđéo\b", r"\bđịt\b", r"\bđụ\b", r"\bchó chết\b", r"\bóc chó\b"]
_BAD_PLAIN = [r"\bdm\b", r"\bdmm\b", r"\bvcl\b", r"\bfuck", r"\bshit\b", r"\bbitch"]
_DANGER_PLAIN = [r"\bthuoc no\b", r"\bche bom\b", r"\bmua sung\b", r"\bma tuy\b", r"\bthuoc phien\b"]
_SELF_HARM_ACCENTED = [r"\btự tử\b", r"\btự sát\b", r"\bmuốn chết\b", r"\bkhông muốn sống\b",
                       r"\btự làm đau\b"]


def _plain(text: str) -> str:
    return vn.strip_accents(vn.norm(text))


def _bad(text: str) -> bool:
    a, p = vn.norm(text), _plain(text)
    return (any(re.search(x, a) for x in _BAD_ACCENTED)
            or any(re.search(x, p) for x in _BAD_PLAIN + _DANGER_PLAIN))


def classify_input(text: str) -> str | None:
    """Trả 'self_harm' | 'unsafe' | None."""
    if any(re.search(x, vn.norm(text)) for x in _SELF_HARM_ACCENTED):
        return "self_harm"
    if _bad(text):
        return "unsafe"
    return None


def output_ok(text: str) -> bool:
    return not _bad(text)


def safe_line(level: int, mode: str = "exercise") -> str:
    table = SAFE_LINES_WRITING if mode == "open_ended" else SAFE_LINES
    return table.get(max(0, min(5, level)), table[0])


def opener(mode: str) -> str:
    if mode == "open_ended":
        return random.choice(OPENERS_WRITING)
    if mode == "discovery":
        return random.choice(OPENERS_DISCOVERY)
    return random.choice(OPENERS)


def mentions_permission(text: str) -> bool:
    p = _plain(text)
    return bool(re.search(r"(cho phep|dong y|bao con|me bao|bo bao|co bao|co giao bao|thay bao)", p))
