"""Phép tính "Đặt tính rồi tính" do MÁY sinh – đúng phạm vi số từng lớp/kì, đáp án tính bằng máy (luôn đúng)."""
from __future__ import annotations

import random
from decimal import Decimal


def fmt(n: int | Decimal) -> str:
    """Viết số kiểu Việt Nam: 45 600 (cách hàng nghìn khi ≥ 10 000), 12,5 (dấu phẩy thập phân)."""
    if isinstance(n, Decimal):
        s = format(n.normalize(), "f")
        whole, _, frac = s.partition(".")
        return fmt(int(whole)) + ("," + frac if frac else "")
    s = str(abs(n))
    if abs(n) >= 10000:
        groups = []
        while s:
            groups.insert(0, s[-3:])
            s = s[:-3]
        s = " ".join(groups)
    return ("-" if n < 0 else "") + s


def _add_sub(r: random.Random, lo: int, hi: int, carry: bool, limit: int | None = None) -> tuple[str, str]:
    """Cộng/trừ hai số trong [lo, hi]; [limit]: kết quả không vượt quá (vd. "trong phạm vi 10")."""
    while True:
        a, b = r.randint(lo, hi), r.randint(lo, hi)
        if r.random() < 0.5:
            s = a + b
            if limit is not None and s > limit:
                continue
            has_carry = any(int(x) + int(y) >= 10 for x, y in zip(str(a)[::-1], str(b)[::-1]))
            if carry or not has_carry:
                return f"{fmt(a)} + {fmt(b)}", fmt(s)
        else:
            a, b = max(a, b), min(a, b)
            if a == b:
                continue
            has_borrow = any(int(x) < int(y) for x, y in zip(str(a)[::-1], str(b).zfill(len(str(a)))[::-1]))
            if carry or not has_borrow:
                return f"{fmt(a)} – {fmt(b)}", fmt(a - b)


def _mul(r: random.Random, lo: int, hi: int, m_lo: int, m_hi: int) -> tuple[str, str]:
    a, b = r.randint(lo, hi), r.randint(m_lo, m_hi)
    return f"{fmt(a)} × {fmt(b)}", fmt(a * b)


def _div(r: random.Random, q_lo: int, q_hi: int, d_lo: int, d_hi: int) -> tuple[str, str]:
    q, d = r.randint(q_lo, q_hi), r.randint(d_lo, d_hi)
    return f"{fmt(q * d)} : {fmt(d)}", fmt(q)


def _dec(r: random.Random, op: str) -> tuple[str, str]:
    a = Decimal(r.randint(105, 9999)) / Decimal(10 ** r.choice([1, 2]))
    b = Decimal(r.randint(11, 999)) / Decimal(10 ** r.choice([1, 2]))
    if op == "+":
        return f"{fmt(a)} + {fmt(b)}", fmt(a + b)
    if op == "-":
        a, b = max(a, b), min(a, b)
        return f"{fmt(a)} – {fmt(b)}", fmt(a - b)
    if op == "*":
        b = Decimal(r.randint(2, 99)) / Decimal(10 ** r.choice([0, 1]))
        return f"{fmt(a)} × {fmt(b)}", fmt(a * b)
    q = Decimal(r.randint(12, 999)) / Decimal(10)
    d = r.randint(2, 24)
    return f"{fmt(q * d)} : {d}", fmt(q)


def make(grade: int, term: str, n: int, seed: int | None = None) -> list[tuple[str, str]]:
    """n phép tính (đề, đáp án) đa dạng phép, đúng chương trình lớp [grade] tới kì [term]."""
    r = random.Random(seed)
    hk2 = term.endswith("hk2")
    plan: list = []
    if grade == 1:
        plan = ([lambda: _add_sub(r, 0, 10, False, 10)] * n if not hk2 else
                [lambda: _add_sub(r, 10, 99, False, 99)] * n)
    elif grade == 2:
        plan = ([lambda: _add_sub(r, 10, 99, True, 100)] * n if not hk2 else
                [lambda: _add_sub(r, 100, 999, True, 1000), lambda: _add_sub(r, 100, 999, True, 1000),
                 lambda: _mul(r, 2, 10, 2, 5), lambda: _div(r, 2, 10, 2, 5)])
    elif grade == 3:
        plan = ([lambda: _mul(r, 12, 99, 2, 9), lambda: _mul(r, 102, 499, 2, 6),
                 lambda: _div(r, 11, 99, 2, 9), lambda: _div(r, 101, 299, 2, 4)] if not hk2 else
                [lambda: _add_sub(r, 10000, 69999, True, 100000), lambda: _add_sub(r, 10000, 99999, True, 100000),
                 lambda: _mul(r, 1012, 19999, 2, 5), lambda: _div(r, 1012, 9999, 2, 9)])
    elif grade == 4:
        if term in ("giua_hk1", "cuoi_hk1"):
            plan = [lambda: _add_sub(r, 100000, 999999, True), lambda: _add_sub(r, 100000, 999999, True),
                    lambda: _mul(r, 10000, 99999, 2, 9), lambda: _div(r, 1000, 9999, 2, 9)]
        else:
            plan = [lambda: _add_sub(r, 100000, 999999, True), lambda: _mul(r, 102, 999, 12, 99),
                    lambda: _mul(r, 1012, 9999, 11, 99), lambda: _div(r, 101, 999, 12, 99)]
    else:
        if term == "giua_hk1":
            plan = [lambda: _add_sub(r, 1000, 99999, True), lambda: _mul(r, 102, 999, 12, 99),
                    lambda: _div(r, 101, 999, 12, 99), lambda: _dec(r, "+")]
        else:
            plan = [lambda: _dec(r, "+"), lambda: _dec(r, "-"), lambda: _dec(r, "*"), lambda: _dec(r, "/")]
    out, seen = [], set()
    i = 0
    while len(out) < n and i < n * 20:
        q, a = plan[len(out) % len(plan)]()
        i += 1
        if q not in seen:
            seen.add(q)
            out.append((q, a))
    return out
