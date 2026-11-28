# MediBook

Ứng dụng đặt lịch khám bệnh viết bằng Flutter. Có 2 vai trò:
- **Khách hàng**: xem bác sĩ, chọn ngày và khung giờ còn trống để đặt lịch, theo dõi và hủy lịch hẹn.
- **Nhân viên**: xem tổng quan trong ngày, xác nhận / từ chối lịch đặt, xem lịch làm việc của bác sĩ.

## Chức năng chính

**Chung**
- Đăng ký, đăng nhập bằng số điện thoại; tự đăng nhập lại khi mở app
- Quên mật khẩu qua email khôi phục
- Xem / sửa thông tin cá nhân, đổi mật khẩu, ảnh đại diện, đăng xuất

**Khách hàng**
- Trang chủ: lịch hẹn sắp tới, chuyên khoa, bác sĩ còn trống hôm nay
- Đặt lịch: lọc theo giờ mong muốn, chuyên khoa, tên bác sĩ; chọn khung 30 phút (đặt trước tối đa 180 ngày)
- Lịch hẹn: Sắp tới / Đã qua / Đã hủy; hủy lịch (lịch đã xác nhận phải hủy trước giờ khám ít nhất 2 giờ)
- Thông báo khi lịch được xác nhận / từ chối và nhắc trước giờ khám
- Trợ lý MediBook (chatbot AI): hỏi cách dùng app, quy định đặt / hủy lịch, giờ làm việc, chuyên khoa; gợi ý nên khám khoa nào theo triệu chứng (không chẩn đoán)

**Nhân viên**
- Tổng quan: số liệu hôm nay, lịch cần xử lý, lịch sắp diễn ra, thông báo
- Lịch đặt: lọc Tất cả / Hôm nay / Chờ xác nhận, tìm kiếm, lọc theo trạng thái, xác nhận / từ chối
- Lịch làm việc: các khung giờ Sáng / Chiều của từng bác sĩ (trống, chờ, đã đặt, đã qua)

## Công nghệ
| | |
|---|---|
| Framework | Flutter 3.47 / Dart 3.13 (Android) |
| Backend | Firebase Authentication + Cloud Firestore |
| State management | provider |
| Điều hướng | go_router |
| Khác | image_picker, image, flutter_local_notifications, shared_preferences, http |
| Chatbot AI | Máy chủ riêng FastAPI (`server/`) + Gemini, trả lời dạng SSE |

## Chạy project
```bash
flutter pub get
flutter run
```
File `android/app/google-services.json` đã có sẵn trong repo nên clone về là chạy được với Firebase của nhóm. Nếu muốn dùng project Firebase khác thì thay file này (xem mục Cấu hình Firebase).

App tự đăng nhập lại nếu còn phiên cũ. Muốn mở lại từ màn Welcome thì xoá dữ liệu app trước:
`adb shell pm clear com.medibook.medibook`

Có thể xem giao diện không cần Firebase (dữ liệu giả trong bộ nhớ):
```bash
flutter run -t test/demo/main_demo.dart
flutter run -t test/demo/main_demo.dart --dart-define=CUSTOMER=true   # vào thẳng phía khách hàng
```

## Chatbot AI (Trợ lý MediBook)
Khách hàng bấm thẻ **Trợ lý MediBook** ở Trang chủ để mở khung chat. Câu trả lời hiện dần (streaming), có câu hỏi gợi ý, nút Thử lại khi lỗi và nút Xóa cuộc trò chuyện.

```
App ──HTTPS + Firebase ID token──► server/ (FastAPI) ──► Gemini
     ◄──────── SSE: data: {"delta": "..."} ──────────┘
```

- **Khoá API chỉ nằm ở máy chủ** (`server/.env`, đã gitignore). App và APK chỉ chứa URL máy chủ, không có khoá.
- **Chế độ demo** (mặc định): chạy `flutter run` bình thường, không truyền `CHAT_SERVER_URL` → app trả lời mẫu theo từ khoá, không cần mạng, không cần khoá. Màn chat hiện băng "Chế độ demo".
- **Chạy với máy chủ thật**:
  ```bash
  cd server && pip install -r requirements.txt && uvicorn main:app --host 0.0.0.0 --port 8000
  flutter run --dart-define=CHAT_SERVER_URL=http://<IP-laptop>:8000
  ```
  Máy chủ chưa có `GEMINI_API_KEY` cũng tự trả câu trả lời mẫu. Chi tiết cấu hình: [server/README.md](server/README.md).
  `http://` (cleartext) chỉ được phép ở bản debug; bản thật dùng `https://`.
- **Giới hạn**: máy chủ cho mỗi tài khoản 30 câu hỏi / ngày và 5 câu / phút; câu hỏi tối đa 500 ký tự.
- **An toàn**: máy chủ luôn chèn system prompt (`server/prompt.py`): không chẩn đoán, không kê đơn, dấu hiệu khẩn cấp thì khuyên gọi 115, không bịa bác sĩ / chuyên khoa. App luôn hiện dòng "Trợ lý chỉ hỗ trợ thông tin, không thay thế tư vấn của bác sĩ."

### Dữ liệu chat lưu ở đâu
| Dữ liệu | Nơi lưu |
|---|---|
| Lịch sử hội thoại (tối đa 50 tin) | Chỉ trên điện thoại – `shared_preferences`, khoá `chat_history_<uid>`, mỗi tài khoản một bản. Không lưu lên Firestore |
| Gửi lên máy chủ mỗi câu hỏi | Tối đa 10 tin gần nhất + danh sách chuyên khoa và tên bác sĩ. **Không** gửi tên, SĐT, lịch hẹn của khách |
| Máy chủ | Không lưu nội dung hội thoại, không ghi nội dung vào log; chỉ đếm số lượt theo uid trong bộ nhớ |

