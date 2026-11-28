# Máy chủ Trợ lý MediBook (FastAPI)

Máy chủ riêng giữ **khoá API** của LLM. App chỉ biết URL máy chủ, không bao giờ chứa khoá.

```
App ──HTTPS + Firebase ID token──► POST /chat ──► 1. xác thực Firebase ID token
                                              2. giới hạn lượt theo uid (30/ngày, 5/phút)
                                              3. kiểm tra body (≤ 10 tin, ≤ 500 ký tự)
                                              4. system prompt (prompt.py) + ngữ cảnh phòng khám
                                              5. gọi Gemini streaming ─► trả text/event-stream
```

## Cài đặt và chạy

```bash
cd server
python -m venv .venv
.venv\Scripts\activate            # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt
copy .env.example .env            # macOS/Linux: cp .env.example .env
# điền GEMINI_API_KEY (để trống = chế độ demo)
uvicorn main:app --host 0.0.0.0 --port 8000
```

- `GEMINI_API_KEY`: lấy ở Google AI Studio. **Để trống** -> máy chủ trả câu trả lời mẫu (chế độ demo).
- Xác thực token đăng nhập: **mặc định không cần cấu hình**. Máy chủ đọc mã dự án (`medibook-btl`) từ
  `android/app/google-services.json` (hoặc `FIREBASE_PROJECT_ID`) và kiểm chữ ký token bằng khoá **công khai**
  của Google, cùng hạn dùng, dự án, người phát hành. Không phải giữ file bí mật nào ngoài khoá Gemini.
- `FIREBASE_CREDENTIALS` (tuỳ chọn): file service account, chỉ cần nếu muốn chặn cả token đã bị thu hồi.
  Đặt trong `server/` với tên có chữ `service-account` (đã nằm trong `.gitignore`).
- `DAILY_LIMIT`, `MINUTE_LIMIT`: số câu hỏi tối đa mỗi uid / ngày và / phút.
- `DEV_AUTH=1`: **chỉ dùng trên máy mình** để thử bằng curl với token `dev-<uid>`. Không bật khi deploy.

## API

| Endpoint | Mô tả |
|---|---|
| `GET /health` | `{"status":"ok","mode":"live"}` hoặc `"demo"` khi chưa có khoá |
| `POST /chat` | Header `Authorization: Bearer <Firebase ID token>`; body `{"messages":[{"role":"user","content":"..."}], "context":{"specialties":[...],"doctors":[{"name":"...","specialty":"..."}]}}` |

Kết quả `/chat` là `text/event-stream`: mỗi đoạn `data: {"delta":"..."}`, lỗi giữa chừng
`data: {"error":"upstream_error"}`, cuối cùng `data: [DONE]`.

Mã lỗi: `401` token sai / hết hạn · `429` hết lượt (`{"limit":30,"scope":"day"}`) · `400` body sai.

## Thử nhanh

```bash
curl http://localhost:8000/health
# (DEV_AUTH=1) – trên Windows nên để body trong file để giữ đúng UTF-8
curl -N -X POST http://localhost:8000/chat -H "Authorization: Bearer dev-test" \
     -H "Content-Type: application/json" -d '{"messages":[{"role":"user","content":"huy lich the nao"}]}'
```

## Kiểm thử

```bash
pip install -r requirements-dev.txt
pytest -q
```

## Nối app với máy chủ

```bash
flutter run --dart-define=CHAT_SERVER_URL=http://<IP-laptop>:8000      # demo trong mạng LAN (bản debug)
flutter run --dart-define=CHAT_SERVER_URL=https://<máy-chủ-đã-deploy>  # bản thật
```

Không truyền `CHAT_SERVER_URL` -> app tự dùng chế độ demo, không cần mạng.

## Quyền riêng tư

- App chỉ gửi: tối đa 10 tin gần nhất của cuộc trò chuyện + danh sách chuyên khoa và tên bác sĩ.
  **Không** gửi tên, số điện thoại hay lịch hẹn của khách.
- Máy chủ **không lưu** nội dung hội thoại và không ghi nội dung vào log; chỉ đếm số lượt theo uid trong bộ nhớ.
