import '../models/daily_steps.dart';

enum StepGoalLevel { achieved, near, low }

class StepStatistics {
  const StepStatistics({
    required this.days,
    required this.totalSteps,
    required this.averageSteps,
    required this.daysReachedGoal,
    required this.bestDaySteps,
    required this.bestDayDate,
    required this.dailyGoal,
  });

  final List<DailySteps> days;
  final int totalSteps;
  final double averageSteps;
  final int daysReachedGoal;
  final int bestDaySteps;

  final DateTime? bestDayDate;
  final int dailyGoal;

  int get numberOfDays => days.length;
  DateTime get startDate => days.first.date;
  DateTime get endDate => days.last.date;
}

class StatsCalculator {
  const StatsCalculator._();

  static StepGoalLevel classifyGoalLevel({
    required int steps,
    required int dailyGoal,
  }) {
    if (steps < 0) {
      throw ArgumentError.value(steps, 'steps', 'Không được âm');
    }
    if (dailyGoal <= 0) {
      throw ArgumentError.value(dailyGoal, 'dailyGoal', 'Phải > 0');
    }
    if (steps >= dailyGoal) return StepGoalLevel.achieved;
    if (steps / dailyGoal >= 0.8) return StepGoalLevel.near;
    return StepGoalLevel.low;
  }

  static DateTime dateOnly(DateTime value) => DailySteps.dayOf(value);

  static DateTime startDateFor(DateTime endDate, int numberOfDays) {
    if (numberOfDays <= 0) {
      throw ArgumentError.value(numberOfDays, 'numberOfDays', 'Phải > 0');
    }
    final end = dateOnly(endDate);
    return DateTime(end.year, end.month, end.day - numberOfDays + 1);
  }

  static StepStatistics calculate({
    required Iterable<DailySteps> records,
    required int numberOfDays,
    required int dailyGoal,
    DateTime? referenceDate,
  }) {
    if (numberOfDays <= 0) {
      throw ArgumentError.value(numberOfDays, 'numberOfDays', 'Phải > 0');
    }
    if (dailyGoal <= 0) {
      throw ArgumentError.value(dailyGoal, 'dailyGoal', 'Phải > 0');
    }

    final end = dateOnly(referenceDate ?? DateTime.now());
    final start = startDateFor(end, numberOfDays);
    final byDate = <DateTime, int>{};

    for (final record in records) {
      if (record.steps < 0) {
        throw ArgumentError.value(record.steps, 'steps', 'Không được âm');
      }
      final day = dateOnly(record.date);
      if (day.isBefore(start) || day.isAfter(end)) continue;
      final previous = byDate[day];
      if (previous == null || record.steps > previous) {
        byDate[day] = record.steps;
      }
    }

    final days = List<DailySteps>.unmodifiable(
      List<DailySteps>.generate(numberOfDays, (index) {
        final day = DateTime(start.year, start.month, start.day + index);
        return DailySteps(day, byDate[day] ?? 0);
      }),
    );

    var sum = 0;
    var reached = 0;
    var best = 0;
    DateTime? bestDate;

    for (final day in days) {
      sum += day.steps;
      if (day.steps >= dailyGoal) reached++;
      if (day.steps > best) {
        best = day.steps;
        bestDate = day.date;
      }
    }

    return StepStatistics(
      days: days,
      totalSteps: sum,
      averageSteps: sum / numberOfDays,
      daysReachedGoal: reached,
      bestDaySteps: best,
      bestDayDate: bestDate,
      dailyGoal: dailyGoal,
    );
  }
}
