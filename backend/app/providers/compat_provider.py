"""Nhà cung cấp dùng giao thức kiểu OpenAI (chat completions): DeepSeek, Google Gemini, OpenRouter…

Mỗi nhà cung cấp chỉ khác địa chỉ, khóa và tên model – đặt trong .env:
  DEEPSEEK_API_KEY   (https://platform.deepseek.com – rất rẻ, KHÔNG đọc được ảnh → máy chủ tự OCR)
  GEMINI_API_KEY     (https://aistudio.google.com – có hạn mức MIỄN PHÍ, đọc được ảnh)
  OPENROUTER_API_KEY (https://openrouter.ai – có model ":free", đọc được ảnh tùy model)
Tên model đổi theo thời gian ⚠️ VERIFY: đặt DEEPSEEK_MODEL / GEMINI_MODEL / OPENROUTER_MODEL nếu cần.
"""
from __future__ import annotations

import base64
import contextvars
import json
import os
import time
from concurrent.futures import FIRST_COMPLETED, ThreadPoolExecutor, wait
from concurrent.futures import TimeoutError as FutTimeout
from dataclasses import dataclass
from typing import Any, Optional

from .base import LLMProvider, ProviderError, ProviderRefusal


@dataclass(frozen=True)
class Preset:
    base_url: str
    key_env: str
    model: str            # model cho Tutor / Checker / Guard (cần nhanh)
    vision: bool
    solver_model: str = ""  # model đọc đề + giải (cần chính xác); trống = dùng `model`
    solver_reasoning: str = ""  # reasoning_effort cho Solver (Gemini: "low")
    # GỌI DỰ PHÒNG: gói miễn phí lúc nhanh (1,5 s) lúc xếp hàng rất lâu (10–30 s) hoặc báo 503. Quá
    # HEDGE_AFTER giây chưa xong (hoặc vừa lỗi) → gọi thêm model dự phòng, lấy câu trả lời về trước.
    backup_model: str = ""
    backup_reasoning: str = ""
    solver_backup_model: str = ""
    solver_backup_reasoning: str = ""


PRESETS: dict[str, Preset] = {
    "deepseek": Preset("https://api.deepseek.com", "DEEPSEEK_API_KEY", "deepseek-chat", False),
    # Đo 11/2026 (gói miễn phí): 3.1-flash-lite ~1.5s/lượt, trả JSON gọn; 2.5-flash giải chính xác, đọc ảnh tốt.
    # Đo 12/2026: 3.1-flash-lite và 2.5-flash (không suy nghĩ) đều ~1,5 s nhưng đôi lúc 10+ s → gọi dự phòng chéo.
    "gemini": Preset("https://generativelanguage.googleapis.com/v1beta/openai/", "GEMINI_API_KEY",
                     "gemini-3.1-flash-lite", True, solver_model="gemini-2.5-flash", solver_reasoning="low",
                     backup_model="gemini-2.5-flash", backup_reasoning="none",
                     solver_backup_model="gemini-3.1-flash-lite", solver_backup_reasoning=""),
    "openrouter": Preset("https://openrouter.ai/api/v1", "OPENROUTER_API_KEY", "google/gemma-4-31b-it:free", True),
}


def model_for(name: str, role: str = "TUTOR") -> str:
    """Thứ tự: {NAME}_{ROLE}_MODEL → {NAME}_MODEL → mặc định của preset theo vai trò."""
    p = PRESETS[name]
    env = os.getenv(f"{name.upper()}_{role.upper()}_MODEL", "").strip() or os.getenv(f"{name.upper()}_MODEL", "").strip()
    if env:
        return env
    return (p.solver_model or p.model) if role.upper() == "SOLVER" else p.model


_POOL = ThreadPoolExecutor(max_workers=16, thread_name_prefix="ai")
HEDGE_AFTER = float(os.getenv("AI_HEDGE_AFTER", "2.0"))          # Tutor / Checker / Guard / Friend
# Đọc đề / giải bài: gọi 2 model khác nhau CÙNG LÚC, lấy kết quả về trước (đo 12/2026: cùng model lúc 2 s
# lúc 20 s; cả hai đều giải đúng). Gói miễn phí dư sức cho vài chục bài mỗi ngày.
HEDGE_AFTER_HEAVY = float(os.getenv("AI_HEDGE_AFTER_HEAVY", "0"))


