"""Chấm bài thi: trắc nghiệm / điền số chấm bằng máy (tức thì); tự luận chấm bằng AI theo đáp án mẫu + tiêu chí.

Điểm theo TT27: thang 10; điểm bài kiểm tra làm tròn thành số nguyên (0,5 làm tròn lên), không cho điểm 0.
"""
from __future__ import annotations

import logging
import math
from fractions import Fraction
from typing import Any

from ..pipeline import vn_numbers as vn
from ..pipeline.jsonutil import parse_json
from ..providers import router
from ..providers.base import ProviderError

log = logging.getLogger("cutomo.exam")
LETTERS = "ABCD"

_S = {"type": "string"}
GRADE_SCHEMA = {
    "type": "object", "additionalProperties": False, "required": ["grades"],
    "properties": {"grades": {"type": "array", "items": {
        "type": "object", "additionalProperties": False, "required": ["id", "points", "feedback"],
        "properties": {"id": _S, "points": {"type": "number"}, "feedback": _S}}}},
}


def _frac(s: str) -> Fraction | None:
    try:
        return Fraction(s.replace(",", "."))
    except (ValueError, ZeroDivisionError):
        return None


def number_ok(child: str, accept: list[str]) -> bool:
    """Bé nhập một số; đúng nếu bằng đáp án. Phân số: chấp nhận dạng khác chỉ khi bé đã rút gọn tối giản."""
    v = vn.numeric_value(child or "")
    if v is None:
        return False
    for a in accept:
        if v == a:
            return True
        fa, fv = _frac(a), _frac(v)
        if fa is None or fv is None or fa != fv:
            continue
        if "/" in v:
            n, _, d = v.partition("/")
            try:
                if math.gcd(int(n), int(d)) != 1:
                    continue  # 6/8 khi đáp án 3/4 → chưa rút gọn
            except ValueError:
                continue
        return True
    return False


def official(raw: float) -> int:
    """Điểm ghi sổ: làm tròn 0,5 lên, tối thiểu 1 (TT27 không cho điểm 0)."""
    return max(1, min(10, int(math.floor(raw + 0.5))))


def stars(raw: float) -> int:
    return 3 if raw >= 9 else 2 if raw >= 7 else 1 if raw >= 5 else 0


def _display(k: dict) -> str:
    if k["kind"] == "mcq":
        i = LETTERS.index(k["answer"])
        return f"{k['answer']}. {k['options'][i]}"
    if k["kind"] == "number":
        return (k["answer"] + (" " + k["unit"] if k.get("unit") else "")).strip()
    return k["answer"]


def _grade_text(stored: dict, todo: list[tuple[str, dict, str]]) -> dict[str, tuple[float, str]]:
    """todo: [(id, khóa, bài của bé)] → {id: (điểm, nhận xét)} – một lần gọi AI cho mọi câu tự luận."""
    pub = stored["public"]
    english = pub["subject"] == "english"
    system = ("Bạn là giáo viên tiểu học Việt Nam chấm bài tự luận của học sinh lớp "
              f"{pub['grade']} môn {pub['title'].split(' lớp')[0].replace('Đề kiểm tra ', '')}. Chấm công bằng, "
              "khuyến khích: chấp nhận cách diễn đạt khác đáp án mẫu nếu đúng ý; lỗi chính tả nhỏ không trừ điểm "
              "(trừ khi câu hỏi kiểm tra chính tả); bài để trống hoặc lạc đề được 0 điểm. Điểm là bội số của 0,25, "
              "không vượt quá điểm tối đa của câu. feedback: 1 câu nhận xét ngắn, thân thiện, xưng \"thầy\", gọi học sinh là \"em\""
              + (" (viết bằng tiếng Việt)" if english else "") + ".")
    lines = []
    if pub.get("passage"):
        lines.append(f"BÀI ĐỌC «{pub['passage']['title']}»:\n{pub['passage']['text']}\n")
    for qid, k, child in todo:
        lines.append(f"[{qid}] Câu hỏi ({k['points']:g} điểm): {k['text']}\nĐáp án mẫu: {k['answer']}\n"
                     f"Tiêu chí: {k.get('rubric') or 'đúng ý đáp án mẫu'}\nBài làm của học sinh: {child}")
    provider, model = router.get("SOLVER")
    raw = provider.complete(system, "\n\n".join(lines), model=model, role="EXAMGRADE", max_tokens=1500,
                            temperature=0, json_schema=GRADE_SCHEMA, effort="low")
    out = {}
    for g in parse_json(raw).get("grades") or []:
        qid = str(g.get("id") or "").strip()
        k = next((k for i, k, _ in todo if i == qid), None)
        if not k:
            continue
        try:
            p = float(g.get("points") or 0)
        except (TypeError, ValueError):
            p = 0.0
        p = max(0.0, min(float(k["points"]), round(p * 4) / 4))
        out[qid] = (p, str(g.get("feedback") or "").strip()[:240])
    return out


def grade(stored: dict, answers: dict[str, str]) -> dict[str, Any]:
    key: dict[str, dict] = stored["key"]
    pub = stored["public"]
    results: dict[str, dict] = {}
    todo = []
    for part in pub["parts"]:
        for q in part["questions"]:
            qid = q["id"]
            k = key[qid]
            child = str(answers.get(qid) or "").strip()[:600]
            r = {"id": qid, "no": q["no"], "kind": k["kind"], "level": k["level"], "points": k["points"],
                 "got": 0.0, "correct": False, "child": child, "answer": _display(k), "explain": k["explain"],
                 "feedback": "", "blank": not child}
            if child and k["kind"] == "mcq":
                r["correct"] = child[:1].upper() in k["accept"]
            elif child and k["kind"] == "number":
                r["correct"] = number_ok(child, k["accept"])
            elif child:
                todo.append((qid, k, child))
            if r["correct"]:
                r["got"] = k["points"]
            results[qid] = r
    if todo:
        got: dict[str, tuple[float, str]] = {}
        for attempt in range(2):
            try:
                got = _grade_text(stored, todo)
                break
            except (ProviderError, ValueError) as e:
                log.warning("chấm tự luận lỗi (lần %d): %s", attempt + 1, e)
        for qid, k, _ in todo:
            r = results[qid]
            if qid in got:
                r["got"], r["feedback"] = got[qid]
                r["correct"] = r["got"] >= k["points"] - 1e-9
                r["partial"] = 0 < r["got"] < k["points"]
            else:
                r["ungraded"] = True
                r["feedback"] = "Thầy chưa chấm được câu này – em nhờ bố mẹ xem giúp nhé."
    raw = round(sum(r["got"] for r in results.values()), 2)
    levels = {}
    for r in results.values():
        lv = levels.setdefault(str(r["level"]), {"got": 0.0, "max": 0.0})
        lv["got"] = round(lv["got"] + r["got"], 2)
        lv["max"] = round(lv["max"] + r["points"], 2)
    qs = sorted(results.values(), key=lambda r: r["no"])
    return {
        "exam_id": pub["id"], "score": raw, "official": official(raw), "stars": stars(official(raw)),
        "levels": levels,
        "correct": sum(1 for r in qs if r["correct"]), "total": len(qs), "questions": qs,
    }
