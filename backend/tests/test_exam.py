"""📝 Luyện thi: ma trận đề TT27, phép tính máy sinh, sinh đề + kiểm tra đáp án, chấm bài, API."""
import re
from decimal import Decimal
from fractions import Fraction

import pytest

from app.exam import arith, generator, grader
from app.exam import blueprints as B
from tests.conftest import HEADERS


# ------------------------------------------------------------------ ma trận đề
def _all_blueprints():
    for g in range(1, 6):
        for s in B.SUBJECTS:
            for t in B.available_terms(s, g):
                yield B.get(s, g, t)


def test_moi_de_tong_10_diem_du_3_muc():
    bps = list(_all_blueprints())
    assert len(bps) == 42
    for bp in bps:
        assert B.total_points(bp) == 10, (bp.subject, bp.grade, bp.term)
        assert {i.level for p in bp.parts for i in p.items} == {1, 2, 3}
        assert 35 <= bp.minutes <= 40 and bp.topics
        if any(p.reading for p in bp.parts):
            assert bp.passage_words[0] > 0


def test_mon_theo_lop_dung_tt27():
    assert [c["subject"] for c in B.catalog(1)] == ["math", "vietnamese"]
    assert [c["subject"] for c in B.catalog(3)] == ["math", "vietnamese", "english"]
    c5 = {c["subject"]: [t["id"] for t in c["terms"]] for c in B.catalog(5)}
    assert c5["math"] == ["giua_hk1", "cuoi_hk1", "giua_hk2", "cuoi_hk2"]  # lớp 4–5 có giữa kì Toán, TV
    assert c5["science"] == ["cuoi_hk1", "cuoi_hk2"] and "history_geo" in c5
    with pytest.raises(ValueError):
        B.get("english", 2, "cuoi_hk1")
    with pytest.raises(ValueError):
        B.get("math", 3, "giua_hk1")


# ------------------------------------------------------------------ phép tính máy sinh
def _num(s: str):
    return Decimal(s.replace(" ", "").replace(",", "."))


def _calc(x, op, y):
    return x + y if op == "+" else x - y if op == "–" else x * y if op == "×" else x / y


@pytest.mark.parametrize("grade,term", [(g, t) for g in range(1, 6) for t in B.available_terms("math", g)])
def test_phep_tinh_dung_va_dung_pham_vi(grade, term):
    for seed in range(30):
        for q, a in arith.make(grade, term, 4, seed=seed):
            x, op, y = re.match(r"^([\d ,]+) ([+–×:]) ([\d ,]+)$", q).groups()
            x, y = _num(x), _num(y)
            want = _calc(x, op, y)
            assert _num(a) == want, (q, a)
            assert want >= 0 and (op != ":" or want == want.to_integral_value() or grade == 5)
            if grade == 1:
                assert want <= (10 if term == "cuoi_hk1" else 99) and op in "+–"
            if grade == 2 and term == "cuoi_hk1":
                assert max(x, y, want) <= 100


def test_viet_so_kieu_viet_nam():
    assert arith.fmt(1117437) == "1 117 437" and arith.fmt(4851) == "4851"
    assert arith.fmt(Decimal("882.420")) == "882,42"


# ------------------------------------------------------------------ AI giả lập
class FakeAI:
    """Soạn đề theo đúng slot được yêu cầu; [wrong_verify]: id câu mà người kiểm tra ra đáp án khác."""

    def __init__(self, wrong_verify=(), regen_still_wrong=True):
        self.wrong = set(wrong_verify)
        self.regen_still_wrong = regen_still_wrong
        self.calls = []

    def __call__(self, role, system, user, schema, max_tokens):
        self.calls.append(user)
        if schema is generator.GEN_SCHEMA:
            items = []
            for no, kind in re.findall(r"slot (\d+) \(Câu \d+\): (trắc nghiệm|điền đáp số|tự luận)", user):
                k = {"trắc nghiệm": "mcq", "điền đáp số": "number", "tự luận": "text"}[kind]
                items.append({"slot": int(no), "question": f"Câu {no}. Câu hỏi số {no} {'(soạn lại)' if 'bị loại' in user else ''}?",
                              "options": ["mười", "mười một", "mười hai", "mười ba"] if k == "mcq" else [],
                              "solution": "…", "answer": {"mcq": "B", "number": "12", "text": "Câu mẫu."}[k],
                              "unit": "cm" if k == "number" else "", "explain": "Vì vậy.",
                              "rubric": "đúng ý" if k == "text" else ""})
            passage = ""
            if "Viết MỘT bài đọc" in user:
                passage = " ".join(["chữ"] * 150)
            return {"passage_title": "Bài đọc" if passage else "", "passage": passage, "items": items}
        out = []
        regen = len([c for c in self.calls if "bị loại" in c]) > 0
        for qid, kind in re.findall(r"\[(q\d+)\] \((trắc nghiệm|điền số)", user):
            wrong = qid in self.wrong and (not regen or self.regen_still_wrong)
            out.append({"id": qid, "work": "", "problem": "",
                        "answer": ("C" if wrong else "B") if kind == "trắc nghiệm" else ("13" if wrong else "12")})
        return {"answers": out}


