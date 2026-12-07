import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/providers/medicine_provider.dart';
import 'core/services/background_task_queue.dart';
import 'core/services/haptic_service.dart';
import 'core/services/notification_service.dart';
import 'core/services/performance_monitor.dart';
import 'core/services/safe_diagnostics.dart';
import 'core/services/storage_service.dart';
import 'core/theme/app_theme.dart';
import 'features/home/home_screen.dart';
import 'features/meds/meds_screen.dart';
import 'features/more/more_screen.dart';
import 'features/reports/reports_screen.dart';
import 'features/transfusion/transfusion_screen.dart';
import 'shared/widgets/app_widgets.dart';
import 'shared/widgets/liquid_glass.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  PerformanceMonitor.configureImageCache();
  PerformanceMonitor.startDebugFrameTiming();
  FlutterError.onError = (details) {
    logSafeFailure(SafeDiagnosticEvent.appFrameworkError, details.exception);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logSafeFailure(SafeDiagnosticEvent.appPlatformError, error);
    return true;
  };

  NotificationService.initializeTimezone();

  final prefs = await SharedPreferences.getInstance();
  final storage = StorageService(prefs);
  try {
    await storage.initialize();
  } on StorageInitializationException catch (error) {
    runApp(
      StorageRecoveryApp(
        initialError: error,
        onRetry: () async {
          await storage.retryInitialization();
          _runMainApp(prefs, storage);
        },
      ),
    );
    return;
  } catch (_) {
    runApp(
      StorageRecoveryApp(
        initialError: const StorageInitializationException(
          StorageInitializationFailure.secureStorageError,
          'ThalCare+ could not safely open local storage. Your records have not been changed. Check the device storage and try again.',
        ),
        onRetry: () async {
          await storage.retryInitialization();
          _runMainApp(prefs, storage);
        },
      ),
    );
    return;
  }
  _runMainApp(prefs, storage);
}

void _runMainApp(SharedPreferences prefs, StorageService storage) {
  final notifications = NotificationService(prefs, storage: storage);
  final provider = MedicineProvider(
    storage: storage,
    notifications: notifications,
  );

  runZonedGuarded(
    () {
      runApp(
        MultiProvider(
          providers: [
            Provider<StorageService>.value(value: storage),
            Provider<NotificationService>.value(value: notifications),
            ChangeNotifierProvider<MedicineProvider>.value(value: provider),
          ],
          child: const ThalCareApp(),
        ),
      );
      unawaited(_startBackgroundServices(provider, notifications, storage));
    },
    (error, stack) {
      logSafeFailure(SafeDiagnosticEvent.appZoneError, error);
    },
  );
}

class StorageRecoveryApp extends StatefulWidget {
  const StorageRecoveryApp({
    required this.initialError,
    required this.onRetry,
    super.key,
  });

  final StorageInitializationException initialError;
  final Future<void> Function() onRetry;

  @override
  State<StorageRecoveryApp> createState() => _StorageRecoveryAppState();
}

