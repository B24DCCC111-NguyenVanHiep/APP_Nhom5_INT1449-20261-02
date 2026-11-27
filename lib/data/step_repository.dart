import '../models/daily_steps.dart';

abstract class StepRepository {
  Future<void> saveDay(DailySteps day);
  Future<DailySteps?> getDay(DateTime date);

  Future<List<DailySteps>> getRange(DateTime from, DateTime to);

  Future<int> getGoal();
  Future<void> setGoal(int goal);

  Future<int?> getLastSensorValue();
  Future<void> setLastSensorValue(int value);
}

class StepRepositoryException implements Exception {
  StepRepositoryException(this.message);
  final String message;
  @override
  String toString() => message;
}
