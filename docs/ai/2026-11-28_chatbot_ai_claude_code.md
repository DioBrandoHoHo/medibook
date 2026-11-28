# Hội thoại với AI – Triển khai Trợ lý MediBook (28/11/2026)

**Công cụ:** Claude Code (Anthropic) · **Nhánh:** `feature/ai-chat`
**Đầu vào:** kế hoạch `KE_HOACH_CHATBOT_AI_2.md` do nhóm viết.

## 1. Yêu cầu của nhóm (nguyên văn)

> Dựa vào kế hoạch trong KE_HOACH_CHATBOT_AI_2.md hãy triển khai chức năng theo đúng mô tả trong file
> không làm hỏng các file khác ngoài ra thì tạo 1 file CHANGELOG_AI.md để lưu lại việc đã làm.

> vậy giờ vấn đề là gì đã hoàn thành đến đâu báo cáo trước khi làm tiếp

> bạn làm sao cho hợp lí nhất là được, ngoài ra tiếp tục làm và kiểm thử khi nào thành công thì báo tôi
> trong thời gian sớm nhất

> sau khi hoàn thiện thì chạy trên máy tôi đã cắm

## 2. Cách AI làm (tóm tắt)

| Giai đoạn | Việc AI làm | Kiểm tra |
|---|---|---|
| 0 | Tạo nhánh, chạy `flutter analyze` / `flutter test` lấy số liệu nền | 0 lỗi; 382 test đạt (2 bỏ qua) |
| 1 | Domain, `DemoChatRepository`, `ChatHistoryStore`, `ChatController` + unit test | 409 đạt |
| 2 | `ChatScreen`, widget, thẻ ở Trang chủ khách, tham số tuỳ chọn trong `MediBookApp` + widget test | 417 đạt |
| 3 | Máy chủ FastAPI: xác thực Firebase ID token, giới hạn lượt, SSE, demo khi chưa có khoá | pytest 13 đạt; `curl /health`, `curl -N /chat` thấy từng đoạn `data:`; vượt lượt → 429 |
| 4 | `HttpChatRepository` (SSE, token, đổi mã lỗi) + test với HTTP client giả | 428 đạt |
| 5 | README, tài liệu này, `CHANGELOG_AI.md` | – |

## 3. Các quyết định quan trọng và lý do

1. **`AppFailure` là `sealed class`** nên không tạo lớp con ở file khác được. AI chọn tạo `ChatFailure`
   riêng trong `assistant/domain/chat_failures.dart` (vẫn dùng `NetworkFailure` sẵn có cho mất mạng)
   để **không phải sửa `app_failure.dart`**, đúng nguyên tắc "không sửa file cũ nếu không cần".
2. **Widget test bị lệch thời điểm:** khi dùng `Stream.timeout`, sự kiện kết thúc / lỗi của stream tới
   controller sau khi `pumpAndSettle()` đã xong (môi trường thời gian giả của widget test). Nhóm được báo
   cáo trước khi sửa. AI thay `Stream.timeout` bằng một `Timer` tự quản lý trong `ChatController`
   (đếm lại mỗi khi có đoạn chữ mới, quá 30 s thì báo lỗi). Logic giữ nguyên, test ổn định.
3. **Từ khoá chế độ demo** được so khớp theo cả cụm có khoảng trắng để tránh nhầm sau khi bỏ dấu
   (vd. "không" → "khong" chứa "hong"; "đã" → "da"; "trang" chứa "rang"; "thủy" chứa "huy").
4. **Thẻ mở chat** đặt sau phần lịch hẹn ở Trang chủ khách; toàn bộ test cũ vẫn đạt.
5. **Cleartext `http://`** chỉ bật trong `android/app/src/debug/AndroidManifest.xml` để demo trong LAN;
   bản release đã có quyền `INTERNET` qua thư viện Firebase nên không sửa manifest chính.
6. **`DEV_AUTH=1`** trên máy chủ (mặc định tắt) cho phép token `dev-<uid>` để thử bằng curl khi chưa có
   service account; không dùng khi deploy.
7. Tên file nhật ký: nhóm yêu cầu `CHANGELOG_AI.md` (khác tên `TXT/CHANGLOG_AI.md` trong kế hoạch) →
   AI làm theo yêu cầu mới nhất, đặt ở thư mục gốc project.

## 4. Kiểm tra khoá API

- Không có khoá / service account trong code: khoá chỉ đọc từ `server/.env`; `.gitignore` chặn
  `server/.env`, `server/*service-account*.json`.
- App chỉ nhận URL máy chủ qua `--dart-define=CHAT_SERVER_URL=...`.
