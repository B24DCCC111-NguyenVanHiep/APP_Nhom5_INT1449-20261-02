# Phân công 5 thành viên (StepFlow – Theo dõi bước chân)

## Cách làm việc
- Mỗi người một nhánh Git, chỉ sửa các file thuộc phần mình phụ trách, merge vào `main` bằng Pull Request.
- Các điểm giao tiếp chung (`StepRepository`, `StepSensorService`, `AuthController`, và các file UI dùng chung `stepflow_theme.dart`, `strings.dart`, `formatters.dart`, `state_views.dart`) cần thống nhất trước khi thay đổi chữ ký hàm để tránh xung đột.
- Mỗi người tự viết và chạy `flutter test` cho phần mình, chạy `flutter analyze` trước khi tạo Pull Request.

---

## Bảng tóm tắt phân công

| Thành viên | Phụ trách chính 
|---|---|---|---|---|
| **HẢI** | Kiến trúc lõi, Cảm biến & SQLite |
| **KHÁNH** | Đếm bước, Màn hình Hôm nay, Mục tiêu & Thông báo 
| **DUY** | Xác thực, Bảo mật & Hồ sơ cá nhân 
| **LINH** | Thống kê & Biểu đồ bước chân 
| **HIỆP** | Nhóm bạn bè, Bảng xếp hạng & Firebase 

---

## HẢI: Kiến trúc lõi, Cảm biến bước chân & Lưu trữ SQLite (`feature/p1-core-sensor`)
| File | Để làm gì |
|---|---|
| `lib/main.dart` | Điểm khởi động app; khởi tạo Firebase, chọn chế độ Demo hay cảm biến thật |
| `lib/app.dart` | `StepTrackerApp`, `StepFlowShell` (4 tab điều hướng) và inject Provider dùng chung |
| `lib/models/daily_steps.dart` | Model dữ liệu số bước chân theo ngày |
| `lib/data/app_database.dart` | Mở và quản lý cơ sở dữ liệu SQLite (`step_tracker.db`) trên thiết bị |
| `lib/data/step_sensor_service.dart` | Interface quy ước cách lấy số bước từ cảm biến |
| `lib/data/pedometer_sensor_service.dart` | Đọc số bước thật từ cảm biến điện thoại Android và xin quyền hoạt động |
| `lib/data/fake_step_sensor_service.dart` | Cảm biến giả lập để chạy chế độ Demo trên Android Emulator |
| `lib/data/step_repository.dart` | Interface quy ước cách lưu và đọc số bước, mục tiêu |
| `lib/data/in_memory_step_repository.dart` | Bản lưu tạm trên RAM phục vụ test hoặc fallback |
| `lib/data/sqlite_step_repository.dart` | Lưu/đọc bước chân, mục tiêu vào SQLite và đồng bộ lên Cloud Firestore |
| `test/repository_test.dart` | Kiểm tra lưu và đọc dữ liệu bước chân qua repository |

---

## KHÁNH: Logic đếm bước, Màn hình Hôm nay, Mục tiêu & Thông báo (`feature/p2-home-goal`)
| File | Để làm gì |
|---|---|
| `lib/logic/step_calculator.dart` | Tính số bước tăng thêm, xét đạt mục tiêu, tính phần trăm |
| `lib/logic/steps_controller.dart` | Controller trung tâm điều khiển luồng đếm bước, lịch sử và mục tiêu |
| `lib/services/notification_service.dart` | Gửi thông báo cục bộ khi đạt mục tiêu bước chân trong ngày |
| `lib/ui/home_screen.dart` | Màn hình "Hôm nay": vòng tròn tiến độ, số bước, quãng đường/calo ước tính |
| `lib/ui/goal_screen.dart` | Màn hình cài đặt mục tiêu bước chân hằng ngày |
| `lib/ui/stepflow_theme.dart` | Bộ màu sắc, typography và theme chung của ứng dụng |
| `lib/ui/strings.dart` | Chuỗi văn bản tiếng Việt dùng chung cho giao diện |
| `lib/ui/formatters.dart` | Định dạng số bước, ngày tháng và đơn vị hiển thị |
| `lib/ui/widgets/state_views.dart` | Các widget trạng thái dùng chung: đang tải, lỗi, chưa có dữ liệu |
| `test/step_calculator_test.dart` | Kiểm tra logic tính số bước tăng thêm và phần trăm mục tiêu |
| `test/steps_controller_test.dart` | Kiểm tra `StepsController` và trạng thái màn hình bước chân |
| `test/widget_test.dart` | Kiểm tra khởi động giao diện cơ bản |

