"""Sinh đề bằng AI theo đúng ma trận [blueprints] rồi KIỂM TRA ĐÁP ÁN bằng một lời giải độc lập.

Quy trình (≈ 20–40 giây, các phần chạy song song):
 1. Chia đề thành từng cụm ≤ 4 câu (phần đọc hiểu: cả bài đọc + câu hỏi trong một lần) → AI soạn câu theo đúng
    loại câu / mức / điểm; câu "Đặt tính rồi tính" do MÁY sinh (đáp án tính bằng máy, luôn đúng).
 2. AI giải lại độc lập mọi câu trắc nghiệm / điền số → câu nào lệch đáp án hoặc bị chê "không rõ" → soạn lại câu đó.
 3. Vẫn lệch: Toán → thay bằng câu tính do máy sinh (cùng điểm); môn khác → chấp nhận cả hai đáp án (bé không bị
    chấm oan).
Đáp án chỉ lưu trên máy chủ; app chỉ nhận đề (không có đáp án) cho tới khi nộp bài.
"""
from __future__ import annotations

import contextvars
import logging
import random
import re
import secrets
from fractions import Fraction
import time
from concurrent.futures import ThreadPoolExecutor
from concurrent.futures import TimeoutError as FutTimeout
from typing import Any

from ..pipeline import vn_numbers as vn
from ..pipeline.jsonutil import parse_json
from ..providers import router
from ..providers.base import ProviderError
from . import arith
from . import blueprints as B
from .blueprints import Blueprint

log = logging.getLogger("cutomo.exam")
_POOL = ThreadPoolExecutor(max_workers=8, thread_name_prefix="exam")
LETTERS = "ABCD"

# ------------------------------------------------------------------ khuôn JSON (OpenAI strict)
_S = {"type": "string"}


def _obj(props: dict) -> dict:
    return {"type": "object", "properties": props, "required": list(props), "additionalProperties": False}


GEN_SCHEMA = _obj({
    "passage_title": _S,
    "passage": _S,
    "items": {"type": "array", "items": _obj({
        "slot": {"type": "integer"},
        "question": _S,
        "options": {"type": "array", "items": _S},
        "solution": _S,
        "answer": _S,
        "unit": _S,
        "explain": _S,
        "rubric": _S,
    })},
})
VERIFY_SCHEMA = _obj({
    "answers": {"type": "array", "items": _obj({
        "id": _S,
        "work": _S,
        "answer": _S,
        "problem": _S,
    })},
})

# ------------------------------------------------------------------ gợi ý đa dạng hóa đề
_THEMES_VI = ["một con vật nuôi trong nhà", "thiên nhiên bốn mùa", "gia đình", "trường lớp và thầy cô",
              "quê hương, làng xóm", "tình bạn", "đức tính chăm chỉ", "lòng trung thực", "lễ hội truyền thống",
              "một chuyến đi chơi", "biển đảo quê hương", "bảo vệ môi trường", "lòng biết ơn", "khu vườn nhỏ",
              "một loài chim", "ước mơ", "giúp đỡ người khác", "một đồ vật thân thuộc", "cây trái quê em"]
_GENRES_VI = ["truyện ngắn", "bài văn miêu tả", "truyện ngắn có lời thoại", "bài văn kể chuyện"]
_THEMES_EN = ["a family day", "a school trip", "my best friend", "a visit to the zoo", "a rainy weekend",
              "a birthday party", "my favourite season", "a day at the beach", "a new classmate", "a summer holiday"]
_CONTEXTS = ["vườn trường", "siêu thị", "thư viện", "trang trại", "chuyến dã ngoại", "cửa hàng sách", "sân bóng",
             "lớp học", "chợ quê", "nhà bếp", "công viên", "hội chợ", "bến xe", "ruộng lúa", "vườn cây ăn quả"]
_NAMES = ["An", "Bình", "Chi", "Dũng", "Hà", "Hùng", "Lan", "Mai", "Minh", "Nam", "Ngọc", "Phong", "Quân",
          "Thảo", "Trang", "Tú", "Vy", "Khôi", "Linh", "Bảo"]

