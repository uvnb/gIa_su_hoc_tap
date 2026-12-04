"""Ma trận đề kiểm tra định kỳ tiểu học – theo Thông tư 27/2020/TT-BGDĐT.

TT27 (Điều 7): kiểm tra định kỳ cuối học kì I và cuối năm học cho mọi môn có bài kiểm tra (Toán, Tiếng Việt lớp 1–5;
Tiếng Anh, Khoa học, Lịch sử và Địa lí… lớp 3/4–5); lớp 4–5 có thêm giữa học kì I, giữa học kì II cho Toán và
Tiếng Việt. Đề gồm câu hỏi ở 3 MỨC:
  Mức 1 – nhận biết, nhắc lại kiến thức, kĩ năng đã học;
  Mức 2 – kết nối, sắp xếp kiến thức, kĩ năng để giải quyết vấn đề tương tự;
  Mức 3 – vận dụng giải quyết vấn đề mới, đưa ra phản hồi hợp lí.
Chấm thang điểm 10. Cấu trúc khung (trắc nghiệm + tự luận, số câu, điểm, thời gian 35–40 phút) theo các mẫu đề
phổ biến của các trường; nội dung theo yêu cầu cần đạt của Chương trình GDPT 2018 (sách KNTT / CTST / Cánh Diều).

Mỗi mục [Item]: loại câu, mức, điểm, gợi ý dạng câu. Máy tạo NỘI DUNG theo đúng khung → tổng điểm luôn = 10.
"""
from __future__ import annotations

from dataclasses import dataclass, field

TERMS = {
    "giua_hk1": "giữa học kì I",
    "cuoi_hk1": "cuối học kì I",
    "giua_hk2": "giữa học kì II",
    "cuoi_hk2": "cuối học kì II (cuối năm)",
}
SUBJECTS = {
    "math": "Toán",
    "vietnamese": "Tiếng Việt",
    "english": "Tiếng Anh",
    "science": "Khoa học",
    "history_geo": "Lịch sử và Địa lí",
}


@dataclass(frozen=True)
class Item:
    kind: str  # mcq | number | text | arith (phép tính máy tự sinh – đáp án luôn đúng)
    level: int  # 1 | 2 | 3
    points: float
    hint: str = ""  # dạng câu gợi ý cho người ra đề


@dataclass(frozen=True)
class Part:
    title: str
    intro: str
    items: tuple[Item, ...]
    reading: bool = False  # phần đọc hiểu: các câu hỏi hỏi về MỘT bài đọc chung


@dataclass(frozen=True)
class Blueprint:
    subject: str
    grade: int
    term: str
    minutes: int
    parts: tuple[Part, ...]
    topics: str
    passage_words: tuple[int, int] = (0, 0)  # bài đọc (Tiếng Việt / Tiếng Anh): số chữ tối thiểu–tối đa
    notes: list[str] = field(default_factory=list)


def _mcq(levels: list[int], pts: float, hint: str = "") -> tuple[Item, ...]:
    return tuple(Item("mcq", lv, pts, hint) for lv in levels)


