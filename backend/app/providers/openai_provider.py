"""Adapter ChatGPT (OpenAI) – dùng SDK chính thức `openai`.

⚠️ VERIFY: tên model đặt trong .env (OPENAI_VISION_MODEL, OPENAI_CHAT_MODEL); kiểm tra danh sách
model hiện hành trên trang tài liệu OpenAI. Adapter dùng `max_completion_tokens` (model mới không
nhận `max_tokens`) và chỉ gửi temperature khi OPENAI_TEMPERATURE được đặt.
"""
from __future__ import annotations

import base64
import os
from typing import Any, Optional

from ..config import settings
from .base import LLMProvider, ProviderError, ProviderRefusal


class OpenAIProvider(LLMProvider):
    name = "openai"

    def __init__(self, api_key: str | None = None) -> None:
        try:
            import openai  # noqa: F401 – nhập muộn để app vẫn chạy khi không dùng OpenAI
            from openai import OpenAI
        except ImportError as e:  # pragma: no cover
            raise ProviderError("Chưa cài thư viện openai (pip install openai)") from e
        if not api_key and not os.getenv("OPENAI_API_KEY"):
            raise ProviderError("Thiếu OPENAI_API_KEY trong .env")
        self._openai = openai
        # Thử lại tối đa 1 lần (mặc định 2 lần kèm chờ – làm bé phải đợi lâu khi mạng chập chờn).
        self.client = OpenAI(api_key=api_key, timeout=25.0, max_retries=1) if api_key else OpenAI(timeout=25.0, max_retries=1)

    def complete(
        self,
        system: str,
        user_text: str,
        *,
        model: str,
        role: str = "TUTOR",
        image_bytes: Optional[bytes] = None,
        image_media_type: str = "image/jpeg",
        max_tokens: int = 1024,
        temperature: float | None = None,
        json_schema: dict[str, Any] | None = None,
        effort: str | None = None,
    ) -> str:
        if not model:
            raise ProviderError("openai: chưa đặt tên model (OPENAI_VISION_MODEL / OPENAI_CHAT_MODEL)")
        user_content: list[dict[str, Any]] = [{"type": "text", "text": user_text}]
        if image_bytes:
            b64 = base64.b64encode(image_bytes).decode("ascii")
            user_content.append({"type": "image_url",
                                 "image_url": {"url": f"data:{image_media_type};base64,{b64}"}})
        kwargs: dict[str, Any] = dict(
            model=model,
            max_completion_tokens=max_tokens,
            messages=[{"role": "system", "content": system},
                      {"role": "user", "content": user_content}],
        )
        if json_schema:
            kwargs["response_format"] = {
                "type": "json_schema",
                "json_schema": {"name": f"{role.lower()}_output", "schema": json_schema, "strict": True},
            }
        effort_level = reasoning_for(model, role)
        if effort_level:
            kwargs["reasoning_effort"] = effort_level
        if settings.openai_temperature and not effort_level:
            try:
                kwargs["temperature"] = float(settings.openai_temperature)
            except ValueError:
                pass
        o = self._openai
        try:
            resp = self.client.chat.completions.create(**kwargs)
        except o.AuthenticationError as e:
            raise ProviderError("openai: khóa API không hợp lệ") from e
        except o.NotFoundError as e:
            raise ProviderError(f"openai: model '{model}' không tồn tại") from e
        except o.BadRequestError as e:
            raise ProviderError(f"openai: yêu cầu không hợp lệ ({e})") from e
        except o.RateLimitError as e:
            raise ProviderError("openai: vượt hạn mức gọi API") from e
        except o.APIStatusError as e:
            raise ProviderError(f"openai: lỗi máy chủ {e.status_code}") from e
        except o.APIConnectionError as e:
            raise ProviderError("openai: không kết nối được") from e

        choice = resp.choices[0]
        if getattr(choice.message, "refusal", None):
            raise ProviderRefusal("openai: model từ chối")
        if choice.finish_reason == "length" and json_schema:
            raise ProviderError("openai: câu trả lời bị cắt ngang")
        return choice.message.content or ""


def reasoning_for(model: str, role: str) -> str:
    """Mức "suy nghĩ" cho model GPT-5 (mặc định của OpenAI là "medium" – rất chậm cho trẻ chờ).
    Đọc đề / giải bài: suy nghĩ ít ("low"); trò chuyện, kiểm tra, chống lộ: không suy nghĩ.
    Ghi đè bằng OPENAI_REASONING_SOLVER / OPENAI_REASONING_FAST. Model cũ (gpt-4.x) không dùng."""
    m = model.lower()
    if not m.startswith(("gpt-5", "o1", "o3", "o4")):
        return ""
    heavy = role.upper() in ("SOLVER", "CHALLENGE", "SCRATCH")
    env = os.getenv("OPENAI_REASONING_SOLVER" if heavy else "OPENAI_REASONING_FAST", "").strip()
    if env:
        return env
    if heavy:
        # Đọc đề / chấm bảng nháp: không suy nghĩ (đo 12/2026: nhanh hơn ~1 s, vẫn đúng 6/6 bài tiểu học);
        # tạo bài thử thách mới cần suy nghĩ ít.
        newer = m.startswith(("gpt-5.", "gpt-6"))
        if role.upper() == "CHALLENGE" or not newer:
            return "low"
        return "none"
    # gpt-5.1 trở đi có "none" (nhanh nhất); gpt-5 / gpt-5-mini / nano thấp nhất là "minimal"
    newer = m.startswith(("gpt-5.", "gpt-6"))
    return "none" if newer else "minimal"