---

## DUY: Xác thực người dùng, Bảo mật & Hồ sơ cá nhân (`feature/p3-auth-profile`)
| File | Để làm gì |
|---|---|
| `lib/models/app_user.dart` | Model thông tin tài khoản người dùng |
| `lib/data/auth_repository.dart` | Interface quy ước các thao tác xác thực |
| `lib/data/firebase_auth_repository.dart` | Đăng ký, đăng nhập, đổi mật khẩu, quản lý hồ sơ qua Firebase Auth & Firestore |
| `lib/data/local_auth_repository.dart` | Xác thực cục bộ, băm mật khẩu (`crypto`) và lưu phiên mã hóa (`flutter_secure_storage`) |
| `lib/data/sqlite_auth_repository.dart` | Lưu trữ thông tin tài khoản cục bộ trong bảng `users` của SQLite |
| `lib/data/in_memory_auth_repository.dart` | Auth repository lưu trên RAM phục vụ kiểm thử / fallback |
| `lib/data/fake_auth_repository.dart` | Auth repository giả lập phục vụ test |
| `lib/logic/auth_controller.dart` | Quản lý trạng thái đăng nhập, đăng ký, đăng xuất và thông báo phiên |
| `lib/ui/auth_screen.dart` | Màn hình tổng hợp luồng Đăng nhập / Đăng ký |
| `lib/ui/login_screen.dart` | Giao diện biểu mẫu Đăng nhập |
| `lib/ui/register_screen.dart` | Giao diện biểu mẫu Đăng ký |
| `lib/ui/widgets/auth_gate.dart` | Widget kiểm tra và điều hướng theo trạng thái đăng nhập |
| `lib/ui/profile_screen.dart` | Màn hình "Cá nhân": xem/sửa hồ sơ, chọn ảnh đại diện (`image_picker`), đăng xuất |
| `test/auth_test.dart` | Kiểm tra logic repository xác thực |
| `test/auth_controller_test.dart` | Kiểm tra controller đăng nhập/đăng ký |

---

## LINH: Thống kê & Biểu đồ bước chân (`feature/p4-chart`)
| File | Để làm gì |
|---|---|
| `lib/logic/stats_calculator.dart` | Tổng hợp bước chân theo ngày, 7 ngày, 30 ngày, trung bình và chuỗi ngày đạt mục tiêu |
| `lib/ui/chart_screen.dart` | Màn hình "Thống kê": biểu đồ cột/đường tương tác, bộ lọc thời gian và lịch sử chi tiết |
| `test/stats_test.dart` | Kiểm tra tính toán thống kê và hiển thị biểu đồ |

---

## HIỆP: Nhóm bạn bè, Bảng xếp hạng & Cấu hình Firebase (`feature/p5-friends`)
| File | Để làm gì |
|---|---|
| `lib/firebase_options.dart` | Cấu hình kết nối Firebase cho ứng dụng (cùng Firestore Security Rules) |
| `lib/data/friends_repository.dart` | Interface, model nhóm/bảng xếp hạng và bản giả lập `FakeFriendsRepository` |
| `lib/data/firebase_friends_repository.dart` | Tạo/tham gia nhóm bạn bè và đồng bộ bảng xếp hạng qua Cloud Firestore (`friend_groups`) |
| `lib/ui/friends_screen.dart` | Màn hình "Thử thách": tạo nhóm, nhập mã tham gia nhóm, xem bảng xếp hạng bạn bè |
| `test/friends_test.dart` | Kiểm tra logic bảng xếp hạng bạn bè |

---