# ------------------------------------------------------------------ nội dung từng kì (GDPT 2018)
MATH_TOPICS = {
    (1, "cuoi_hk1"): "các số đến 10; so sánh số; phép cộng, phép trừ trong phạm vi 10; hình vuông, hình tròn, "
                     "hình tam giác, hình chữ nhật; khối lập phương, khối hộp chữ nhật; vị trí trên-dưới, trái-phải",
    (1, "cuoi_hk2"): "các số đến 100 (chục, đơn vị); so sánh; cộng, trừ không nhớ trong phạm vi 100; độ dài, "
                     "xăng-ti-mét; xem đồng hồ giờ đúng; các ngày trong tuần; bài toán có lời văn một bước",
    (2, "cuoi_hk1"): "cộng, trừ có nhớ trong phạm vi 100; số hạng-tổng, số bị trừ-số trừ-hiệu; ki-lô-gam, lít; "
                     "ngày-giờ, xem lịch; điểm, đoạn thẳng, đường thẳng, đường gấp khúc; bài toán nhiều hơn, ít hơn",
    (2, "cuoi_hk2"): "phép nhân, phép chia, bảng nhân và chia 2, 5; các số đến 1000; cộng, trừ (có nhớ) trong phạm vi "
                     "1000; mét, đề-xi-mét, ki-lô-mét; khối trụ, khối cầu; thu thập, phân loại, kiểm đếm số liệu",
    (3, "cuoi_hk1"): "bảng nhân, chia 2–9; nhân, chia số có hai, ba chữ số với số có một chữ số; gấp, giảm một số lần; "
                     "một phần mấy; tính giá trị biểu thức; góc vuông, trung điểm, hình tròn; mi-li-mét, gam, "
                     "mi-li-lít, nhiệt độ",
    (3, "cuoi_hk2"): "các số đến 10 000 và 100 000; cộng, trừ, nhân, chia trong phạm vi 100 000; chu vi, diện tích "
                     "hình chữ nhật, hình vuông (xăng-ti-mét vuông); tháng-năm, xem đồng hồ; tiền Việt Nam; "
                     "số La Mã; bảng số liệu",
    (4, "giua_hk1"): "số có nhiều chữ số đến lớp triệu, hàng và lớp; so sánh, làm tròn số; góc nhọn, góc tù, góc bẹt; "
                     "yến, tạ, tấn; giây, thế kỉ",
    (4, "cuoi_hk1"): "số đến lớp triệu; cộng, trừ số có nhiều chữ số; tính chất giao hoán, kết hợp; tìm hai số khi biết "
                     "tổng và hiệu; trung bình cộng; hai đường thẳng vuông góc, song song; hình bình hành, hình thoi",
    (4, "giua_hk2"): "nhân, chia với số có một, hai chữ số; dấu hiệu chia hết; phân số, rút gọn, quy đồng, so sánh "
                     "phân số",
    (4, "cuoi_hk2"): "cộng, trừ, nhân, chia phân số; tìm phân số của một số; nhân, chia với số có hai chữ số; "
                     "dãy số liệu, biểu đồ cột; ôn tập số tự nhiên và hình học",
    (5, "giua_hk1"): "ôn tập phân số; hỗn số; số thập phân (đọc, viết, so sánh, làm tròn); viết số đo độ dài, khối "
                     "lượng, diện tích dưới dạng số thập phân; héc-ta, ki-lô-mét vuông",
    (5, "cuoi_hk1"): "cộng, trừ, nhân, chia số thập phân; tỉ số phần trăm; hình tam giác, diện tích hình tam giác; "
                     "đổi đơn vị đo",
    (5, "giua_hk2"): "hình thang, diện tích hình thang; hình tròn, chu vi, diện tích; hình hộp chữ nhật, hình lập "
                     "phương (diện tích xung quanh, toàn phần, thể tích); xăng-ti-mét khối, mét khối; số đo thời gian",
    (5, "cuoi_hk2"): "vận tốc, quãng đường, thời gian; ôn tập số tự nhiên, phân số, số thập phân, tỉ số phần trăm; "
                     "hình học và đo lường; biểu đồ hình quạt",
}
VIET_TOPICS = {
    (1, "cuoi_hk1"): "âm, vần đã học; quy tắc chính tả c/k, g/gh, ng/ngh; đọc hiểu câu, đoạn ngắn",
    (1, "cuoi_hk2"): "vần khó (oa, oe, uy, uyên, oang, uât…); dấu chấm, dấu chấm hỏi; từ ngữ chỉ sự vật, hoạt động; "
                     "viết hoa chữ đầu câu",
    (2, "cuoi_hk1"): "từ chỉ sự vật, hoạt động, đặc điểm; câu giới thiệu, câu nêu hoạt động; dấu chấm, dấu phẩy; "
                     "chính tả c/k, g/gh, ng/ngh, tr/ch, s/x",
    (2, "cuoi_hk2"): "câu nêu đặc điểm; từ có nghĩa trái ngược; dấu chấm than, dấu chấm hỏi; từ ngữ về thiên nhiên, "
                     "nghề nghiệp, quê hương",
    (3, "cuoi_hk1"): "từ chỉ sự vật, hoạt động, đặc điểm; biện pháp so sánh; câu kể, câu hỏi, câu cảm, câu khiến; "
                     "dấu hai chấm",
    (3, "cuoi_hk2"): "biện pháp nhân hoá; từ có nghĩa giống nhau, trái ngược nhau; dấu ngoặc kép; mở rộng vốn từ "
                     "lễ hội, thể thao, môi trường",
    (4, "giua_hk1"): "danh từ (danh từ chung, danh từ riêng), động từ; viết hoa tên riêng; mở rộng vốn từ ước mơ, "
                     "nhân hậu",
    (4, "cuoi_hk1"): "danh từ, động từ, tính từ; biện pháp nhân hoá; dấu gạch ngang",
    (4, "giua_hk2"): "hai thành phần chính của câu (chủ ngữ, vị ngữ); trạng ngữ",
    (4, "cuoi_hk2"): "chủ ngữ, vị ngữ, trạng ngữ; dấu ngoặc đơn; mở rộng vốn từ",
    (5, "giua_hk1"): "từ đồng nghĩa, từ trái nghĩa, từ đồng âm, từ nhiều nghĩa; đại từ",
    (5, "cuoi_hk1"): "từ đồng nghĩa, trái nghĩa, nhiều nghĩa; kết từ; câu đơn, câu ghép",
    (5, "giua_hk2"): "câu ghép, cách nối các vế câu ghép; liên kết câu bằng lặp từ ngữ, thay thế từ ngữ",
    (5, "cuoi_hk2"): "câu ghép; liên kết câu; công dụng dấu gạch ngang, dấu ngoặc kép, dấu phẩy; điệp từ, điệp ngữ",
}
ENGLISH_TOPICS = {
    (3, "cuoi_hk1"): "greetings; my name; my friends; my body; school things; colours; numbers 1-20",
    (3, "cuoi_hk2"): "my family; my house; toys; animals; at the zoo; weather; food and drinks",
    (4, "cuoi_hk1"): "countries and nationalities; time and daily routines; school subjects; abilities (can/can't); "
                     "days of the week",
    (4, "cuoi_hk2"): "jobs; clothes; past activities (was/were, simple past); places in town; my weekend",
    (5, "cuoi_hk1"): "addresses; daily routines and frequency adverbs; hobbies; school activities; simple past",
    (5, "cuoi_hk2"): "future plans (will / be going to); health and illness; seasons and weather; giving directions",
}
SCIENCE_TOPICS = {
    (4, "cuoi_hk1"): "nước (tính chất, vòng tuần hoàn, bảo vệ nguồn nước), không khí, ánh sáng, âm thanh, nhiệt",
    (4, "cuoi_hk2"): "thực vật cần gì để sống, động vật cần gì để sống, chuỗi thức ăn, nấm, dinh dưỡng, an toàn "
                     "trong ăn uống, phòng tránh đuối nước",
    (5, "cuoi_hk1"): "hỗn hợp và dung dịch, sự biến đổi của chất, năng lượng mặt trời, gió, nước chảy, năng lượng điện, "
                     "mạch điện đơn giản",
    (5, "cuoi_hk2"): "sự sinh sản của thực vật, động vật, sự lớn lên và phát triển của con người, tuổi dậy thì, "
                     "vi khuẩn, môi trường và tài nguyên thiên nhiên",
}
HISTGEO_TOPICS = {
    (4, "cuoi_hk1"): "địa phương em; vùng Trung du và miền núi Bắc Bộ; vùng Đồng bằng Bắc Bộ (sông Hồng, văn minh "
                     "lúa nước, Văn Miếu – Quốc Tử Giám, Thăng Long – Hà Nội, Đền Hùng)",
    (4, "cuoi_hk2"): "vùng Duyên hải miền Trung (phố cổ Hội An, cố đô Huế), vùng Tây Nguyên (cồng chiêng), vùng Nam Bộ "
                     "(Thành phố Hồ Chí Minh, địa đạo Củ Chi, sông Cửu Long)",
    (5, "cuoi_hk1"): "đất nước và con người Việt Nam (vị trí, địa hình, khí hậu, sông ngòi, biển đảo, dân cư); những "
                     "quốc gia đầu tiên (Văn Lang – Âu Lạc, Phù Nam, Chăm-pa); đấu tranh giành độc lập thời Bắc thuộc",
    (5, "cuoi_hk2"): "các triều đại Lý, Trần, Lê sơ, Nguyễn; xây dựng và bảo vệ đất nước; các nước láng giềng; châu lục "
                     "và đại dương",
}


