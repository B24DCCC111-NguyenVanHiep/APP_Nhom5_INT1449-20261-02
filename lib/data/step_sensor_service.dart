abstract class StepSensorService {
  Stream<int> get cumulativeSteps;

  Future<bool> requestPermission();

  Future<bool> hasPermission();
}
