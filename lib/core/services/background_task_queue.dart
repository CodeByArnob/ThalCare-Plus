import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

enum AppTaskPriority { high, normal, low }

class BackgroundTaskQueue {
  BackgroundTaskQueue._();

  static final BackgroundTaskQueue instance = BackgroundTaskQueue._();

  final _high = Queue<_QueuedTask<Object?>>();
  final _normal = Queue<_QueuedTask<Object?>>();
  final _low = Queue<_QueuedTask<Object?>>();

  bool _running = false;
  bool _paused = false;

  Future<T> enqueue<T>(
    String label,
    Future<T> Function() task, {
    AppTaskPriority priority = AppTaskPriority.normal,
  }) {
    final completer = Completer<T>();
    final queued = _QueuedTask<T>(label, task, completer);
    switch (priority) {
      case AppTaskPriority.high:
        _high.add(queued);
        break;
      case AppTaskPriority.normal:
        _normal.add(queued);
        break;
      case AppTaskPriority.low:
        _low.add(queued);
        break;
    }
    scheduleMicrotask(_drain);
    return completer.future;
  }

  void pause() {
    _paused = true;
    if (kDebugMode) debugPrint('[TaskQueue] paused');
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    if (kDebugMode) debugPrint('[TaskQueue] resumed');
    scheduleMicrotask(_drain);
  }

  Future<void> _drain() async {
    if (_running || _paused) return;
    _running = true;
    try {
      while (!_paused) {
        final task = _next();
        if (task == null) return;
        final sw = Stopwatch()..start();
        try {
          final result = await task.run();
          task.complete(result);
          if (kDebugMode && sw.elapsedMilliseconds > 16) {
            debugPrint(
              '[TaskQueue] ${task.label} finished in ${sw.elapsedMilliseconds}ms',
            );
          }
        } catch (e, stack) {
          task.completeError(e, stack);
        }
        await Future<void>.delayed(Duration.zero);
      }
    } finally {
      _running = false;
    }
  }

  _QueuedTask<Object?>? _next() {
    if (_high.isNotEmpty) return _high.removeFirst();
    if (_normal.isNotEmpty) return _normal.removeFirst();
    if (_low.isNotEmpty) return _low.removeFirst();
    return null;
  }
}

class _QueuedTask<T> {
  const _QueuedTask(this.label, this._task, this._completer);

  final String label;
  final Future<T> Function() _task;
  final Completer<T> _completer;

  Future<T> run() => _task();

  void complete(Object? value) {
    if (!_completer.isCompleted) _completer.complete(value as T);
  }

  void completeError(Object error, StackTrace stack) {
    if (!_completer.isCompleted) _completer.completeError(error, stack);
  }
}