KIND_VI = {"mcq": "trắc nghiệm 4 lựa chọn", "number": "điền đáp số (một số)", "text": "tự luận ngắn (viết câu trả lời)"}


def _system(bp: Blueprint) -> str:
    english = bp.subject == "english"
    lang = ("- Câu hỏi và lựa chọn viết bằng TIẾNG ANH đơn giản đúng trình độ lớp {g}; explain viết bằng tiếng Việt.\n"
            .format(g=bp.grade) if english else "")
    return (
        f"Bạn là giáo viên tiểu học giỏi ở Việt Nam, ra đề kiểm tra định kì theo Thông tư 27/2020/TT-BGDĐT và "
        f"Chương trình GDPT 2018 (sách Kết nối tri thức, Chân trời sáng tạo, Cánh Diều).\n"
        f"Đề: {B.SUBJECTS[bp.subject]} lớp {bp.grade} – {B.TERMS[bp.term]}, làm trong {bp.minutes} phút.\n"
        f"Phạm vi kiến thức (CHỈ ra trong phạm vi này, đúng trình độ lớp {bp.grade}): {bp.topics}.\n"
        "Mức câu hỏi theo TT27:\n"
        "- Mức 1: nhận biết, nhắc lại kiến thức, kĩ năng đã học.\n"
        "- Mức 2: kết nối, sắp xếp kiến thức, kĩ năng để giải quyết vấn đề quen thuộc, tương tự.\n"
        "- Mức 3: vận dụng giải quyết vấn đề mới hoặc gắn với thực tế.\n"
        "Quy tắc bắt buộc:\n"
        "- Bé làm bài trên máy tính bảng, KHÔNG có hình vẽ: câu hỏi chỉ bằng chữ, không viết \"hình bên\", "
        "\"quan sát tranh\", \"bảng sau\" nếu không ghi đủ dữ liệu bằng chữ trong câu hỏi.\n"
        "- Trắc nghiệm (mcq): đúng 4 lựa chọn ngắn gọn, CHỈ MỘT lựa chọn đúng, lựa chọn sai hợp lí (lỗi bé hay mắc), "
        "không dùng \"Tất cả đều đúng\"/\"Cả A và B\". Không ghi chữ A/B/C/D trong lựa chọn. answer = chữ cái của "
        "lựa chọn đúng; đáp án đúng nằm ở vị trí ngẫu nhiên.\n"
        "- Điền đáp số (number): đáp án là MỘT số duy nhất; answer chỉ gồm số (vd \"45\", \"2,5\", \"3/4\"); đơn vị "
        "(nếu có) ghi ở unit (vd \"cm\", \"kg\", \"quyển vở\"), không thì unit để trống. Câu hỏi nói rõ phải tìm số nào. "
        "Phân số viết dạng a/b và ở dạng tối giản.\n"
        "- Tự luận (text): answer = một câu trả lời mẫu đúng, ngắn; rubric = tiêu chí cho đủ điểm và cho nửa điểm.\n"
        "- Với mcq/number: options để mảng rỗng nếu không phải mcq; rubric để trống.\n"
        "- solution: giải ngắn gọn từng bước TRƯỚC khi ghi answer để chắc chắn đáp án đúng.\n"
        "- explain: 1–2 câu giải thích dễ hiểu cho bé (bé xem sau khi nộp bài).\n"
        "- Viết số kiểu Việt Nam: dấu phẩy thập phân (2,5); số từ 10 000 trở lên cách hàng nghìn bằng dấu cách.\n"
        "- Nội dung trong sáng, an toàn, gần gũi trẻ em Việt Nam; dùng tên người Việt; không bạo lực, không quảng cáo.\n"
        "- Các câu trong đề không trùng dạng nhau; độ khó đúng mức đã ghi; KHÔNG dùng kiến thức chưa học hoặc của lớp "
        "trên (vd lớp 3 chưa học phân số dạng a/b, chỉ học \"một phần mấy\").\n"
        "- Không ghi \"Câu 1.\" ở đầu câu hỏi.\n"
        "- KHÔNG dùng LaTeX hay kí hiệu máy tính (\\frac, \\times, $, ^): phân số viết 3/5, hỗn số viết \"2 và 1/3\", "
        "nhân ×, chia :, đơn vị cm², m³.\n"
        + lang
    )


