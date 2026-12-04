"""Luyện thi – lấy đề (kho đề dùng lại hoặc soạn mới) và chấm bài."""
from __future__ import annotations

import logging
import threading
from typing import Any

from pydantic import BaseModel, Field

from .. import store
from . import blueprints as B
from . import generator, grader

log = logging.getLogger("cutomo.exam")

_SUBJ = "^(" + "|".join(B.SUBJECTS) + ")$"
_TERM = "^(" + "|".join(B.TERMS) + ")$"


class ExamNewRequest(BaseModel):
    device_id: str = Field("", max_length=64)
    grade: int = Field(..., ge=1, le=5)
    subject: str = Field(..., pattern=_SUBJ)
    term: str = Field(..., pattern=_TERM)
    fresh: bool = False  # True: bỏ qua kho, soạn đề mới


class ExamSubmitRequest(BaseModel):
    exam_id: str = Field(..., max_length=40)
    device_id: str = Field("", max_length=64)
    answers: dict[str, str] = Field(default_factory=dict)
    seconds: int = Field(0, ge=0, le=6 * 3600)


def kind_of(subject: str, grade: int, term: str) -> str:
    return f"{subject}-{grade}-{term}"


# một máy chỉ soạn một đề mỗi lúc (bé bấm liên tục / app tải trước + bé bấm cùng lúc)
_busy: dict[str, threading.Lock] = {}
_busy_guard = threading.Lock()


def _lock_for(key: str) -> threading.Lock:
    with _busy_guard:
        return _busy.setdefault(key, threading.Lock())


def new_exam(req: ExamNewRequest) -> dict[str, Any]:
    B.get(req.subject, req.grade, req.term)  # ValueError nếu lớp đó không có bài kiểm tra này
    kind = kind_of(req.subject, req.grade, req.term)
    dev = req.device_id or "anon"
    with _lock_for(dev + "|" + kind):
        if not req.fresh:
            seen = store.exam_seen(dev) if req.device_id else set()
            for eid in store.exam_pool(kind):
                if eid in seen:
                    continue
                ex = store.exam_get(eid)
                if ex:
                    if req.device_id:
                        store.exam_mark_seen(dev, eid)
                    return dict(ex["public"], from_pool=True)
        ex = generator.generate(req.subject, req.grade, req.term)
        if ex["stats"].get("dropped"):
            # AI trục trặc làm thiếu câu → soạn lại cả đề một lần, lấy đề đủ câu hơn
            log.warning("đề %s thiếu %s câu → soạn lại", kind, ex["stats"]["dropped"])
            ex2 = generator.generate(req.subject, req.grade, req.term)
            if ex2["stats"].get("dropped", 0) < ex["stats"]["dropped"]:
                ex = ex2
        pub = ex["public"]
        n_q = sum(len(p["questions"]) for p in pub["parts"])
        log.info("đề mới %s %s: %s câu, %s", kind, pub["id"], n_q, ex["stats"])
        if n_q < 4:
            raise RuntimeError("AI chưa soạn được đề")
        if not ex["stats"].get("dropped"):  # chỉ đề đủ câu mới vào kho dùng lại
            store.exam_put(pub["id"], kind, {"public": pub, "key": ex["key"], "stats": ex["stats"]})
        else:
            store.exam_put(pub["id"], "incomplete-" + kind, {"public": pub, "key": ex["key"], "stats": ex["stats"]})
        if req.device_id:
            store.exam_mark_seen(dev, pub["id"])
        return dict(pub, from_pool=False)


def submit(req: ExamSubmitRequest) -> dict[str, Any] | None:
    ex = store.exam_get(req.exam_id)
    if not ex:
        return None
    answers = {k[:12]: str(v)[:600] for k, v in list(req.answers.items())[:60]}
    out = grader.grade(ex, answers)
    out["seconds"] = req.seconds
    return out
