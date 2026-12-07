import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:thalcare_flutter/main.dart';
import 'package:thalcare_flutter/core/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, String> secureValues;
  late Map<String, String> lastSecureOptions;
  const secureChannel = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    secureValues = {};
    lastSecureOptions = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, (call) async {
          final args = Map<Object?, Object?>.from(call.arguments as Map);
          lastSecureOptions = Map<String, String>.from(args['options'] as Map);
          final key = args['key'] as String?;
          switch (call.method) {
            case 'read':
              return secureValues[key];
            case 'write':
              secureValues[key!] = args['value'] as String;
              return null;
            case 'delete':
              secureValues.remove(key);
              return null;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, null);
  });

  test(
    'missing key preserves encrypted clinical values and creates no key',
    () async {
      const existing = 'tcenc:v1:synthetic:synthetic:synthetic';
      SharedPreferences.setMockInitialValues({'thalcare_medicines': existing});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);

      await expectLater(
        storage.initialize(),
        throwsA(
          isA<StorageInitializationException>().having(
            (error) => error.failure,
            'failure',
            StorageInitializationFailure.missingKey,
          ),
        ),
      );

      expect(prefs.getString('thalcare_medicines'), existing);
      expect(secureValues, isEmpty);
      expect(lastSecureOptions['resetOnError'], 'false');
    },
  );

  test('authentication failure is reported and ciphertext is retained', () async {
    const keyName = 'thalcare_storage_aes_key_v1';
    final rawKey = List<int>.filled(32, 7);
    final keyValue = base64UrlEncode(rawKey);
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode('synthetic clinical payload'),
      secretKey: SecretKey(rawKey),
      nonce: List<int>.filled(12, 3),
    );
    final alteredMac = List<int>.from(box.mac.bytes)..[0] ^= 1;
    final existing =
        'tcenc:v1:${base64UrlEncode(box.nonce)}:${base64UrlEncode(alteredMac)}:${base64UrlEncode(box.cipherText)}';
    secureValues[keyName] = keyValue;
    SharedPreferences.setMockInitialValues({'thalcare_medicines': existing});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);

    await expectLater(
      storage.initialize(),
      throwsA(
        isA<StorageInitializationException>().having(
          (error) => error.failure,
          'failure',
          StorageInitializationFailure.corruptedData,
        ),
      ),
    );

    expect(prefs.getString('thalcare_medicines'), existing);
    expect(secureValues[keyName], keyValue);
  });

  testWidgets('recovery screen stays gated and offers retry', (tester) async {
    var retryCalls = 0;
    await tester.pumpWidget(
      StorageRecoveryApp(
        initialError: const StorageInitializationException(
          StorageInitializationFailure.missingKey,
          'Synthetic recovery message.',
        ),
        onRetry: () async {
          retryCalls++;
          throw const StorageInitializationException(
            StorageInitializationFailure.missingKey,
            'Synthetic recovery message.',
          );
        },
      ),
    );

    expect(
      find.text('Your medical records could not be opened'),
      findsOneWidget,
    );
    expect(find.text('Synthetic recovery message.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(retryCalls, 1);
    expect(find.text('Synthetic recovery message.'), findsOneWidget);
  });
}
