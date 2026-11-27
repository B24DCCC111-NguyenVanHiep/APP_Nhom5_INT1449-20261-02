import 'strings.dart';

String formatSteps(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return value < 0 ? '-$buffer' : buffer.toString();
}

String formatDecimal(double value, {int digits = 1}) =>
    value.toStringAsFixed(digits).replaceAll('.', ',');

String formatDateVi(DateTime d) {
  final day = d.day.toString().padLeft(2, '0');
  final month = d.month.toString().padLeft(2, '0');
  return '${AppStrings.weekdays[d.weekday - 1]}, $day/$month/${d.year}';
}

String greetingFor(int hour) {
  if (hour >= 5 && hour < 11) return AppStrings.greetingMorning;
  if (hour >= 11 && hour < 18) return AppStrings.greetingAfternoon;
  return AppStrings.greetingEvening;
}
