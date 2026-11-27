import '../models/daily_steps.dart';
import 'step_repository.dart';

class InMemoryStepRepository implements StepRepository {
  final Map<String, DailySteps> _days = {};
  int _goal = 8000;
  int? _lastSensorValue;

  @override
  Future<void> saveDay(DailySteps day) async {
    _days[day.key] = day;
  }

  @override
  Future<DailySteps?> getDay(DateTime date) async {
    final key = DailySteps(date, 0).key;
    return _days[key];
  }

  @override
  Future<List<DailySteps>> getRange(DateTime from, DateTime to) async {
    final fromDay = DailySteps.dayOf(from);
    final toDay = DailySteps.dayOf(to);

    final result = _days.values.where((d) {
      return (d.date.isAtSameMomentAs(fromDay) || d.date.isAfter(fromDay)) &&
          (d.date.isAtSameMomentAs(toDay) || d.date.isBefore(toDay));
    }).toList();

    result.sort((a, b) => a.date.compareTo(b.date));
    return result;
  }

  @override
  Future<int> getGoal() async => _goal;

  @override
  Future<void> setGoal(int goal) async {
    if (goal <= 0) {
      throw StepRepositoryException(
        'Mục tiêu số bước phải lớn hơn 0 (nhận $goal)',
      );
    }
    _goal = goal;
  }

  @override
  Future<int?> getLastSensorValue() async => _lastSensorValue;

  @override
  Future<void> setLastSensorValue(int value) async {
    _lastSensorValue = value;
  }
}
