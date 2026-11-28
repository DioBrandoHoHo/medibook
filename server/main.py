"""Máy chủ Trợ lý MediBook.

- POST /chat  : xác thực Firebase ID token -> giới hạn lượt -> kiểm tra body -> gọi LLM -> trả SSE
- GET  /health: {"status": "ok", "mode": "live" | "demo"}

Khoá API chỉ nằm trong server/.env (đã gitignore). Máy chủ KHÔNG lưu nội dung hội thoại.
Chạy: uvicorn main:app --host 0.0.0.0 --port 8000
"""

from __future__ import annotations

import json
import logging
import os
from pathlib import Path
from typing import Literal

from fastapi import FastAPI, Header, Request
from fastapi.responses import JSONResponse, StreamingResponse
from pydantic import BaseModel, Field, ValidationError

from auth import AuthError, FirebaseVerifier, project_id_from_google_services
from llm import LLM, create_llm
from prompt import system_instruction
from rate_limit import RateLimited, RateLimiter

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
log = logging.getLogger("medibook")

HERE = Path(__file__).resolve().parent


def load_env(path: Path = HERE / ".env") -> None:
    """Đọc server/.env (KEY=VALUE) vào biến môi trường, không ghi đè biến đã có."""
    if not path.exists():
        return
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        os.environ.setdefault(key.strip(), value.strip().strip('"').strip("'"))


MAX_MESSAGES = 10
MAX_CONTENT = 500


class Message(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=MAX_CONTENT)


class ChatRequest(BaseModel):
    messages: list[Message] = Field(min_length=1, max_length=MAX_MESSAGES)
    context: dict | None = None


def _sse(payload: object) -> str:
    return f"data: {json.dumps(payload, ensure_ascii=False)}\n\n"


def create_app(llm: LLM | None = None, verifier: FirebaseVerifier | None = None,
               limiter: RateLimiter | None = None) -> FastAPI:
    load_env()
    if verifier is None:
        cred = os.environ.get("FIREBASE_CREDENTIALS", "")
        if cred and not os.path.isabs(cred):
            cred = str(HERE / cred)
        project_id = os.environ.get("FIREBASE_PROJECT_ID", "").strip() or project_id_from_google_services()
        verifier = FirebaseVerifier(cred, dev_auth=os.environ.get("DEV_AUTH") == "1", project_id=project_id)
    if limiter is None:
        limiter = RateLimiter(int(os.environ.get("DAILY_LIMIT", "30")),
                              int(os.environ.get("MINUTE_LIMIT", "5")))
    if llm is None:
        llm = create_llm(os.environ.get("GEMINI_API_KEY", "").strip(),
                         os.environ.get("GEMINI_MODEL", "gemini-3.5-flash-lite"))
    log.info("Trợ lý MediBook khởi động – chế độ %s", llm.mode)

    app = FastAPI(title="MediBook Assistant", docs_url=None, redoc_url=None)

    @app.get("/health")
    async def health():
        return {"status": "ok", "mode": llm.mode}

    @app.post("/chat")
    async def chat(request: Request, authorization: str | None = Header(default=None)):
        # 1. Xác thực
        try:
            uid = verifier.verify(authorization)
        except AuthError:
            return JSONResponse({"error": "unauthorized"}, status_code=401)

        # 2. Giới hạn lượt
        try:
            limiter.check(uid)
        except RateLimited as e:
            return JSONResponse({"error": "rate_limited", "scope": e.scope, "limit": e.limit},
                                status_code=429)

        # 3. Kiểm tra body
        try:
            body = ChatRequest.model_validate(await request.json())
        except (ValidationError, ValueError):
            return JSONResponse({"error": "invalid_request"}, status_code=400)
        if body.messages[-1].role != "user":
            return JSONResponse({"error": "invalid_request"}, status_code=400)

        # 4. System prompt + ngữ cảnh phòng khám
        system = system_instruction(body.context)
        messages = [{"role": m.role, "content": m.content} for m in body.messages]

        # 5. Gọi LLM streaming -> SSE
        async def events():
            try:
                async for piece in llm.stream(system, messages):
                    yield _sse({"delta": piece})
            except Exception as e:  # noqa: BLE001
                log.warning("Lỗi khi trả lời: %s", type(e).__name__)
                yield _sse({"error": "upstream_error"})
            yield "data: [DONE]\n\n"

        return StreamingResponse(
            events(),
            media_type="text/event-stream",
            headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
        )

    return app


app = create_app()
