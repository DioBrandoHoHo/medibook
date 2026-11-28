"""Gọi LLM (Gemini) ở chế độ streaming. Không có khoá -> trả câu trả lời mẫu.

Lớp LLM tách riêng: muốn đổi nhà cung cấp chỉ cần viết lớp mới có hàm `stream(system, messages)`.
"""

from __future__ import annotations

import asyncio
import inspect
import logging
import re
import unicodedata
from typing import AsyncIterator, Protocol

log = logging.getLogger("medibook.llm")


class LLM(Protocol):
    mode: str  # "live" | "demo"

    def stream(self, system: str, messages: list[dict]) -> AsyncIterator[str]: ...


# ---------------------------------------------------------------- demo (không khoá)

def _plain(text: str) -> str:
    text = text.lower().replace("đ", "d")
    text = "".join(c for c in unicodedata.normalize("NFD", text) if unicodedata.category(c) != "Mn")
    return " " + re.sub(r"[^a-z0-9]+", " ", text).strip() + " "


DEMO_EMERGENCY = ("Các dấu hiệu bạn mô tả có thể là tình trạng khẩn cấp. Vui lòng gọi ngay 115 hoặc "
                  "đến cơ sở cấp cứu gần nhất, không chờ đặt lịch khám.")
DEMO_CANCEL = ("Quy định hủy lịch: lịch đang chờ xác nhận hủy được bất cứ lúc nào trước giờ khám; lịch "
               "đã xác nhận phải hủy trước giờ khám ít nhất 2 giờ. Vào tab \"Lịch hẹn\", mở lịch rồi "
               "bấm \"Hủy lịch\".")
DEMO_BOOKING = ("Các bước đặt lịch: vào tab \"Đặt lịch\", chọn chuyên khoa hoặc bác sĩ, chọn ngày (đặt "
                "trước tối đa 180 ngày) và khung giờ trống 30 phút rồi xác nhận.")
DEMO_HOURS = "Phòng khám làm việc hai ca: sáng 07:30–11:30 và chiều 13:30–17:30. Mỗi khung khám 30 phút."
DEMO_FALLBACK = ("(Máy chủ đang ở chế độ demo) Mình có thể giúp về cách dùng app, đặt / hủy lịch, giờ "
                 "làm việc, chuyên khoa và bác sĩ của phòng khám.")


def demo_answer(question: str) -> str:
    q = _plain(question)
    if any(k in q for k in (" dau nguc", " kho tho", " bat tinh", " chay mau nhieu", " co giat")):
        return DEMO_EMERGENCY
    if " huy " in q:
        return DEMO_CANCEL
    if any(k in q for k in (" gio lam", " may gio", " mo cua")):
        return DEMO_HOURS
    if any(k in q for k in (" dat lich", " dat kham")):
        return DEMO_BOOKING
    return DEMO_FALLBACK


class DemoLLM:
    mode = "demo"

    def __init__(self, delay: float = 0.03):
        self.delay = delay

    async def stream(self, system: str, messages: list[dict]) -> AsyncIterator[str]:
        question = next((m["content"] for m in reversed(messages) if m["role"] == "user"), "")
        words = demo_answer(question).split(" ")
        for i in range(0, len(words), 2):
            if self.delay:
                await asyncio.sleep(self.delay)
            piece = " ".join(words[i:i + 2])
            yield piece if i == 0 else " " + piece


# ---------------------------------------------------------------- Gemini

class GeminiLLM:
    mode = "live"

    def __init__(self, api_key: str, model: str = "gemini-3.5-flash-lite", fallback: LLM | None = None):
        from google import genai

        self._client = genai.Client(api_key=api_key)
        self._model = model
        self._fallback = fallback or DemoLLM()

    async def stream(self, system: str, messages: list[dict]) -> AsyncIterator[str]:
        from google.genai import types

        contents = [
            types.Content(role="user" if m["role"] == "user" else "model",
                          parts=[types.Part(text=m["content"])])
            for m in messages
        ]
        config = types.GenerateContentConfig(
            system_instruction=system, temperature=0.3, max_output_tokens=800,
        )
        sent_any = False
        try:
            result = self._client.aio.models.generate_content_stream(
                model=self._model, contents=contents, config=config)
            if inspect.isawaitable(result):
                result = await result
            async for chunk in result:
                text = getattr(chunk, "text", None)
                if text:
                    sent_any = True
                    yield text
        except Exception as e:  # noqa: BLE001
            # Không ghi nội dung hội thoại vào log, chỉ loại lỗi.
            log.warning("Gemini lỗi: %s", type(e).__name__)
            if sent_any:
                raise
            # Chưa trả chữ nào -> rơi về câu trả lời mẫu.
            async for piece in self._fallback.stream(system, messages):
                yield piece


def create_llm(api_key: str | None, model: str) -> LLM:
    if api_key:
        try:
            return GeminiLLM(api_key, model)
        except Exception as e:  # noqa: BLE001
            log.error("Không tạo được Gemini client (%s) – dùng chế độ demo", type(e).__name__)
    return DemoLLM()