class _StorageRecoveryAppState extends State<StorageRecoveryApp> {
  late StorageInitializationException _error = widget.initialError;
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    try {
      await widget.onRetry();
    } on StorageInitializationException catch (error) {
      if (mounted) setState(() => _error = error);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = const StorageInitializationException(
            StorageInitializationFailure.secureStorageError,
            'Secure storage is still unavailable. Your records have not been changed. Please resolve the device storage issue and retry.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ThalCare+ recovery',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.lock_outline, size: 48),
                  const SizedBox(height: 20),
                  Text(
                    'Your medical records could not be opened',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(_error.userMessage, textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _retrying ? null : _retry,
                    icon: _retrying
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: Text(_retrying ? 'Retrying…' : 'Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _startBackgroundServices(
  MedicineProvider provider,
  NotificationService notifications,
  StorageService storage,
) async {
  final stopwatch = Stopwatch()..start();
  try {
    await BackgroundTaskQueue.instance.enqueue(
      'notifications.initialize',
      notifications.initialize,
      priority: AppTaskPriority.high,
    );
  } catch (e) {
    logSafeFailure(SafeDiagnosticEvent.startupNotificationFailure, e);
  }
  await provider.load();
  debugPrint(
    '[Main] Background startup completed in ${stopwatch.elapsedMilliseconds}ms',
  );
  unawaited(
    BackgroundTaskQueue.instance.enqueue(
      'storage.maintenance',
      storage.runMaintenance,
      priority: AppTaskPriority.low,
    ),
  );
  unawaited(
    BackgroundTaskQueue.instance.enqueue(
      'reminders.restoreOnLaunch',
      () => _restoreRemindersOnLaunch(provider),
      priority: AppTaskPriority.low,
    ),
  );
}

/// Restore reminders on app launch.
/// Called after main initialization to ensure notifications are scheduled
/// if they were previously enabled.
Future<void> _restoreRemindersOnLaunch(MedicineProvider provider) async {
  try {
    debugPrint('[Main] Starting reminder restoration on launch');

    // Small delay to let the UI render first
    await Future.delayed(const Duration(milliseconds: 500));

    // Sync permission state first
    await provider.syncPermissionState(notify: false);

    // Restore if notifications are enabled AND notification permission is granted
    // (NotificationService falls back to approximate timing if exact alarms are off).
    if (provider.settings.notificationsEnabled) {
      if (provider.permissionStatus?.isNotificationGranted ?? false) {
        final ok = await provider.restoreNotifications();
        debugPrint('[Main] Reminder restoration result: $ok');

        // Also verify and reschedule any missing ones
        if (ok) {
          await provider.verifyNotifications();
        }
      } else {
        debugPrint(
          '[Main] Reminders enabled but notification permission missing - skipping restoration',
        );
      }
    } else {
      debugPrint('[Main] Reminders not enabled - no restoration needed');
    }
  } catch (e) {
    logSafeFailure(SafeDiagnosticEvent.reminderRestoreFailure, e);
  }
}

class ThalCareApp extends StatelessWidget {
  const ThalCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ThalCare+',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      darkTheme: buildAppDarkTheme(),
      themeMode: ThemeMode.light,
      home: const RootShell(),
    );
  }
}

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> with WidgetsBindingObserver {
  int _tab = 0;
  DateTime? _lastSync;
  late final List<Widget> _pages;
  static const _syncCooldown = Duration(seconds: 3);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pages = [
      HomeScreen(onTab: _selectTab),
      const TransfusionScreen(),
      const MedsScreen(),
      const ReportsScreen(),
      const MoreScreen(),
    ].toList(growable: false);
    debugPrint('[RootShell] initialized');
  }

  void _selectTab(int index) {
    if (_tab == index) return;
    AppHaptics.selection();
    setState(() => _tab = index);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        BackgroundTaskQueue.instance.resume();
        if (mounted) _onAppResumed();
        break;
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        BackgroundTaskQueue.instance.pause();
        PerformanceMonitor.trimMemory();
        break;
    }
  }

  /// Handle app resume - sync permission state and restore if needed
  Future<void> _onAppResumed() async {
    final now = DateTime.now();
    if (_lastSync != null && now.difference(_lastSync!) < _syncCooldown) {
      return;
    }
    _lastSync = now;

    final provider = context.read<MedicineProvider>();
    debugPrint('[RootShell] App resumed, syncing notification state');

    // Sync permission state (this updates the UI if permissions changed)
    await provider.syncPermissionState();

    // If notification permission is granted and reminders are enabled,
    // restore/upgrade schedules automatically (using exact or fallback mode).
    if (provider.settings.notificationsEnabled &&
        (provider.permissionStatus?.isNotificationGranted ?? false)) {
      debugPrint('[RootShell] Restoring notifications on resume');
      unawaited(provider.restoreNotifications());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = context.select<MedicineProvider, bool>(
      (provider) => provider.isLoading,
    );
    if (isLoading) {
      return const Scaffold(
        body: LiquidGlassBackdrop(child: AppLoadingState()),
      );
    }
    final media = MediaQuery.of(context);
    final floatingBarReserve =
        media.viewPadding.bottom +
        FloatingGlassTabBar.barHeight +
        FloatingGlassTabBar.outerBottomMargin;
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          const Positioned.fill(child: LiquidGlassBackdrop()),
          MediaQuery(
            data: media.copyWith(
              padding: media.padding.copyWith(
                bottom: floatingBarReserve > media.padding.bottom
                    ? floatingBarReserve
                    : media.padding.bottom,
              ),
            ),
            child: IndexedStack(
              index: _tab,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  RepaintBoundary(
                    child: TickerMode(enabled: i == _tab, child: _pages[i]),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: FloatingGlassTabBar(
        selectedIndex: _tab,
        onSelected: _selectTab,
        items: const [
          GlassTabItem(icon: Icons.home_rounded, label: 'Home'),
          GlassTabItem(icon: Icons.history_rounded, label: 'History'),
          GlassTabItem(icon: Icons.medication_rounded, label: 'Meds'),
          GlassTabItem(icon: Icons.bar_chart_rounded, label: 'Reports'),
          GlassTabItem(icon: Icons.more_horiz_rounded, label: 'More'),
        ],
      ),
    );
  }
}