def test_sinh_de_toan_dung_khung_va_khong_lo_dap_an(monkeypatch):
    fake = FakeAI()
    monkeypatch.setattr(generator, "_call", fake)
    ex = generator.generate("math", 4, "cuoi_hk1", seed=1)
    pub = ex["public"]
    qs = [q for p in pub["parts"] for q in p["questions"]]
    assert len(qs) == 16 and [q["no"] for q in qs] == list(range(1, 17))
    assert round(sum(q["points"] for q in qs), 2) == 10
    assert not re.match(r"^Câu \d", qs[0]["text"])  # bỏ "Câu 1." thừa
    assert "answer" not in str(pub["parts"]) and "accept" not in str(pub["parts"])
    calc = [q for q in qs if q["text"].startswith("Đặt tính")]
    assert len(calc) == 4 and all(ex["key"][q["id"]]["kind"] == "number" for q in calc)
    assert ex["stats"]["failed_first"] == 0 and ex["stats"]["fallback"] == 0
    assert len(fake.calls) == 4  # 3 cụm soạn (≤4 câu/cụm) + 1 lần kiểm tra


def test_toan_dap_an_lech_thi_soan_lai_roi_thay_bang_cau_may_tinh(monkeypatch):
    monkeypatch.setattr(generator, "_call", FakeAI(wrong_verify={"q2", "q14"}))
    ex = generator.generate("math", 3, "cuoi_hk1", seed=2)
    st = ex["stats"]
    assert st["failed_first"] == 2 and st["regen"] == 2 and st["fallback"] == 2
    k2, k14 = ex["key"]["q2"], ex["key"]["q14"]
    assert k2["kind"] == "mcq" and k2["text"].startswith("Kết quả của phép tính")
    i = "ABCD".index(k2["answer"])
    q = re.search(r"phép tính (.+) là:", k2["text"]).group(1)
    x, op, y = re.match(r"^([\d ,]+) ([+–×:]) ([\d ,]+)$", q).groups()
    want = _calc(_num(x), op, _num(y))
    assert _num(k2["options"][i]) == want and len(set(k2["options"])) == 4
    assert k14["kind"] == "number" and k14["text"].startswith("Tính")


def test_soan_lai_thanh_cong_thi_giu_cau_moi(monkeypatch):
    monkeypatch.setattr(generator, "_call", FakeAI(wrong_verify={"q3"}, regen_still_wrong=False))
    ex = generator.generate("vietnamese", 3, "cuoi_hk2", seed=3)
    assert ex["stats"]["regen"] == 1 and ex["stats"]["fallback"] == 0 and ex["stats"]["accept_both"] == 0
    assert "(soạn lại)" in ex["key"]["q3"]["text"]
    assert ex["public"]["passage"]["title"] == "Bài đọc"


def test_mon_khac_lech_mai_thi_chap_nhan_ca_hai(monkeypatch):
    monkeypatch.setattr(generator, "_call", FakeAI(wrong_verify={"q1"}))
    ex = generator.generate("science", 5, "cuoi_hk1", seed=4)
    assert ex["key"]["q1"]["accept"] == ["B", "C"] and ex["stats"]["accept_both"] == 1


# ------------------------------------------------------------------ chấm bài
def test_cham_so_va_phan_so():
    assert grader.number_ok("12", ["12"]) and grader.number_ok("12 cm", ["12"])
    assert grader.number_ok("1 117 437", ["1117437"]) and grader.number_ok("2,5", ["2.5"])
    assert grader.number_ok("3/4", ["3/4"]) and not grader.number_ok("6/8", ["3/4"])  # chưa rút gọn
    assert grader.number_ok("3/4", ["6/8"])
    assert not grader.number_ok("13", ["12"]) and not grader.number_ok("", ["12"])
    assert not grader.number_ok("12 hoặc 13", ["12"])