def available_terms(subject: str, grade: int) -> list[str]:
    """Kì có bài kiểm tra định kì theo TT27 (giữa kì chỉ Toán, Tiếng Việt lớp 4–5)."""
    if subject in ("math", "vietnamese"):
        return ["giua_hk1", "cuoi_hk1", "giua_hk2", "cuoi_hk2"] if grade >= 4 else ["cuoi_hk1", "cuoi_hk2"]
    if subject == "english" and grade >= 3:
        return ["cuoi_hk1", "cuoi_hk2"]
    if subject in ("science", "history_geo") and grade >= 4:
        return ["cuoi_hk1", "cuoi_hk2"]
    return []


def catalog(grade: int) -> list[dict]:
    out = []
    for s in SUBJECTS:
        terms = available_terms(s, grade)
        if terms:
            out.append({"subject": s, "name": SUBJECTS[s], "minutes": get(s, grade, terms[-1]).minutes,
                        "terms": [{"id": t, "name": TERMS[t]} for t in terms]})
    return out


def _topics(table: dict, grade: int, term: str) -> str:
    if (grade, term) in table:
        return table[(grade, term)]
    # giữa kì dùng nội dung đã học tới lúc đó; cuối kì II ôn cả năm (kèm nội dung kì I)
    alt = "cuoi_hk1" if term == "giua_hk1" else "cuoi_hk2"
    t = table.get((grade, alt), "")
    if term == "cuoi_hk2" and (grade, "cuoi_hk1") in table:
        t = table[(grade, "cuoi_hk1")] + "; " + t
    return t


