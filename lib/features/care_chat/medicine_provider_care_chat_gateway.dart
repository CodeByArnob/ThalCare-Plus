import '../../core/care_chat/care_chat_gateway.dart';
import '../../core/providers/medicine_provider.dart';
import '../../shared/models/app_models.dart';

class MedicineProviderCareChatGateway implements CareChatGateway {
  MedicineProviderCareChatGateway(this._provider);

  final MedicineProvider _provider;

  @override
  CareChatDataSnapshot snapshot(DateTime now) => CareChatDataSnapshot(
    medicines: List.unmodifiable(_provider.medicines),
    labs: List.unmodifiable(_provider.labs),
    transfusions: List.unmodifiable(_provider.transfusions),
    settings: _provider.settings,
    doseStatus: _provider.doseStatus,
    dashboard: _provider.dashboardSummary,
    now: now,
    cyclePrediction: _provider.cyclePrediction,
  );

  @override
  Future<bool> saveMedicine(Medicine medicine) => _provider.saveMedicine(medicine);

  @override
  Future<bool> toggleMedicine(String id) => _provider.toggleMedicine(id);

  @override
  Future<bool> deleteMedicine(String id) => _provider.deleteMedicine(id);

  @override
  Future<void> saveLab(LabReport lab) => _provider.saveLab(lab);

  @override
  Future<void> saveTransfusion(Transfusion transfusion) =>
      _provider.saveTransfusion(transfusion);

  @override
  Future<void> markDoseTaken(String medicineId, String time) =>
      _provider.markDoseTaken(medicineId, time);

  @override
  Future<void> markDoseSkipped(String medicineId, String time) =>
      _provider.markDoseSkipped(medicineId, time);

  @override
  Future<void> snoozeDose(
    String medicineId,
    String time, {
    Duration duration = const Duration(minutes: 15),
  }) => _provider.snoozeDose(medicineId, time, duration: duration);

  @override
  Medicine? medicineById(String id) =>
      _provider.medicines.where((m) => m.id == id).firstOrNull;

  @override
  LabReport newLab({
    required DateTime date,
    required double hemoglobin,
    double? ferritin,
    double? wbc,
    int? platelets,
    required String notes,
  }) => _provider.newLab(
    date: date,
    hemoglobin: hemoglobin,
    ferritin: ferritin,
    wbc: wbc,
    platelets: platelets,
    notes: notes,
  );
}