def test_diem_ghi_so_tt27():
    assert grader.official(7.5) == 8 and grader.official(7.25) == 7 and grader.official(0) == 1
    assert grader.official(10) == 10
    assert [grader.stars(x) for x in (9, 8.75, 7, 5, 4.75)] == [3, 2, 2, 1, 0]


def test_cham_ca_bai(monkeypatch):
    monkeypatch.setattr(generator, "_call", FakeAI())
    ex = generator.generate("vietnamese", 2, "cuoi_hk1", seed=5)
    stored = {"public": ex["public"], "key": ex["key"]}
    monkeypatch.setattr(grader, "_grade_text", lambda st, todo: {qid: (k["points"] / 2, "Gần đúng rồi con.")
                                                                 for qid, k, _ in todo})
    ans = {}
    for p in ex["public"]["parts"]:
        for q in p["questions"]:
            ans[q["id"]] = {"mcq": "B", "text": "Bài làm của con."}[q["kind"]]
    ans["q1"] = "A"  # sai một câu trắc nghiệm (1 điểm)
    r = grader.grade(stored, ans)
    # 7 câu trắc nghiệm đúng × 1 + 2 câu tự luận × 0,5 = 8
    assert r["score"] == 8 and r["official"] == 8 and r["stars"] == 2
    q1 = r["questions"][0]
    assert not q1["correct"] and q1["answer"] == "B. mười một" and q1["explain"]
    assert sum(v["max"] for v in r["levels"].values()) == 10
    tx = [q for q in r["questions"] if q["kind"] == "text"]
    assert all(q.get("partial") and q["feedback"] for q in tx)
    blank = grader.grade(stored, {})
    assert blank["score"] == 0 and blank["official"] == 1 and all(q["blank"] for q in blank["questions"])


# ------------------------------------------------------------------ API
def test_api_catalog_de_moi_kho_de_va_nop_bai(client, monkeypatch):
    fake = FakeAI()
    monkeypatch.setattr(generator, "_call", fake)
    monkeypatch.setattr(grader, "_grade_text", lambda st, todo: {})
    assert client.get("/v1/exam/catalog?grade=4").status_code in (401, 403)
    cat = client.get("/v1/exam/catalog?grade=4", headers=HEADERS).json()
    assert [s["subject"] for s in cat["subjects"]] == ["math", "vietnamese", "english", "science", "history_geo"]

    body = {"device_id": "dev-a", "grade": 4, "subject": "math", "term": "cuoi_hk1"}
    e1 = client.post("/v1/exam/new", json=body, headers=HEADERS).json()
    assert e1["from_pool"] is False and e1["minutes"] == 40 and "key" not in e1 and "stats" in e1
    n_calls = len(fake.calls)
    # máy khác: lấy ngay đề trong kho (không gọi AI)
    e2 = client.post("/v1/exam/new", json=dict(body, device_id="dev-b"), headers=HEADERS).json()
    assert e2["id"] == e1["id"] and e2["from_pool"] is True and len(fake.calls) == n_calls
    # cùng máy: đã làm đề đó → soạn đề mới
    e3 = client.post("/v1/exam/new", json=body, headers=HEADERS).json()
    assert e3["id"] != e1["id"] and e3["from_pool"] is False
    assert client.post("/v1/exam/new", json=dict(body, subject="english", grade=2),
                       headers=HEADERS).status_code == 400

    qs = [q for p in e1["parts"] for q in p["questions"]]
    ans = {q["id"]: ("B" if q["kind"] == "mcq" else "12") for q in qs}
    r = client.post("/v1/exam/submit", json={"exam_id": e1["id"], "device_id": "dev-a", "answers": ans,
                                             "seconds": 1500}, headers=HEADERS).json()
    calc = [q for q in r["questions"] if q["no"] in [x["no"] for x in qs if x["text"].startswith("Đặt tính")]]
    assert all(not q["correct"] for q in calc if q["answer"] != "12")
    assert r["seconds"] == 1500 and r["total"] == 16 and 0 <= r["score"] <= 10
    assert r["score"] == sum(q["got"] for q in r["questions"])
    assert client.post("/v1/exam/submit", json={"exam_id": "ex_khong_co", "answers": {}},
                       headers=HEADERS).status_code == 404


