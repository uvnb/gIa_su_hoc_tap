"""Dự phòng chéo nhà cung cấp AI (ChatGPT → Gemini): lỗi hoặc chậm thì bé vẫn có câu trả lời."""
import time

from app.providers import router
from app.providers.base import LLMProvider, ProviderError


class Broken(LLMProvider):
    name = "broken"
    supports_vision = True

    def __init__(self, api_key=None):
        pass

    def complete(self, system, user_text, *, model, role="TUTOR", **kw):
        raise ProviderError("openai: vượt hạn mức gọi API")


class Slow(Broken):
    def complete(self, system, user_text, *, model, role="TUTOR", **kw):
        time.sleep(1.5)
        return "chậm"


class Backup(Broken):
    def complete(self, system, user_text, *, model, role="TUTOR", **kw):
        return f"dự phòng:{model}"


def _setup(monkeypatch, primary):
    monkeypatch.setitem(router.REGISTRY, "openai", primary)
    monkeypatch.setitem(router.REGISTRY, "gemini", Backup)
    monkeypatch.setenv("OPENAI_API_KEY", "sk-test-xxxxxxxxxxxx")
    monkeypatch.setenv("GEMINI_API_KEY", "g-test-xxxxxxxxxxxx")
    monkeypatch.setenv("TUTOR_PROVIDER", "openai")
    monkeypatch.setenv("FALLBACK_PROVIDER", "gemini")
    router.reset()


def test_loi_thi_dung_du_phong(monkeypatch):
    _setup(monkeypatch, Broken)
    p, model = router.get("TUTOR")
    assert p.complete("s", "u", model=model, role="TUTOR").startswith("dự phòng:")


def test_cham_thi_lay_cau_ve_truoc(monkeypatch):
    _setup(monkeypatch, Slow)
    monkeypatch.setattr(router, "CROSS_AFTER", 0.2)
    p, model = router.get("TUTOR")
    t = time.time()
    out = p.complete("s", "u", model=model, role="TUTOR")
    assert out.startswith("dự phòng:") and time.time() - t < 1.4  # bản chậm cần 1,5 s


def test_khong_dat_du_phong_thi_giu_nguyen(monkeypatch):
    _setup(monkeypatch, Backup)
    monkeypatch.delenv("FALLBACK_PROVIDER")
    router.reset()
    p, _ = router.get("TUTOR")
    assert not isinstance(p, router._CrossHedge)
