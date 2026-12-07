import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_engine.dart';
import 'package:thalcare_flutter/core/care_chat/care_chat_gateway.dart';
import 'package:thalcare_flutter/core/services/safe_diagnostics.dart';
import 'package:thalcare_flutter/shared/models/app_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('safe failure logs category and event but not exception content', () {
    final output = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) output.add(message);
    };
    try {
      logSafeFailure(
        SafeDiagnosticEvent.providerFailure,
        StateError('Synthetic patient name, path C:\\private\\record.json'),
      );
    } finally {
      debugPrint = originalDebugPrint;
    }

    expect(output, hasLength(1));
    expect(output.single, contains('providerFailure'));
    expect(output.single, contains('invalidState'));
    expect(output.single, isNot(contains('Synthetic patient')));
    expect(output.single, isNot(contains('private')));
  });

  test('error categories preserve safe platform classification', () {
    expect(
      safeErrorCategory(
        PlatformException(code: 'sign_in_failed', message: 'synthetic token'),
      ),
      SafeErrorCategory.authentication,
    );
    expect(
      safeErrorCategory(FormatException('synthetic lab data')),
      SafeErrorCategory.invalidData,
    );
    expect(
      safeErrorCategory(StateError('synthetic private detail')),
      SafeErrorCategory.invalidState,
    );
  });

  test(
    'backup import failures preserve guidance without exception contents',
    () {
      const syntheticPrivateValue =
          'Synthetic Hb 5.1 at C:\\private\\backup.json';
      final message = safeBackupImportFailureMessage(
        FormatException(syntheticPrivateValue),
      );

      expect(message, contains('required dates'));
      expect(message, contains('No records were imported'));
      expect(message, isNot(contains(syntheticPrivateValue)));
      expect(message, isNot(contains('private')));
      expect(
        safeBackupImportFailureMessage(
          const FormatException('Transfusion date is missing or invalid.'),
        ),
        'Transfusion date is missing or invalid.',
      );
    },
  );

  test('CareChat save response never exposes raw exception text', () async {
    const secretError = 'Synthetic patient path C:\\private\\record.json';
    final engine = CareChatEngine(
      gateway: _FailingCareChatGateway(secretError),
    );
    final pending = engine.ingestUserText(
      'add medicine Hydrea 500 mg daily 8 am',
      now: DateTime(2026, 1, 1),
    );
    final result = await engine.confirmPending(now: DateTime(2026, 1, 1));

    expect(pending.pending, isNotNull);
    expect(result.pending, isNotNull);
    expect(
      result.assistantMessages.single.text,
      contains('draft is still available'),
    );
    expect(result.assistantMessages.single.text, isNot(contains(secretError)));
  });
}

class _FailingCareChatGateway implements CareChatGateway {
  const _FailingCareChatGateway(this.secretError);

  final String secretError;

  @override
  CareChatDataSnapshot snapshot(DateTime now) => CareChatDataSnapshot(
    medicines: const [],
    labs: const [],
    transfusions: const [],
    settings: const AppSettings(),
    doseStatus: DailyDoseStatus.emptyToday(),
    dashboard: const DashboardSummary(
      totalDoses: 0,
      takenDoses: 0,
      skippedDoses: 0,
      pendingDoses: 0,
      completionPercent: 0,
      transfusionStatus: '',
      activityCount7d: 0,
    ),
    now: now,
  );

  @override
  Future<bool> saveMedicine(Medicine medicine) async =>
      throw StateError(secretError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
