# StepFlow – Ứng dụng theo dõi bước chân

## 1. Mục đích dự án

StepFlow là ứng dụng di động được xây dựng bằng Flutter trong khuôn khổ đồ án học phần **INT1449 – Lập trình di động**, chủ đề **Theo dõi bước chân**.

Ứng dụng hỗ trợ người dùng:
- Theo dõi số bước chân hằng ngày từ cảm biến trên điện thoại Android.
- Đặt mục tiêu số bước mỗi ngày và xem tiến độ hoàn thành.
- Xem thống kê bước chân theo ngày, 7 ngày và 30 ngày.
- Nhận thông báo cục bộ khi đạt mục tiêu.
- Đăng ký, đăng nhập bằng Firebase Authentication.
- Tạo/tham gia nhóm bạn bè và xem bảng xếp hạng bước chân qua Cloud Firestore.
- Chạy chế độ Demo trên Android Emulator bằng cảm biến bước chân mô phỏng, đồng thời vẫn sử dụng SQLite và Firebase.

**Nền tảng mục tiêu:** Android. Dự án hiện không bao gồm thư mục nền tảng Web (`web/`).

> Quãng đường, lượng calo và thời gian đi bộ (nếu hiển thị) là giá trị ước tính từ số bước, không phải kết quả đo trực tiếp.

## 2. Cài đặt

### Yêu cầu

- macOS, Windows hoặc Linux.
- Flutter SDK phiên bản stable; Dart SDK tương thích với khai báo trong `pubspec.yaml` (`>=3.0.0 <4.0.0`).
- Android Studio và Android SDK.
- JDK 17.
- Android Emulator hoặc điện thoại Android thật.
- Kết nối Internet và một Firebase project khi sử dụng chức năng Firebase.

Kiểm tra môi trường Flutter:

```bash
flutter doctor
```

### Cài dependencies


Nếu nhận dự án dưới dạng ZIP, giải nén ZIP rồi mở thư mục chứa `pubspec.yaml` bằng Android Studio hoặc VS Code.

Cài đặt các package:

```bash
flutter pub get
```

Mở Android Studio → **Device Manager**, tạo và khởi động một Android Emulator. Có thể kiểm tra thiết bị đã được Flutter nhận diện bằng:

```bash
flutter devices
```
flutter run --dart-define=DEMO=true
flutter run -d emulator-5554 --dart-define=DEMO=true


## 3. Cấu hình Firebase (không đưa khóa/bí mật vào README)

Ứng dụng sử dụng:
- **Firebase Authentication** với phương thức Email/Password.
- **Cloud Firestore** để lưu hồ sơ người dùng và dữ liệu nhóm bạn bè/thi đua.

Mỗi thành viên cần cấu hình Firebase trên máy của mình:

1. Tạo hoặc chọn một project tại [Firebase Console](https://console.firebase.google.com/).
2. Thêm ứng dụng Android với đúng `applicationId` trong `android/app/build.gradle.kts`.
3. Bật **Authentication → Sign-in method → Email/Password**.
4. Tạo cơ sở dữ liệu **Cloud Firestore**.
5. Cài FlutterFire CLI và chạy:

   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```

6. Kiểm tra các tệp cấu hình được tạo:
   - `lib/firebase_options.dart`
   - `android/app/google-services.json`

Các tệp trên chứa thông tin cấu hình nhận diện ứng dụng Firebase. Không chép API key, mật khẩu, service account key, private key, access token hoặc thông tin bí mật vào README, mã nguồn công khai hay Git. Không chia sẻ tệp service account/private key. Cấu hình Firebase phía client không thay thế cho bảo mật: cần thiết lập **Firestore Security Rules** để người dùng chỉ được đọc/ghi dữ liệu mà họ có quyền truy cập.

Nếu các tệp cấu hình Firebase đã bị loại khỏi bản sao mã nguồn, hãy tạo lại bằng `flutterfire configure` và tải `google-services.json` từ Firebase Console; không lấy khóa từ README hoặc gửi khóa bí mật cho người khác.

## 4. Cách chạy

Khởi động Android Emulator trước, sau đó mở Terminal tại thư mục dự án.

### Chế độ Demo

```bash
flutter run --dart-define=DEMO=true
```

Trong chế độ này:
- Số bước được tạo bởi `FakeStepSensorService`, không đọc cảm biến bước chân vật lý.
- Dữ liệu bước chân và mục tiêu được lưu bằng SQLite trên thiết bị.
- Firebase Authentication và Cloud Firestore vẫn được khởi tạo và sử dụng; cần cấu hình Firebase Android hợp lệ và Internet cho các chức năng trực tuyến.
- Khi người dùng đã đăng nhập, dữ liệu bước chân được đồng bộ lên Firestore theo logic của `SqliteStepRepository`.
- Nếu Firebase không khởi tạo được hoặc SQLite không mở được, ứng dụng hiển thị màn hình lỗi khởi động Demo thay vì tự chuyển sang chế độ lưu tạm trong RAM.

### Chế độ thông thường

```bash
flutter run
```

Trên Android, chế độ thông thường sử dụng `PedometerSensorService` để đọc cảm biến bước chân. Ứng dụng sử dụng SQLite nếu mở cơ sở dữ liệu thành công; phần Firebase được sử dụng khi Firebase khởi tạo thành công. Chế độ này phù hợp để kiểm tra trên điện thoại Android thật có cảm biến bước chân.

### Tạo APK Android

```bash
flutter build apk --release
```

APK được tạo tại:

```text
build/app/outputs/flutter-apk/app-release.apk
```

Trước khi phát hành, cần cấu hình release signing bằng keystore riêng. Không đưa keystore, mật khẩu keystore hoặc tệp chứa khóa ký vào Git.

## 5. Cách chạy kiểm thử

Chạy phân tích tĩnh:

```bash
flutter analyze
```

Chạy toàn bộ kiểm thử:

```bash
flutter test
```

Chạy một tệp kiểm thử cụ thể:

```bash
flutter test test/stats_test.dart
```

Chạy kiểm thử kèm báo cáo coverage:

```bash
flutter test --coverage
```

Các tệp kiểm thử hiện có trong thư mục `test/`:

| Tệp | Nội dung kiểm tra chính |
|---|---|
| `step_calculator_test.dart` | Tính số bước tăng thêm và tiến độ mục tiêu |
| `repository_test.dart` | Đọc/ghi dữ liệu qua repository |
| `steps_controller_test.dart` | Logic điều khiển màn hình bước chân và trạng thái giao diện |
| `stats_test.dart` | Tính toán thống kê và hiển thị biểu đồ |
| `friends_test.dart` | Logic bảng xếp hạng bạn bè |
| `auth_test.dart` | Logic repository xác thực |
| `auth_controller_test.dart` | Logic điều khiển đăng nhập/đăng ký |
| `widget_test.dart` | Kiểm tra khởi động giao diện cơ bản |

`flutter test` chạy kiểm thử tự động trên môi trường phát triển; lệnh này không mở ứng dụng trên trình duyệt hay Android Emulator. Nếu kiểm thử thất bại, đọc thông báo lỗi trong Terminal để xác định test và nguyên nhân cụ thể.

## 6. Dữ liệu lưu ở đâu?

| Loại dữ liệu | Nơi lưu | Ghi chú |
|---|---|---|
| Số bước theo ngày | SQLite, bảng `daily_steps` trong `step_tracker.db` | Lưu cục bộ trên thiết bị Android; dữ liệu được phân tách theo ID người dùng trong repository |
| Mục tiêu và thiết lập | SQLite, bảng `settings` | Lưu trên thiết bị |
| Thông tin tài khoản cục bộ (nếu luồng Local Auth được sử dụng) | SQLite, bảng `users` | Không đồng nhất với tài khoản Firebase |
| Phiên/thông tin xác thực được bảo vệ | Android Keystore thông qua `flutter_secure_storage` (nơi luồng tương ứng sử dụng) | Không lưu mật khẩu thô trong README |
| Hồ sơ người dùng | Cloud Firestore, collection `users` | Dữ liệu trực tuyến gắn với UID Firebase |
| Dữ liệu bước chân đồng bộ | Cloud Firestore, `users/{uid}/daily_steps` và trường tổng hợp trong `users/{uid}` | Chỉ đồng bộ khi repository bật cloud sync và người dùng Firebase đã đăng nhập |
| Nhóm bạn bè và thành viên | Cloud Firestore, `friend_groups/{groupId}` và `friend_groups/{groupId}/members/{uid}` | Cần Internet và quyền truy cập theo Firestore Security Rules |

### Vị trí file SQLite trên Android

Ứng dụng mở cơ sở dữ liệu bằng `getDatabasesPath()` và đặt tên:

```text
step_tracker.db
```

Đây là thư mục dữ liệu riêng của ứng dụng trên Android, không phải thư mục dự án trên máy tính. Có thể gỡ cài đặt ứng dụng hoặc xóa dữ liệu ứng dụng để xóa dữ liệu cục bộ.

### Dữ liệu trong chế độ Demo

Chế độ Demo hiện dùng **SQLite thật** cho dữ liệu bước chân và mục tiêu, không dùng `InMemoryStepRepository` cho luồng khởi động Demo. Dữ liệu Firebase được lưu trên Firebase/Firestore khi thao tác đồng bộ thành công. Số bước do cảm biến giả lập tạo ra vẫn được lưu cục bộ như dữ liệu bước chân khác.