## Cấu hình Firebase
1. Tạo project trên [Firebase Console](https://console.firebase.google.com).
2. Thêm app Android với package name `com.medibook.medibook`, tải `google-services.json` về và chép vào `android/app/`.
3. Authentication → Sign-in method → bật **Email/Password**.
4. Authentication → Settings → User actions → tắt **Email enumeration protection** (để app phân biệt được "số chưa đăng ký" và "sai mật khẩu").
5. Tạo Firestore Database (production mode), vào tab Rules, dán nội dung file `firestore.rules` rồi Publish. Mỗi lần sửa file này phải Publish lại.
6. Tài khoản nhân viên không tạo được trong app, phải tạo trên Console:
   - Authentication → Add user: email `<sđt>@medibook.local` (VD `0987654321@medibook.local`) và mật khẩu.
   - Firestore → collection `users` → thêm document có ID = UID vừa tạo, gồm: `fullName`, `phone`, `role` = `staff`, `profileCompleted` = `false`, `profilePromptDismissed` = `false`.

Đăng nhập bằng số điện thoại: app đổi số thành email `<sđt>@medibook.local` để dùng Email/Password của Firebase.

## Tài khoản thử
| Vai trò | Số điện thoại |
|---|---|
| Nhân viên | 0901234567 |
| Khách hàng | 0912345678 |

Mật khẩu gửi riêng khi demo, không ghi trong repo. Bản demo không cần Firebase dùng mật khẩu `Demo@123`.

## Dữ liệu mẫu
Dữ liệu mẫu (20 bác sĩ, khoảng 420 lịch hẹn, thông báo) được ghi lên Firestore bằng script:
```bash
dart run tool/seed_firestore.dart <SĐT nhân viên> <mật khẩu> <SĐT khách hàng mẫu>
```
Script chỉ ghi đè các bản ghi mẫu (id bắt đầu bằng `seed_` / `demo_`), không ảnh hưởng lịch thật.

## Cấu trúc dữ liệu Firestore
| Collection | Nội dung |
|---|---|
| `users/{uid}` | họ tên, SĐT, vai trò, email, ngày sinh, giới tính, ảnh đại diện (base64) |
| `appointments/{id}` | khách hàng, dịch vụ, bác sĩ, giờ bắt đầu / kết thúc, trạng thái |
| `doctors/{id}` | tên, chuyên khoa, phòng, kinh nghiệm, phí khám |
| `busy_slots/{doctorId}_{giờ}` | khung giờ đã có người đặt (không chứa thông tin khách) |
| `notifications/{id}` | thông báo cho nhân viên |
| `login_index/{sđt}` | tra SĐT ra email khôi phục để đăng nhập / quên mật khẩu |

Ảnh đại diện lưu luôn trong Firestore (JPEG 256×256) vì Firebase Storage cần gói trả phí.

## Bảo mật
- `.env`, keystore đã có trong `.gitignore`. File `google-services.json` được đưa lên repo để clone về chạy được ngay; file này chỉ chứa thông tin nhận diện project, dữ liệu được bảo vệ bằng Security Rules.
- Mật khẩu do Firebase Auth quản lý, app không lưu mật khẩu.
- Khoá Gemini và file service account của máy chủ chatbot chỉ nằm trong `server/` và đã có trong `.gitignore` (`server/.env`, `server/*service-account*.json`).
- Phân quyền viết trong `firestore.rules`:
  - Người dùng tự đăng ký chỉ được làm khách hàng, không sửa được vai trò và SĐT.
  - Khách hàng chỉ đọc / tạo / hủy lịch của mình; nhân viên chỉ được xác nhận hoặc từ chối lịch đang chờ.
  - Khách hàng không đọc được lịch của người khác, chỉ đọc `busy_slots` để biết khung nào còn trống.
  - Đặt trùng giờ bị chặn ở phía server bằng `busy_slots`.

## Kiểm thử
```bash
flutter analyze
flutter test
```
- `test/unit/` – logic thuần Dart (validate, phân quyền route, tính số liệu, lọc lịch, khung giờ, hủy lịch, ảnh đại diện, thông báo...)
- `test/widget/` – các màn hình và luồng chính của cả hai vai trò
- `test/mocks/` – repository giả thay cho Firebase khi test
- Máy chủ chatbot: `cd server && pip install -r requirements-dev.txt && pytest -q`

## Kiến trúc
Xem [docs/architecture.md](docs/architecture.md).

## Sử dụng AI
Dự án có dùng Claude Code (Anthropic) để hỗ trợ phân tích yêu cầu, gợi ý cấu trúc project và sinh một phần mã. Các thay đổi đều được kiểm tra lại bằng `flutter analyze` và `flutter test`.

- Chức năng Trợ lý MediBook (app `lib/features/assistant/` + máy chủ `server/`) được Claude Code triển khai theo kế hoạch của nhóm, từng giai đoạn có commit riêng trên nhánh `feature/ai-chat`.
- Các hội thoại quan trọng với AI được lưu trong [docs/ai/](docs/ai/); nhật ký thay đổi ở `CHANGELOG_AI.md`.
- Chatbot trong app dùng Gemini qua máy chủ riêng giữ khoá (không có khoá trong app), có chế độ demo khi chưa có khoá / chưa chạy máy chủ.
