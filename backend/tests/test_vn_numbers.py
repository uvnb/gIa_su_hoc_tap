import pytest

from app.pipeline import vn_numbers as vn


@pytest.mark.parametrize("text,expected", [
    ("mười hai", "12"),
    ("Lan có mười hai cái kẹo", "lan có 12 cái kẹo"),
    ("hai mươi lăm", "25"),
    ("hai lăm", "25"),
    ("hai mươi mốt", "21"),
    ("năm mươi tư", "54"),
    ("mười lăm", "15"),
    ("một trăm linh năm", "105"),
    ("một trăm không năm", "105"),
    ("ba nghìn hai trăm", "3200"),
    ("hai chục", "20"),
    ("một hai ba", "1 2 3"),
    ("bạn có biết không", "bạn có biết không"),  # "không" đứng một mình không phải số
    ("thứ tư", "thứ tư"),
])
def test_words_to_digits(text, expected):
    assert vn.words_to_digits(text) == expected


@pytest.mark.parametrize("text,expected", [
    ("12 cái kẹo", ["12"]),
    ("2,5 kg và 1.000 đồng", ["2.5", "1000"]),
    ("3/4 cái bánh", ["3/4"]),
    ("mười hai cái", ["12"]),
    ("7 + 5 = ?", ["7", "5"]),
])
def test_extract_numbers(text, expected):
    assert vn.extract_numbers(text) == expected


def test_numeric_value_and_same_number():
    assert vn.numeric_value("12 cái kẹo") == "12"
    assert vn.numeric_value("sách") is None
    assert vn.same_number("0.5", "1/2")
    assert vn.same_number("2.50", "2.5")
    assert not vn.same_number("12", "21")


@pytest.mark.parametrize("text,expected", [
    ("1 863 m²", ["1863"]),                 # cách hàng nghìn bằng khoảng trắng
    ("2 851,875 kg", ["2851.875"]),
    ("Có 1 250 kg gạo, bán 3/5", ["1250", "3/5"]),
    ("1863m2", ["1863"]),                   # m2 = mét vuông, không phải số 2
    ("diện tích 84 cm2 và 5 dm3", ["84", "5"]),
    ("5 x 2", ["5", "2"]),                  # không gộp nhầm
    ("lớp 4, 125 bạn", ["4", "125"]),
    ("12 000 đồng", ["12000"]),
])
def test_so_co_khoang_trang_va_don_vi_mu(text, expected):
    assert vn.extract_numbers(text) == expected