def _plan(bp: Blueprint) -> list[dict]:
    """Đánh số câu toàn đề: [{id, no, part, kind, level, points, hint}]."""
    out, no = [], 0
    for pi, part in enumerate(bp.parts):
        for it in part.items:
            no += 1
            out.append({"id": f"q{no}", "no": no, "part": pi, "kind": it.kind, "level": it.level,
                        "points": it.points, "hint": it.hint})
    return out


def _chunks(bp: Blueprint, plan: list[dict]) -> list[tuple[int, list[dict]]]:
    """Cụm câu gửi AI: phần đọc hiểu đi một lần (cùng bài đọc); phần khác ≤ 4 câu/lần cho nhanh."""
    out = []
    for pi, part in enumerate(bp.parts):
        slots = [s for s in plan if s["part"] == pi and s["kind"] != "arith"]
        if not slots:
            continue
        size = len(slots) if part.reading else 4
        for k in range(0, len(slots), size):
            out.append((pi, slots[k:k + size]))
    return out


def _pts(p: float) -> str:
    return (f"{p:g}").replace(".", ",")


def _gen_user(bp: Blueprint, pi: int, slots: list[dict], r: random.Random, passage: dict | None,
              avoid: list[str]) -> str:
    part = bp.parts[pi]
    lines = [f"{part.title}" + (f" – {part.intro}" if part.intro else "")]
    if part.reading:
        if passage:
            lines.append("Dùng lại BÀI ĐỌC dưới đây (passage_title và passage để trống):\n"
                         f"«{passage['title']}»\n{passage['text']}")
        else:
            a, b = bp.passage_words
            if bp.subject == "english":
                theme = r.choice(_THEMES_EN)
                lines.append(f"Viết MỘT bài đọc tiếng Anh MỚI (tự sáng tác) dài {a}–{b} từ, chủ đề: {theme}, có tiêu "
                             "đề; dùng từ vựng và mẫu câu trong phạm vi kiến thức. Các câu hỏi bên dưới hỏi về bài đọc.")
            else:
                lines.append(f"Viết MỘT bài đọc MỚI (tự sáng tác, không chép sách giáo khoa) dài {a}–{b} chữ, thể loại "
                             f"{r.choice(_GENRES_VI)}, chủ đề: {r.choice(_THEMES_VI)}, có tiêu đề, câu văn trong "
                             f"sáng, hợp lứa tuổi lớp {bp.grade}. Các câu hỏi bên dưới hỏi về bài đọc này.")
    else:
        lines.append("Phần này KHÔNG có bài đọc: passage_title và passage để trống.")
    lines.append("Soạn đúng các câu sau (giữ nguyên số slot):")
    for s in slots:
        lines.append(f"- slot {s['no']} (Câu {s['no']}): {KIND_VI[s['kind']]}, Mức {s['level']}, "
                     f"{_pts(s['points'])} điểm" + (f". Dạng: {s['hint']}" if s["hint"] else ""))
    if slots[0].get("focus"):
        lines.append(f"Các câu này ưu tiên hỏi về: {slots[0]['focus']} (dạng câu yêu cầu khác thì vẫn soạn đúng dạng). "
                     f"Các câu khác trong đề đã hỏi về: {slots[0]['others']} – KHÔNG hỏi lại cùng một ý.")
    lines.append("Mỗi câu hỏi một ý kiến thức khác nhau, không câu nào trùng ý câu nào.")
    names = r.sample(_NAMES, 3)
    lines.append(f"Để đề đa dạng (mã đề {r.randint(100, 999)}): nếu cần tên nhân vật hãy dùng {', '.join(names)}; "
                 f"bối cảnh gợi ý: {', '.join(r.sample(_CONTEXTS, 3))}.")
    if avoid:
        lines.append("Các câu sau đã bị loại vì sai hoặc không rõ – hãy soạn câu KHÁC hẳn:\n" +
                     "\n".join(f"  · {a}" for a in avoid))
    return "\n".join(lines)