def test_xoa_may_xoa_ca_lich_su_de(client, monkeypatch):
    from app import store
    store.exam_mark_seen("dev-z", "ex_1")
    assert store.exam_seen("dev-z") == {"ex_1"}
    store.delete_child("dev-z", None)
    assert store.exam_seen("dev-z") == set()


class FlakyAI(FakeAI):
    """Lần soạn đầu của phần đọc hiểu không trả câu nào và không có bài đọc; các lần sau bình thường."""

    def __init__(self):
        super().__init__()
        self.reading_calls = 0

    def __call__(self, role, system, user, schema, max_tokens):
        if schema is generator.GEN_SCHEMA and "Viết MỘT bài đọc" in user:
            self.reading_calls += 1
            if self.reading_calls == 1:
                return {"passage_title": "", "passage": "", "items": []}
        return super().__call__(role, system, user, schema, max_tokens)


def test_thieu_bai_doc_thi_soan_lai_ca_bai_doc(monkeypatch):
    fake = FlakyAI()
    monkeypatch.setattr(generator, "_call", fake)
    ex = generator.generate("vietnamese", 3, "cuoi_hk1", seed=7)
    assert ex["stats"]["missing_first"] == 6 and ex["stats"]["dropped"] == 0
    assert ex["public"]["passage"] and len(ex["public"]["parts"][0]["questions"]) == 6
    assert fake.reading_calls == 2


def test_ai_hong_hai_vong_thi_bo_cau_va_chia_lai_diem(monkeypatch):
    class Broken(FakeAI):
        def __call__(self, role, system, user, schema, max_tokens):
            d = super().__call__(role, system, user, schema, max_tokens)
            if schema is generator.GEN_SCHEMA:
                d["items"] = [i for i in d["items"] if i["slot"] != 10]  # câu 10 không bao giờ soạn được
            return d

    monkeypatch.setattr(generator, "_call", Broken())
    ex = generator.generate("vietnamese", 3, "cuoi_hk1", seed=8)
    qs = [q for p in ex["public"]["parts"] for q in p["questions"]]
    assert ex["stats"]["dropped"] == 1 and len(qs) == 9
    assert round(sum(q["points"] for q in qs), 2) == 10  # điểm câu bỏ chia cho các câu cùng phần


def test_bo_ki_hieu_latex():
    p = generator._plain
    assert p(r"Số cây cam bằng \(\dfrac{3}{5}\) số cây xoài.") == "Số cây cam bằng 3/5 số cây xoài."
    assert p(r"Hỗn số \(3\dfrac{1}{4}\)") == "Hỗn số 3 và 1/4"
    assert p(r"12 \times 4 = 48 cm^2") == "12 × 4 = 48 cm²" and p(r"$\frac{1}{2}$ m^{3}") == "1/2 m³"
    assert p('Minh nói: "Chiều nay."') == 'Minh nói: "Chiều nay."'
    slot = {"kind": "mcq"}
    it = generator._clean_item(slot, {"question": r"Phân số nào bằng \(\dfrac{1}{2}\)?", "answer": "A",
                                      "options": [r"\(\dfrac{2}{4}\)", "1/3", "3/5", "4/6"], "explain": ""})
    assert it["text"] == "Phân số nào bằng 1/2?" and it["options"][0] == "2/4"


def test_loai_cau_co_hai_lua_chon_bang_nhau():
    mk = lambda opts: generator._clean_item({"kind": "mcq"}, {"question": "Rổ cam nặng bao nhiêu?", "answer": "B",
                                                              "options": opts, "explain": ""})
    assert mk(["5,07 kg", "5,7 kg", "5,007 kg", "5,70 kg"]) is None
    assert mk(["1/2", "2/4", "4/2", "8/4"]) is not None  # câu rút gọn phân số: khác dạng là khác lựa chọn
    assert mk(["1 000 m", "1000 m", "100 m", "10 m"]) is None
    assert mk(["5,07 kg", "5,7 kg", "5,007 kg", "57 kg"]) is not None
    assert mk(["Triều Lý", "Triều Trần", "Triều Lê sơ", "Triều Nguyễn"]) is not None
