class StepCalculator {
  const StepCalculator();

  /// Cảm biến giảm ít hơn mức này thì coi là mốc lưu từ phiên bản cũ bị phồng (do bước giả
  /// từ STEP_DETECTOR khi lắc máy), không phải máy khởi động lại.
  static const int rebootDropThreshold = 500;

  int delta(int? last, int current) {
    if (last == null) return 0;
    if (current <= 0) return 0;
    if (current >= last) return current - last;
    if (last - current < rebootDropThreshold) return 0;
    return current;
  }

  bool reachedGoal(int steps, int goal) {
    if (goal <= 0) return false;
    return steps >= goal;
  }

  double progress(int steps, int goal) {
    if (goal <= 0 || steps <= 0) return 0.0;
    final ratio = steps / goal;
    return ratio > 1.0 ? 1.0 : ratio;
  }

  int percent(int steps, int goal) => (progress(steps, goal) * 100).floor();
}
