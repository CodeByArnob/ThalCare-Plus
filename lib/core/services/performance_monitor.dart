import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart';

class PerformanceMonitor {
  const PerformanceMonitor._();

  static bool _started = false;

  static void configureImageCache() {
    final cache = PaintingBinding.instance.imageCache;
    cache.maximumSize = 120;
    cache.maximumSizeBytes = 48 << 20;
    if (kDebugMode) {
      debugPrint(
        '[Perf] image cache limit ${cache.maximumSize} items / '
        '${cache.maximumSizeBytes >> 20}MB',
      );
    }
  }

  static void startDebugFrameTiming() {
    if (!kDebugMode || _started) return;
    _started = true;
    SchedulerBinding.instance.addTimingsCallback((timings) {
      for (final timing in timings) {
        final buildMs = timing.buildDuration.inMilliseconds;
        final rasterMs = timing.rasterDuration.inMilliseconds;
        if (buildMs > 16 || rasterMs > 16) {
          debugPrint(
            '[Perf] slow frame build=${buildMs}ms raster=${rasterMs}ms',
          );
        }
      }
    });
  }

  static void trimMemory() {
    PaintingBinding.instance.imageCache.clearLiveImages();
    PaintingBinding.instance.imageCache.clear();
    if (kDebugMode) debugPrint('[Perf] image cache trimmed');
  }
}