class CompatProvider(LLMProvider):
    def __init__(self, name: str, api_key: str | None = None) -> None:
        from openai import OpenAI
        p = PRESETS[name]
        key = (api_key or os.getenv(p.key_env, "")).strip()
        if not key:
            raise ProviderError(f"Thiếu {p.key_env} trong .env")
        self.name = name
        self.preset = p
        self.supports_vision = os.getenv(f"{name.upper()}_VISION", "1" if p.vision else "0") == "1"
        base = os.getenv(f"{name.upper()}_BASE_URL", "").strip() or p.base_url
        # Gói miễn phí hay báo quá tải (503): thử lại 1 lần, chờ tối đa 25s – lỗi thì Einstein dùng câu an toàn.
        # Không để thư viện tự chờ-rồi-thử-lại (cộng thêm nhiều giây); việc thử lại do gọi dự phòng lo.
        self.client = OpenAI(api_key=key, base_url=base, timeout=20.0, max_retries=0)
        import openai
        self._openai = openai

    def complete(self, system, user_text, *, model, role="TUTOR", image_bytes: Optional[bytes] = None,
                 image_media_type="image/jpeg", max_tokens=1024, temperature=None,
                 json_schema: dict[str, Any] | None = None, effort=None) -> str:
        if json_schema:
            # Không phải nhà cung cấp nào cũng hỗ trợ json_schema chặt → mô tả khuôn trong system prompt.
            system = (system + "\n\nChỉ trả về MỘT đối tượng JSON hợp lệ, đúng khuôn JSON Schema sau, "
                      "không thêm chữ nào khác:\n" + json.dumps(json_schema, ensure_ascii=False))
        content: list[dict[str, Any]] = [{"type": "text", "text": user_text}]
        if image_bytes and self.supports_vision:
            b64 = base64.b64encode(image_bytes).decode("ascii")
            content.append({"type": "image_url", "image_url": {"url": f"data:{image_media_type};base64,{b64}"}})
        kwargs: dict[str, Any] = dict(
            model=model, max_tokens=max_tokens,
            messages=[{"role": "system", "content": system}, {"role": "user", "content": content}],
        )
        if json_schema:
            kwargs["response_format"] = {"type": "json_object"}
        if temperature is not None:
            kwargs["temperature"] = temperature
        heavy = role in ("SOLVER", "CHALLENGE", "SCRATCH")
        if role in ("SOLVER", "CHALLENGE") and self.preset.solver_reasoning and model == self.preset.solver_model:
            # Model "có suy nghĩ": giới hạn mức suy nghĩ để không ăn hết token trước khi kịp trả lời.
            kwargs["reasoning_effort"] = self.preset.solver_reasoning
        backup = self._backup_kwargs(kwargs, heavy)
        if backup is None:
            return self._call(kwargs)
        return self._hedged(kwargs, backup, HEDGE_AFTER_HEAVY if heavy else HEDGE_AFTER)

    def _backup_kwargs(self, kwargs: dict[str, Any], heavy: bool) -> dict[str, Any] | None:
        if os.getenv("AI_HEDGE", "1") != "1":
            return None
        p = self.preset
        model, eff = (p.solver_backup_model, p.solver_backup_reasoning) if heavy else (p.backup_model, p.backup_reasoning)
        if model == kwargs.get("model"):  # dự phòng phải là model KHÁC (khác hàng đợi) mới có ích
            model, eff = (p.backup_model, p.backup_reasoning) if heavy else (p.solver_backup_model, p.solver_backup_reasoning)
        if not model or model == kwargs.get("model"):
            return None
        b = dict(kwargs, model=model)
        b.pop("reasoning_effort", None)
        if eff:
            b["reasoning_effort"] = eff
        return b

    def _hedged(self, primary: dict[str, Any], backup: dict[str, Any], after: float) -> str:
        from .. import timing

        t0 = time.perf_counter()
        f1 = _POOL.submit(contextvars.copy_context().run, self._call, primary)
        try:
            return f1.result(timeout=after)
        except FutTimeout:
            timing.record("hedge", time.perf_counter() - t0, "slow")
        except ProviderRefusal:
            raise
        except ProviderError as e:
            timing.record("hedge", time.perf_counter() - t0, "error")
            try:
                return self._call(backup)
            except ProviderRefusal:
                raise
            except ProviderError:
                raise e from None
        f2 = _POOL.submit(contextvars.copy_context().run, self._call, backup)
        pending, first_err = {f1, f2}, None
        deadline = t0 + 22.0
        while pending:
            done, pending = wait(pending, timeout=max(0.1, deadline - time.perf_counter()), return_when=FIRST_COMPLETED)
            if not done:
                break
            for f in done:
                try:
                    return f.result()
                except ProviderRefusal:
                    raise
                except ProviderError as e:
                    first_err = first_err or e
        raise first_err or ProviderError(f"{self.name}: quá thời gian chờ")

    def _call(self, kwargs: dict[str, Any]) -> str:
        from .. import timing

        with timing.span("m", kwargs["model"]):
            return self._call_inner(kwargs)

    def _call_inner(self, kwargs: dict[str, Any]) -> str:
        model = kwargs["model"]
        o = self._openai
        try:
            resp = self.client.chat.completions.create(**kwargs)
        except o.AuthenticationError as e:
            raise ProviderError(f"{self.name}: khóa API không hợp lệ") from e
        except o.NotFoundError as e:
            raise ProviderError(f"{self.name}: model '{model}' không tồn tại") from e
        except o.BadRequestError as e:
            raise ProviderError(f"{self.name}: yêu cầu không hợp lệ ({e})") from e
        except o.RateLimitError as e:
            raise ProviderError(f"{self.name}: hết hạn mức (miễn phí) – thử lại sau") from e
        except o.APIStatusError as e:
            raise ProviderError(f"{self.name}: lỗi máy chủ {e.status_code}") from e
        except o.APIConnectionError as e:
            raise ProviderError(f"{self.name}: không kết nối được") from e
        if not resp.choices:
            raise ProviderError(f"{self.name}: không có câu trả lời")
        choice = resp.choices[0]
        if getattr(choice.message, "refusal", None):
            raise ProviderRefusal(f"{self.name}: model từ chối")
        return choice.message.content or ""
