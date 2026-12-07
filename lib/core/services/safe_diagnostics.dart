import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum SafeDiagnosticEvent {
  appFrameworkError,
  appPlatformError,
  appZoneError,
  startupNotificationFailure,
  reminderRestoreFailure,
  localDataDecodeFailure,
  notificationFailure,
  reminderPlanValidationFailure,
  reminderActionFailure,
  providerFailure,
  careChatSaveFailure,
  careChatAttachmentFailure,
}

enum SafeErrorCategory {
  authentication,
  permission,
  network,
  timeout,
  invalidData,
  fileSystem,
  storage,
  platform,
  invalidState,
  unexpected,
}

SafeErrorCategory safeErrorCategory(Object error) {
  if (error is TimeoutException) return SafeErrorCategory.timeout;
  if (error is FormatException) return SafeErrorCategory.invalidData;
  if (error is FileSystemException) return SafeErrorCategory.fileSystem;
  if (error is SocketException || error is HttpException) {
    return SafeErrorCategory.network;
  }
  if (error is PlatformException) {
    switch (error.code.toLowerCase()) {
      case 'sign_in_failed':
      case 'unauthorized':
      case 'authentication_error':
        return SafeErrorCategory.authentication;
      case 'permission_denied':
        return SafeErrorCategory.permission;
      case 'network_error':
        return SafeErrorCategory.network;
      case 'timeout':
        return SafeErrorCategory.timeout;
      default:
        return SafeErrorCategory.platform;
    }
  }

  final type = error.runtimeType.toString().toLowerCase();
  if (type.contains('storage') || type.contains('key')) {
    return SafeErrorCategory.storage;
  }
  if (type.contains('auth') || type.contains('consent')) {
    return SafeErrorCategory.authentication;
  }
  if (type.contains('permission')) return SafeErrorCategory.permission;
  if (error is StateError) return SafeErrorCategory.invalidState;
  return SafeErrorCategory.unexpected;
}

/// Logs a fixed event and a safe category, never an exception message or value.
void logSafeFailure(SafeDiagnosticEvent event, Object error) {
  final category = safeErrorCategory(error).name;
  final type = kDebugMode ? ' type=${error.runtimeType}' : '';
  debugPrint('[ThalCare][${event.name}] category=$category$type');
}

String safeNotificationFailureMessage(
  Object error, {
  required String operation,
}) {
  final category = safeErrorCategory(error);
  return switch (category) {
    SafeErrorCategory.permission =>
      '$operation could not complete because notification permission is unavailable. Check notification and alarm settings, then retry.',
    SafeErrorCategory.timeout =>
      '$operation timed out. Check notification and alarm settings, then retry.',
    SafeErrorCategory.storage || SafeErrorCategory.fileSystem =>
      '$operation could not access device storage. Check available storage, then retry.',
    SafeErrorCategory.invalidData =>
      '$operation could not validate reminder settings. Review them and retry.',
    _ =>
      '$operation failed (${category.name}). Check notification and alarm settings, then retry.',
  };
}

String safeBackupImportFailureMessage(Object error) {
  if (error is FormatException) {
    final message = error.message;
    const safeModelMessages = {
      'Transfusion date is missing or invalid.',
      'Transfusion date is not a valid calendar date.',
      'Next transfusion date is missing or invalid.',
      'Next transfusion date is not a valid calendar date.',
      'Transfusion record timestamp is missing or invalid.',
      'Transfusion record timestamp is not a valid calendar date.',
      'Lab report date is missing or invalid.',
      'Lab report date is not a valid calendar date.',
      'Lab report timestamp is missing or invalid.',
      'Lab report timestamp is not a valid calendar date.',
      'Transfusion is missing its record ID.',
      'Lab report is missing its record ID.',
      'Transfusion hemoglobin must be a valid non-negative number.',
      'Transfusion volume must be a valid non-negative number.',
      'Lab report hemoglobin must be a valid non-negative number.',
      'Ferritin must be a valid non-negative number.',
      'WBC must be a valid non-negative number.',
      'Platelets must be a valid non-negative number.',
      'Transfusion records contain a duplicate record ID.',
      'Lab report records contain a duplicate record ID.',
      'Transfusion records must be a list.',
      'Lab report records must be a list.',
    };
    if (safeModelMessages.contains(message) ||
        RegExp(
          r'^(Transfusion|Lab report) record [0-9]+ is invalid\.$',
        ).hasMatch(message)) {
      return message;
    }
    return 'The backup contains invalid medical data. Check required dates, record IDs, and numeric fields, then retry. No records were imported.';
  }
  return 'The backup could not be validated. No records were imported. Check the file and retry.';
}