def _call(role_label: str, system: str, user: str, schema: dict, max_tokens: int) -> dict:
    provider, model = router.get("SOLVER")
    raw = provider.complete(system, user, model=model, role=role_label, max_tokens=max_tokens, temperature=0.9,
                            json_schema=schema, effort="low")
    return parse_json(raw)


def _submit(fn, *a):
    return _POOL.submit(contextvars.copy_context().run, fn, *a)


# ------------------------------------------------------------------ chuẩn hóa câu AI trả về
def _letter(ans: str, options: list[str]) -> str | None:
    a = (ans or "").strip()
    m = re.match(r"^\(?([A-Da-d])\)?(?:[.):\s]|$)", a)
    if m:
        return m.group(1).upper()
    for i, o in enumerate(options):
        if vn.norm(o) == vn.norm(a):
            return LETTERS[i]
    return None


_FRAC = re.compile(r"\\[dt]?frac\s*\{\s*([^{}]+?)\s*\}\s*\{\s*([^{}]+?)\s*\}")
_LATEX_SYM = {r"\times": "×", r"\cdot": "×", r"\div": ":", r"\%": "%", r"\leq": "≤", r"\geq": "≥", r"\le": "≤",
              r"\ge": "≥", r"\neq": "≠", r"\approx": "≈", r"\pi": "π", r"\,": " ", r"\;": " "}


def _plain(t: str) -> str:
    """Bỏ kí hiệu LaTeX AI hay viết (\\(\\dfrac{3}{5}\\), 3\\dfrac{1}{4}, \\times, cm^2) → cách viết sách tiểu học."""
    if not t or not any(c in t for c in "\\$^"):
        return t
    t = re.sub(r"(\d)\s*" + _FRAC.pattern, lambda m: f"{m.group(1)} và {m.group(2)}/{m.group(3)}", t)  # hỗn số
    t = _FRAC.sub(lambda m: f"{m.group(1)}/{m.group(2)}", t)
    t = re.sub(r"\\(?:text|mathrm)\s*\{([^{}]*)\}", r"\1", t)
    for k in sorted(_LATEX_SYM, key=len, reverse=True):
        t = t.replace(k, _LATEX_SYM[k])
    t = re.sub(r"\^\{?2\}?", "²", t)
    t = re.sub(r"\^\{?3\}?", "³", t)
    t = re.sub(r"\\[()\[\]]|\$", "", t)
    return re.sub(r"[ \t]{2,}", " ", t).strip()


_OPT_PREFIX = re.compile(r"^\s*[A-Da-d]\s*[.):]\s+")
_Q_PREFIX = re.compile(r"^\s*(Câu|Question)\s*\d+\s*[.:)]\s*", re.I)


def _opt_value(o: str) -> str:
    """Giá trị của lựa chọn để so trùng: số (chuẩn hóa) + phần chữ còn lại."""
    v = vn.numeric_value(o)
    if v is None or "/" in v:
        return vn.norm(o)  # phân số: dạng viết có nghĩa (2/4 ≠ 1/2 khi hỏi rút gọn)
    try:
        v = str(Fraction(v))
    except (ValueError, ZeroDivisionError):
        pass
    rest = re.sub(r"[\d\s.,/]+", " ", vn.norm(o)).strip()
    return f"{v}|{rest}"


def _clean_item(slot: dict, it: dict) -> dict | None:
    it = {k: (_plain(v) if isinstance(v, str) else [_plain(str(x)) for x in v] if isinstance(v, list) else v)
          for k, v in it.items()}
    q = _Q_PREFIX.sub("", str(it.get("question") or "").strip())
    q = re.sub(r"\n\s*\n+", "\n", q).strip()
    if len(q) < 4:
        return None
    out = {"text": q, "explain": str(it.get("explain") or "").strip()[:400], "options": [], "unit": "",
           "rubric": "", "accept": []}
    kind = slot["kind"]
    if kind == "mcq":
        opts = [_OPT_PREFIX.sub("", str(o)).strip() for o in (it.get("options") or [])]
        if len(opts) != 4 or any(not o for o in opts) or len({vn.norm(o) for o in opts}) != 4:
            return None
        if len({_opt_value(o) for o in opts}) != 4:
            return None  # "5,7 kg" và "5,70 kg" là một → câu có hai đáp án đúng
        letter = _letter(str(it.get("answer") or ""), opts)
        if not letter:
            return None
        out.update(options=opts, answer=letter, accept=[letter])
    elif kind == "number":
        ans = str(it.get("answer") or "").strip()
        val = vn.numeric_value(ans)
        if val is None:
            return None
        out.update(answer=ans, value=val, accept=[val], unit=str(it.get("unit") or "").strip()[:20])
    else:  # text
        ans = str(it.get("answer") or "").strip()
        if not ans:
            return None
        out.update(answer=ans[:400], rubric=str(it.get("rubric") or "").strip()[:400])
    return out