def get(subject: str, grade: int, term: str) -> Blueprint:
    if term not in available_terms(subject, grade):
        raise ValueError(f"Lớp {grade} không có bài kiểm tra {SUBJECTS.get(subject, subject)} {TERMS.get(term, term)}")
    if subject == "math":
        topics = _topics(MATH_TOPICS, grade, term)
        if term == "cuoi_hk2" and grade >= 4:
            topics = MATH_TOPICS[(grade, "cuoi_hk1")] + "; " + MATH_TOPICS[(grade, "cuoi_hk2")]
        if grade == 1:
            parts = (
                Part("PHẦN I. TRẮC NGHIỆM (6 điểm)", "Khoanh vào chữ đặt trước câu trả lời đúng.",
                     _mcq([1, 1, 1, 2, 2, 3], 1.0)),
                Part("PHẦN II. TỰ LUẬN (4 điểm)", "",
                     (Item("arith", 1, 0.5, "Tính"),) * 4
                     + (Item("number", 2, 1.0, "viết phép tính / bài toán có lời văn một bước"),
                        Item("number", 3, 1.0, "vận dụng: tìm số thích hợp, đếm hình, bài toán thực tế"))),
            )
            minutes = 35
        elif grade <= 3:
            parts = (
                Part("PHẦN I. TRẮC NGHIỆM (3 điểm)", "Khoanh vào chữ đặt trước câu trả lời đúng.",
                     _mcq([1, 1, 1, 2, 2, 3], 0.5)),
                Part("PHẦN II. TỰ LUẬN (7 điểm)", "",
                     (Item("arith", 1, 0.5, "Đặt tính rồi tính"),) * 4
                     + (Item("number", 2, 0.5, "tìm thành phần chưa biết (tìm x) hoặc tính giá trị biểu thức"),) * 2
                     + (Item("number", 2, 2.0, "giải bài toán có lời văn (hai bước)"),
                        Item("number", 2, 1.0, "đo lường, đổi đơn vị hoặc hình học"),
                        Item("number", 3, 1.0, "vận dụng: bài toán thực tế, tư duy"))),
            )
            minutes = 35 if grade == 2 else 40
        else:
            parts = (
                Part("PHẦN I. TRẮC NGHIỆM (4 điểm)", "Khoanh vào chữ đặt trước câu trả lời đúng.",
                     _mcq([1, 1, 1, 1, 2, 2, 2, 3], 0.5)),
                Part("PHẦN II. TỰ LUẬN (6 điểm)", "",
                     (Item("arith", 1, 0.5, "Đặt tính rồi tính"),) * 4
                     + (Item("number", 2, 0.5, "tìm x hoặc tính bằng cách thuận tiện"),) * 2
                     + (Item("number", 2, 2.0, "giải bài toán có lời văn"),
                        Item("number", 3, 1.0, "vận dụng: bài toán thực tế, tư duy"))),
            )
            minutes = 40
        return Blueprint("math", grade, term, minutes, parts, topics)
    if subject == "vietnamese":
        topics = _topics(VIET_TOPICS, grade, term)
        if grade == 1:
            parts = (
                Part("A. ĐỌC HIỂU (5 điểm)", "Đọc bài rồi trả lời câu hỏi.",
                     _mcq([1, 1, 2, 2], 1.0, "đọc hiểu nội dung bài")
                     + (Item("text", 3, 1.0, "trả lời câu hỏi bằng một câu ngắn"),), reading=True),
                Part("B. KIẾN THỨC TIẾNG VIỆT (5 điểm)", "",
                     _mcq([1, 1, 2], 1.0, "chọn từ viết đúng chính tả / chọn vần, âm đúng")
                     + (Item("text", 2, 1.0, "điền âm hoặc vần vào chỗ trống, viết lại cả từ"),
                        Item("text", 3, 1.0, "sắp xếp các từ thành câu đúng"))),
            )
            return Blueprint("vietnamese", grade, term, 35, parts, topics, (60, 100))
        if grade <= 3:
            parts = (
                Part("A. ĐỌC HIỂU (6 điểm)", "Đọc bài rồi trả lời câu hỏi.",
                     _mcq([1, 1, 1, 2, 2], 1.0, "đọc hiểu nội dung, chi tiết, ý nghĩa")
                     + (Item("text", 3, 1.0, "nêu suy nghĩ / bài học rút ra bằng 1–2 câu"),), reading=True),
                Part("B. LUYỆN TỪ VÀ CÂU (4 điểm)", "",
                     _mcq([1, 2, 2], 1.0, "từ loại, kiểu câu, dấu câu, biện pháp tu từ theo chương trình")
                     + (Item("text", 3, 1.0, "đặt câu theo yêu cầu"),)),
            )
            return Blueprint("vietnamese", grade, term, 35 if grade == 2 else 40, parts, topics, (140, 220))
        parts = (
            Part("A. ĐỌC HIỂU (5 điểm)", "Đọc bài rồi trả lời câu hỏi.",
                 _mcq([1, 1, 1, 2, 2, 2], 0.5, "đọc hiểu nội dung, chi tiết, ý nghĩa, nghệ thuật")
                 + (Item("text", 2, 1.0, "trả lời câu hỏi về nội dung bằng 1–2 câu"),
                    Item("text", 3, 1.0, "liên hệ bản thân / bài học rút ra")), reading=True),
            Part("B. LUYỆN TỪ VÀ CÂU (5 điểm)", "",
                 _mcq([1, 2, 2, 2], 0.5, "kiến thức tiếng Việt theo chương trình")
                 + (Item("text", 2, 1.5, "xác định thành phần / từ loại / biện pháp, viết đáp án ngắn"),
                    Item("text", 3, 1.5, "đặt câu theo yêu cầu"))),
        )
        return Blueprint("vietnamese", grade, term, 40, parts, topics, (220, 320))
    if subject == "english":
        parts = (
            Part("PART 1. VOCABULARY (4 points)", "Choose the correct answer A, B, C or D.",
                 _mcq([1, 1, 2, 2], 1.0, "vocabulary from the topics")),
            Part("PART 2. GRAMMAR (3 points)", "Choose the correct answer A, B, C or D.",
                 _mcq([1, 2, 3], 1.0, "sentence patterns from the topics")),
            Part("PART 3. READING (3 points)", "Read the text and choose the correct answer.",
                 _mcq([1, 2, 3], 1.0, "reading comprehension of the short text"), reading=True),
        )
        return Blueprint("english", grade, term, 35, parts, _topics(ENGLISH_TOPICS, grade, term), (50, 90))
    table = SCIENCE_TOPICS if subject == "science" else HISTGEO_TOPICS
    parts = (
        Part("PHẦN I. TRẮC NGHIỆM (6 điểm)", "Khoanh vào chữ đặt trước câu trả lời đúng.",
             _mcq([1, 1, 1, 1, 2, 2, 2, 3], 0.75)),
        Part("PHẦN II. TỰ LUẬN (4 điểm)", "",
             (Item("text", 2, 2.0, "giải thích / nêu ngắn gọn"), Item("text", 3, 2.0, "vận dụng vào thực tế"))),
    )
    return Blueprint(subject, grade, term, 40, parts, _topics(table, grade, term))


def total_points(bp: Blueprint) -> float:
    return round(sum(i.points for p in bp.parts for i in p.items), 2)
