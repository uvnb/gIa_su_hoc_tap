"""Đo thời gian từng bước trong một yêu cầu (gọi AI, đọc/ghi dữ liệu) → header `Server-Timing` + log.

Giúp biết chính xác chỗ nào làm Einstein trả lời chậm, kể cả khi chạy trên cloud.
"""
from __future__ import annotations

import contextlib
import functools
import time
from contextvars import ContextVar
from typing import Any, Callable

_spans: ContextVar[list[tuple[str, float, str]] | None] = ContextVar("cu_spans", default=None)


def begin() -> Any:
    return _spans.set([])


def end(token: Any) -> list[tuple[str, float, str]]:
    spans = _spans.get() or []
    _spans.reset(token)
    return spans


def record(name: str, seconds: float, desc: str = "") -> None:
    spans = _spans.get()
    if spans is not None:
        spans.append((name, seconds, desc))


@contextlib.contextmanager
def span(name: str, desc: str = ""):
    t = time.perf_counter()
    try:
        yield
    finally:
        record(name, time.perf_counter() - t, desc)


def timed(name: str) -> Callable:
    def deco(f: Callable) -> Callable:
        @functools.wraps(f)
        def wrapper(*a, **kw):
            with span(name):
                return f(*a, **kw)
        return wrapper
    return deco


def header(spans: list[tuple[str, float, str]], total: float) -> str:
    def ascii_only(x: str) -> str:  # header HTTP chỉ nhận ký tự ASCII
        return x.encode("ascii", "ignore").decode().replace('"', "")[:40]

    parts = [f'{ascii_only(n)};dur={s * 1000:.0f}' + (f';desc="{ascii_only(d)}"' if d else "") for n, s, d in spans[:20]]
    parts.append(f"total;dur={total * 1000:.0f}")
    return ", ".join(parts)