def _generate_chunk(bp: Blueprint, pi: int, slots: list[dict], seed: int, passage: dict | None,
                    avoid: list[str]) -> tuple[dict | None, dict[str, dict]]:
    """→ (bài đọc mới nếu có, {id câu: nội dung})."""
    r = random.Random(seed)
    user = _gen_user(bp, pi, slots, r, passage, avoid)
    tokens = 900 + 550 * len(slots) + (900 if bp.parts[pi].reading and not passage else 0)
    data = _call("CHALLENGE", _system(bp), user, GEN_SCHEMA, min(tokens, 6000))
    new_passage = None
    if bp.parts[pi].reading and not passage:
        text = _plain(str(data.get("passage") or "").strip())
        if len(text.split()) >= max(20, bp.passage_words[0] // 2):
            new_passage = {"title": str(data.get("passage_title") or "").strip()[:120], "text": text}
    by_slot = {}
    for it in data.get("items") or []:
        try:
            n = int(it.get("slot"))
        except (TypeError, ValueError):
            continue
        slot = next((s for s in slots if s["no"] == n), None)
        if slot and slot["id"] not in by_slot:
            c = _clean_item(slot, it)
            if c:
                by_slot[slot["id"]] = c
    return new_passage, by_slot


# ------------------------------------------------------------------ kiểm tra đáp án (giải độc lập)
def _verify(bp: Blueprint, qs: list[tuple[dict, dict]], passage: dict | None) -> dict[str, tuple[str, str]]:
    """qs: [(slot, item)] → {id: (đáp án của người kiểm tra, vấn đề nếu có)}."""
    if not qs:
        return {}
    system = (f"Bạn là giáo viên tiểu học cẩn thận đang KIỂM TRA một đề {B.SUBJECTS[bp.subject]} lớp {bp.grade}. "
              "Hãy tự giải độc lập từng câu (không đoán), ghi ngắn gọn cách làm vào work rồi ghi đáp án vào answer:\n"
              "- câu trắc nghiệm: answer là MỘT chữ cái A/B/C/D;\n"
              "- câu điền số: answer chỉ gồm số (vd 45; 2,5; 3/4).\n"
              "problem: để trống nếu câu hỏi rõ ràng và có đúng một đáp án; nếu câu hỏi sai kiến thức, thiếu dữ kiện, "
              "có hai lựa chọn cùng đúng (kể cả hai cách viết của cùng một số, vd 5,7 và 5,70), hoặc quá khó/quá dễ so với lớp thì ghi ngắn lí do.")
    parts = []
    if passage:
        parts.append(f"BÀI ĐỌC «{passage['title']}»:\n{passage['text']}\n")
    for slot, it in qs:
        if slot["kind"] == "mcq":
            opts = "\n".join(f"{LETTERS[i]}. {o}" for i, o in enumerate(it["options"]))
            parts.append(f"[{slot['id']}] (trắc nghiệm) {it['text']}\n{opts}")
        else:
            unit = f" (đơn vị: {it['unit']})" if it.get("unit") else ""
            parts.append(f"[{slot['id']}] (điền số{unit}) {it['text']}")
    data = _call("CHALLENGE", system, "\n\n".join(parts), VERIFY_SCHEMA, min(800 + 350 * len(qs), 6000))
    out = {}
    for a in data.get("answers") or []:
        out[str(a.get("id") or "").strip()] = (str(a.get("answer") or "").strip(),
                                               str(a.get("problem") or "").strip())
    return out


def _agrees(slot: dict, it: dict, checked: tuple[str, str] | None) -> bool:
    if not checked:
        return False
    ans, problem = checked
    if problem:
        return False
    if slot["kind"] == "mcq":
        return _letter(ans, it["options"]) == it["answer"]
    v = vn.numeric_value(ans)
    return v is not None and vn.same_number(v, it["value"])


# ------------------------------------------------------------------ câu dự phòng do máy sinh (Toán)
def _arith_mcq(bp: Blueprint, slot: dict, r: random.Random) -> dict:
    q, a = arith.make(bp.grade, bp.term, 1, seed=r.randint(0, 10 ** 9))[0]
    val = vn.numeric_value(a) or a
    wrong: list[str] = []
    try:
        base = float(val.replace(",", ".")) if "/" not in val else None
    except ValueError:
        base = None
    if base is not None:
        dec = "," in a
        step = 0.1 if dec else (10 if base >= 100 else 1)
        for d in (1, -1, 2, -2, 10, -10, 3):
            w = round(base + d * step, 2)
            s = arith.fmt(arith.Decimal(str(w))) if dec else arith.fmt(int(w))
            if w >= 0 and s != a and s not in wrong:
                wrong.append(s)
            if len(wrong) == 3:
                break
    while len(wrong) < 3:
        wrong.append(f"{a} + {len(wrong) + 1}")
    opts = wrong[:3] + [a]
    r.shuffle(opts)
    letter = LETTERS[opts.index(a)]
    return {"text": f"Kết quả của phép tính {q} là:", "options": opts, "answer": letter, "accept": [letter],
            "unit": "", "rubric": "", "explain": f"{q} = {a}.", "machine": True}


def _arith_number(bp: Blueprint, r: random.Random, label: str = "Tính") -> dict:
    q, a = arith.make(bp.grade, bp.term, 1, seed=r.randint(0, 10 ** 9))[0]
    val = vn.numeric_value(a) or a
    return {"text": f"{label}: {q}", "options": [], "answer": a, "value": val, "accept": [val], "unit": "",
            "rubric": "", "explain": f"{q} = {a}.", "machine": True}


# ------------------------------------------------------------------ ghép đề
def generate(subject: str, grade: int, term: str, seed: int | None = None) -> dict:
    """Trả {"public": đề cho app (không đáp án), "key": đáp án theo id câu, "stats": số liệu đo}."""
    bp = B.get(subject, grade, term)
    seed = seed if seed is not None else secrets.randbelow(10 ** 9)
    r = random.Random(seed)
    t0 = time.perf_counter()
    plan = _plan(bp)
    items: dict[str, dict] = {}

    # câu tính do máy sinh
    arith_slots = [s for s in plan if s["kind"] == "arith"]
    if arith_slots:
        label = arith_slots[0]["hint"] or "Tính"
        for s, (q, a) in zip(arith_slots, arith.make(grade, term, len(arith_slots), seed=seed)):
            items[s["id"]] = {"text": f"{label}: {q}", "options": [], "answer": a, "value": vn.numeric_value(a) or a,
                              "accept": [vn.numeric_value(a) or a], "unit": "", "rubric": "",
                              "explain": f"{q} = {a}.", "machine": True}

    # vòng 1: AI soạn các cụm song song (phần đọc hiểu trước – các cụm còn lại không phụ thuộc)
    chunks = _chunks(bp, plan)
    # các cụm soạn song song không biết nhau → chia mảng kiến thức cho từng cụm: đề không trùng ý, phủ rộng chương trình
    topics = [t.strip() for t in bp.topics.split(";") if t.strip()]
    r.shuffle(topics)
    free = [slots for pi, slots in chunks if not bp.parts[pi].reading]
    if len(free) >= 2 and len(topics) >= 2:
        for ci, slots in enumerate(free):
            mine = topics[ci::len(free)] or topics[ci % len(topics):][:1]
            others = [t for t in topics if t not in mine]
            for s in slots:
                s["focus"], s["others"] = "; ".join(mine), "; ".join(others) or "(không có)"
    passage: dict | None = None
    futs = [(pi, slots, _submit(_generate_chunk, bp, pi, slots, r.randint(0, 10 ** 9), None, []))
            for pi, slots in chunks]
    errors = 0
    for pi, slots, f in futs:
        try:
            p, got = f.result(timeout=90)
        except (ProviderError, ValueError, FutTimeout) as e:
            log.warning("soạn đề lỗi (phần %s): %s", pi, e)
            errors += 1
            continue
        if p:
            passage = p
        items.update(got)
    t_gen = time.perf_counter() - t0

    reading_needed = any(p.reading for p in bp.parts)
    if reading_needed and not passage:
        # không có bài đọc thì các câu đọc hiểu vô nghĩa → soạn lại cả phần đọc hiểu
        for pi, slots in chunks:
            if bp.parts[pi].reading:
                for s in slots:
                    items.pop(s["id"], None)

    stats = {"seed": seed, "gen_s": round(t_gen, 1), "gen_errors": errors, "failed_first": 0, "regen": 0,
             "fallback": 0, "accept_both": 0}

    def to_check(ids: set[str] | None = None) -> list[tuple[dict, dict]]:
        return [(s, items[s["id"]]) for s in plan
                if s["kind"] in ("mcq", "number") and s["id"] in items and not items[s["id"]].get("machine")
                and (ids is None or s["id"] in ids)]

    def run_verify(qs: list[tuple[dict, dict]]) -> dict[str, tuple[str, str]]:
        try:
            return _verify(bp, qs, passage)
        except (ProviderError, ValueError) as e:
            log.warning("kiểm tra đáp án lỗi: %s", e)
            return {}

    # vòng 2: giải độc lập để kiểm tra đáp án
    t1 = time.perf_counter()
    checked = run_verify(to_check())
    bad: dict[str, str] = {}
    for s, it in to_check():
        if not _agrees(s, it, checked.get(s["id"])):
            c = checked.get(s["id"])
            bad[s["id"]] = (c[1] if c and c[1] else f"đáp án lệch ({it['answer']} ≠ {c[0] if c else '?'})")
    missing = [s for s in plan if s["kind"] != "arith" and s["id"] not in items]
    stats["failed_first"] = len(bad)
    stats["missing_first"] = len(missing)
    t_verify = time.perf_counter() - t1

    # vòng 3: soạn lại câu sai / thiếu rồi kiểm tra lại (thiếu tiếp → thử thêm một vòng nữa)
    redo = {s["id"] for s in missing} | set(bad)
    first_checked = dict(checked)
    t2 = time.perf_counter()
    for rnd in range(2):
        if not redo:
            break
        old = {i: dict(items[i]) for i in redo if i in items}
        futs = []
        for pi, slots in chunks:
            ss = [s for s in slots if s["id"] in redo]
            if not ss:
                continue
            avoid = [f"{old[s['id']]['text'][:160]} ({bad.get(s['id'], '')[:80]})" for s in ss if s["id"] in old]
            reading = bp.parts[pi].reading
            futs.append((reading, _submit(_generate_chunk, bp, pi, ss, r.randint(0, 10 ** 9),
                                          passage if reading else None, avoid)))
        for reading, f in futs:
            try:
                p, got = f.result(timeout=90)
            except (ProviderError, ValueError, FutTimeout) as e:
                log.warning("soạn lại lỗi (vòng %d): %s", rnd + 1, e)
                continue
            if reading and passage is None:
                if not p:
                    continue  # vẫn không có bài đọc → câu đọc hiểu bỏ, vòng sau thử lại
                passage = p
            items.update(got)
            stats["regen"] += len(got)
        qs = [(s, it) for s, it in to_check(redo) if it != old.get(s["id"])]
        checked2 = run_verify(qs) if qs else {}
        still: set[str] = set()
        for s in plan:
            sid = s["id"]
            if sid not in redo:
                continue
            it = items.get(sid)
            changed = it is not None and it != old.get(sid)
            if changed and (s["kind"] == "text" or _agrees(s, it, checked2.get(sid))):
                continue
            if subject == "math" and s["kind"] in ("mcq", "number"):
                items[sid] = _arith_mcq(bp, s, r) if s["kind"] == "mcq" else _arith_number(bp, r)
                stats["fallback"] += 1
                continue
            if it is None:
                still.add(sid)  # không soạn được → thử vòng sau; hết vòng thì bỏ câu, chia lại điểm
                continue
            # môn khác: giữ câu và chấp nhận cả đáp án của người kiểm tra (bé không bị chấm oan)
            c = checked2.get(sid) or first_checked.get(sid)
            if c and s["kind"] == "mcq":
                alt = _letter(c[0], it["options"])
                if alt and alt not in it["accept"]:
                    it["accept"].append(alt)
                    stats["accept_both"] += 1
            elif c and s["kind"] == "number":
                v = vn.numeric_value(c[0])
                if v and not any(vn.same_number(v, a) for a in it["accept"]):
                    it["accept"].append(v)
                    stats["accept_both"] += 1
        redo, bad = still, {}
    if stats["regen"] or stats["fallback"]:
        stats["regen_s"] = round(time.perf_counter() - t2, 1)
    stats["verify_s"] = round(t_verify, 1)

    exam = _assemble(bp, plan, items, passage, seed)
    stats["dropped"] = sum(1 for s in plan if s["id"] not in items)
    stats["total_s"] = round(time.perf_counter() - t0, 1)
    exam["public"]["stats"] = {k: stats[k] for k in ("total_s",)}
    exam["stats"] = stats
    return exam


def _assemble(bp: Blueprint, plan: list[dict], items: dict[str, dict], passage: dict | None, seed: int) -> dict:
    """Ghép đề; câu nào không soạn được thì bỏ và chia điểm của nó cho các câu cùng phần (tổng vẫn 10)."""
    exam_id = "ex_" + secrets.token_urlsafe(9)
    parts_out, key = [], {}
    for pi, part in enumerate(bp.parts):
        slots = [s for s in plan if s["part"] == pi]
        have = [s for s in slots if s["id"] in items]
        if not have:
            continue
        lost = sum(s["points"] for s in slots if s["id"] not in items)
        # chia theo bội 0,25 điểm; phần dư cho câu cuối (khó nhất) → tổng vẫn đúng 10
        extra = int(lost / len(have) * 4) / 4 if lost else 0.0
        rest = round(lost - extra * len(have), 2)
        qs = []
        for n, s in enumerate(have):
            it = items[s["id"]]
            kind = "number" if s["kind"] == "arith" else s["kind"]
            pts = round(s["points"] + extra + (rest if n == len(have) - 1 else 0), 2)
            qs.append({"id": s["id"], "kind": kind, "level": s["level"], "points": pts, "text": it["text"],
                       "options": it["options"], "unit": it.get("unit", "")})
            key[s["id"]] = {"kind": kind, "answer": it["answer"], "accept": it["accept"], "explain": it["explain"],
                            "rubric": it.get("rubric", ""), "points": pts, "level": s["level"], "text": it["text"],
                            "options": it["options"], "unit": it.get("unit", "")}
        parts_out.append({"title": part.title, "intro": part.intro, "reading": part.reading, "questions": qs})
    # đánh lại số câu liên tục 1..N
    n = 0
    for p in parts_out:
        for q in p["questions"]:
            n += 1
            q["no"] = n
    public = {
        "id": exam_id, "subject": bp.subject, "grade": bp.grade, "term": bp.term,
        "title": f"Đề kiểm tra {B.SUBJECTS[bp.subject]} lớp {bp.grade} – {B.TERMS[bp.term]}",
        "minutes": bp.minutes, "passage": passage, "parts": parts_out,
        "notes": _notes(bp),
    }
    return {"public": public, "key": key}


def _notes(bp: Blueprint) -> list[str]:
    n = ["Đề theo cấu trúc kiểm tra định kì Thông tư 27/2020/TT-BGDĐT: câu hỏi Mức 1 – 2 – 3, thang điểm 10."]
    if bp.subject == "vietnamese":
        n.append("Bài kiểm tra thật còn phần Đọc thành tiếng và Viết (chính tả, tập làm văn) – bé luyện cùng bố mẹ, "
                 "thầy cô nhé.")
    if bp.subject == "english":
        n.append("Bài kiểm tra thật thường có thêm phần Nghe và Nói.")
    return n


def public_view(exam: dict) -> dict[str, Any]:
    return exam["public"]
