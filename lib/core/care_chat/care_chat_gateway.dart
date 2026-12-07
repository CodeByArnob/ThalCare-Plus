import '../../shared/models/app_models.dart';
import 'care_chat_models.dart';

export 'care_chat_models.dart' show CareChatDataSnapshot;

/// Bridges CareChat to existing ThalCare+ persistence APIs.
abstract class CareChatGateway {
  CareChatDataSnapshot snapshot(DateTime now);

  Future<bool> saveMedicine(Medicine medicine);
  Future<bool> toggleMedicine(String id);
  Future<bool> deleteMedicine(String id);
  Future<void> saveLab(LabReport lab);
  Future<void> saveTransfusion(Transfusion transfusion);
  Future<void> markDoseTaken(String medicineId, String time);
  Future<void> markDoseSkipped(String medicineId, String time);
  Future<void> snoozeDose(
    String medicineId,
    String time, {
    Duration duration = const Duration(minutes: 15),
  });

  Medicine? medicineById(String id);
  LabReport newLab({
    required DateTime date,
    required double hemoglobin,
    double? ferritin,
    double? wbc,
    int? platelets,
    required String notes,
  });
}
