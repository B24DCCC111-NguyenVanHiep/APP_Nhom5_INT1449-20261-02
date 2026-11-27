class AppStrings {
  AppStrings._();

  static const loading = 'Đang tải…';
  static const retry = 'Thử lại';
  static const grantPermission = 'Cấp quyền';
  static const close = 'Đóng';

  static const greetingMorning = 'Chào buổi sáng';
  static const greetingAfternoon = 'Chào buổi chiều';
  static const greetingEvening = 'Chào buổi tối';
  static const stepsUnit = 'bước chân';
  static const changeGoal = 'Đổi';
  static const kmLabel = 'km quãng đường';
  static const kcalLabel = 'kcal tiêu hao';
  static const minutesLabel = 'phút vận động';
  static const emptyTitle = 'Chưa có bước nào hôm nay';
  static const emptyHint =
      'Hãy đi bộ vài bước, ứng dụng đang chờ dữ liệu từ cảm biến.';
  static const noPermissionMessage =
      'Ứng dụng cần quyền nhận dạng hoạt động để đếm bước chân của bạn.';
  static const permissionDenied =
      'Quyền đếm bước chưa được cấp. Hãy cấp quyền để tiếp tục.';

  static String percentOfGoal(int percent) => '$percent% mục tiêu';
  static String goalLabel(String goal) => 'Mục tiêu: $goal bước';
  static String ringSemantics(String steps, int percent, String goal) =>
      'Hôm nay bạn đã đi $steps bước, đạt $percent% mục tiêu $goal bước';

  static String todayDate(int day, int month, int year) =>
      'Hôm nay, $day Tháng $month, $year';
  static const walkingTitle = 'Đang ghi nhận bước chân...';
  static const idleTitle = 'Khởi động bước đi mới!';
  static String walkingSession(String steps) =>
      'Phiên hiện tại: +$steps bước (tự động cộng dồn vào hôm nay).';
  static const idleHint =
      'Ấn "Bắt đầu" để tính bước và cộng dồn vào thành tích.';
  static const startButton = 'Bắt đầu';
  static const stopButton = 'Dừng và lưu';
  static const sessionStarted =
      'Bắt đầu đếm bước! Số bước mới sẽ được cộng dồn vào hôm nay.';
  static String sessionStopped(String added, String total) =>
      'Đã dừng và lưu +$added bước (Tổng hôm nay: $total bước).';
  static const sessionNeedPermission =
      'Vui lòng cấp quyền cảm biến chuyển động để bắt đầu đếm bước.';
  static String goalRemaining(String remaining) =>
      '✨ Bạn còn $remaining bước nữa để về đích hôm nay!';
  static const goalDoneBanner =
      '🎉 Tuyệt vời! Bạn đã hoàn thành mục tiêu hôm nay!';
  static String goalSavedSnack(String goal) =>
      'Đã lưu mục tiêu $goal bước/ngày!';
  static const chartHintTitle = 'Xem biểu đồ hoạt động';
  static const chartHintBody =
      'Mở tab Thống kê để xem số bước 7 ngày và 30 ngày gần đây.';
  static const demoModeTitle = 'Chế độ Demo';
  static const demoModeHint = 'Tự động +10 bước/giây • Test mốc mục tiêu';
  static const demoAdd1000Button = '+1.000 bước';

  static const notifChannelName = 'Mục tiêu bước chân';
  static const notifChannelDesc =
      'Thông báo chúc mừng khi hoàn thành mục tiêu trong ngày';
  static const notifGoalTitle = 'Tuyệt vời! Đã đạt mục tiêu 🎉';
  static String notifGoalBody(String steps) =>
      'Chúc mừng bạn đã hoàn thành $steps bước hôm nay!';

  static const errorLoad =
      'Không đọc được dữ liệu bước chân. Vui lòng thử lại.';
  static const errorSensor = 'Không nhận được dữ liệu từ cảm biến bước chân.';
  static const errorSave = 'Không lưu được số bước. Vui lòng thử lại.';
  static const errorGeneric = 'Đã có lỗi không mong muốn. Vui lòng thử lại.';

  static const goalTitle = 'Mục tiêu mỗi ngày';
  static const goalIntro = 'Chọn số bước bạn muốn đạt mỗi ngày.';
  static const goalFieldLabel = 'Số bước mỗi ngày';
  static const goalFieldHelper = 'Tối thiểu 1 bước';
  static const goalFieldSuffix = 'bước';
  static const goalPresetsLabel = 'Gợi ý nhanh';
  static const save = 'Lưu';
  static const goalEmpty = 'Vui lòng nhập số bước mục tiêu.';
  static const goalOutOfRange = 'Mục tiêu phải là số bước lớn hơn 0.';
  static const goalSaveFailed =
      'Không lưu được mục tiêu. Vui lòng thử lại.';

  static const loginTitle = 'Đăng nhập';
  static const loginIntro =
      'Đăng nhập để tham gia Thử thách cùng bạn bè. Đếm bước, mục tiêu và biểu đồ không cần tài khoản.';
  static const registerTitle = 'Tạo tài khoản';
  static const registerIntro =
      'Tài khoản chỉ lưu trên máy này (ngoại tuyến), mật khẩu được băm trước khi lưu.';
  static const nameLabel = 'Họ và tên';
  static const emailLabel = 'Email';
  static const passwordLabel = 'Mật khẩu';
  static const confirmLabel = 'Xác nhận mật khẩu';
  static const showPassword = 'Hiện mật khẩu';
  static const hidePassword = 'Ẩn mật khẩu';
  static const loginButton = 'Đăng nhập';
  static const goRegister = 'Tạo tài khoản mới';
  static const registerButton = 'Đăng ký';
  static const goLogin = 'Đã có tài khoản? Đăng nhập';
  static const signOut = 'Đăng xuất';

  static const authNameEmpty = 'Vui lòng nhập họ và tên.';
  static const authEmailEmpty = 'Vui lòng nhập email.';
  static const authEmailInvalid =
      'Email chưa đúng định dạng (ví dụ: ban@example.com).';
  static const authPasswordEmpty = 'Vui lòng nhập mật khẩu.';
  static const authPasswordShort = 'Mật khẩu cần ít nhất 8 ký tự.';
  static const authConfirmMismatch = 'Mật khẩu xác nhận không khớp.';
  static const authEmailTaken =
      'Email này đã được đăng ký. Hãy đăng nhập hoặc dùng email khác.';
  static const authBadCredentials = 'Email hoặc mật khẩu không đúng.';
  static const authStorageError =
      'Không truy cập được nơi lưu tài khoản trên máy. Vui lòng thử lại.';
  static const authGenericError = 'Đã có lỗi xảy ra. Vui lòng thử lại.';

  static const weekdays = <String>[
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ nhật',
  ];
}
