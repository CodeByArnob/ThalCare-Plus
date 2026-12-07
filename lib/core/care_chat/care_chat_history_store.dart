import '../services/storage_service.dart';
import 'care_chat_models.dart';

class CareChatHistoryStore {
  CareChatHistoryStore(this._storage);

  static const _key = 'thalcare_care_chat_history';
  static const _maxMessages = 120;

  final StorageService _storage;

  Future<List<CareChatMessage>> load() async {
    await _storage.initialize();
    final raw = _storage.loadJson<List<dynamic>>(
      _key,
      (json) => json is List ? json : <dynamic>[],
    );
    if (raw == null) return [];
    return raw
        .whereType<Map>()
        .map((e) => CareChatMessage.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> save(List<CareChatMessage> messages) async {
    final trimmed = messages.length <= _maxMessages
        ? messages
        : messages.sublist(messages.length - _maxMessages);
    await _storage.saveJson(
      _key,
      trimmed.map((e) => e.toJson()).toList(),
    );
  }

  Future<void> clear() async {
    await _storage.saveJson(_key, <Map<String, dynamic>>[]);
  }
}
