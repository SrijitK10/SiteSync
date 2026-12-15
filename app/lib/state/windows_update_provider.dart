import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/platform_utils.dart';
import '../services/windows_update_service.dart';

enum WindowsUpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  installing,
  error,
}

class WindowsUpdateState {
  const WindowsUpdateState({
    this.phase = WindowsUpdatePhase.idle,
    this.availableRelease,
    this.downloadProgress = 0,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.errorMessage,
    this.bannerDismissed = false,
  });

  final WindowsUpdatePhase phase;
  final WindowsReleaseInfo? availableRelease;
  final double downloadProgress;
  final int receivedBytes;
  final int totalBytes;
  final String? errorMessage;
  final bool bannerDismissed;

  bool get isBusy =>
      phase == WindowsUpdatePhase.checking ||
      phase == WindowsUpdatePhase.downloading ||
      phase == WindowsUpdatePhase.verifying ||
      phase == WindowsUpdatePhase.installing;

  bool get shouldShowBanner =>
      (isWindowsDesktop || isAndroidDevice) &&
      !bannerDismissed &&
      availableRelease != null &&
      (phase == WindowsUpdatePhase.available ||
          phase == WindowsUpdatePhase.downloading ||
          phase == WindowsUpdatePhase.verifying ||
          phase == WindowsUpdatePhase.installing);

  WindowsUpdateState copyWith({
    WindowsUpdatePhase? phase,
    WindowsReleaseInfo? availableRelease,
    bool clearAvailableRelease = false,
    double? downloadProgress,
    int? receivedBytes,
    int? totalBytes,
    String? errorMessage,
    bool clearError = false,
    bool? bannerDismissed,
  }) {
    return WindowsUpdateState(
      phase: phase ?? this.phase,
      availableRelease: clearAvailableRelease
          ? null
          : (availableRelease ?? this.availableRelease),
      downloadProgress: downloadProgress ?? this.downloadProgress,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      bannerDismissed: bannerDismissed ?? this.bannerDismissed,
    );
  }
}

class WindowsUpdateNotifier extends Notifier<WindowsUpdateState> {
  late final WindowsUpdateService _service = WindowsUpdateService();
  CancelToken? _downloadCancelToken;
  bool _startupChecked = false;

  @override
  WindowsUpdateState build() {
    ref.onDispose(() {
      _downloadCancelToken?.cancel('disposed');
    });
    return const WindowsUpdateState();
  }

  InstalledAppBuild get installedBuild => _service.installedBuild;

  bool get _isSupportedPlatform => isWindowsDesktop || isAndroidDevice;

  Future<void> checkOnStartup() async {
    if (_startupChecked || !_isSupportedPlatform) return;
    _startupChecked = true;
    await checkForUpdates(silent: true);
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (!_isSupportedPlatform || state.isBusy) return;

    if (!silent) {
      state = state.copyWith(
        phase: WindowsUpdatePhase.checking,
        clearError: true,
        bannerDismissed: false,
      );
    }

    try {
      final update = await _service.checkForUpdate();
      if (update != null) {
        state = state.copyWith(
          phase: WindowsUpdatePhase.available,
          availableRelease: update,
          clearError: true,
          bannerDismissed: false,
        );
      } else if (!silent) {
        state = state.copyWith(
          phase: WindowsUpdatePhase.upToDate,
          clearAvailableRelease: true,
          clearError: true,
        );
      }
    } catch (e) {
      debugPrint('Windows update check failed: $e');
      if (!silent) {
        state = state.copyWith(
          phase: WindowsUpdatePhase.error,
          errorMessage: extractErrorMessage(e),
        );
      }
    }
  }

  Future<void> downloadAndInstall() async {
    final release = state.availableRelease;
    if (!_isSupportedPlatform || release == null || state.isBusy) return;

    _downloadCancelToken?.cancel('restarted');
    final cancelToken = CancelToken();
    _downloadCancelToken = cancelToken;

    state = state.copyWith(
      phase: WindowsUpdatePhase.downloading,
      downloadProgress: 0,
      receivedBytes: 0,
      totalBytes: release.expectedSize ?? 0,
      clearError: true,
      bannerDismissed: false,
    );

    try {
      final installerPath = await _service.downloadAndVerifyInstaller(
        release,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          final resolvedTotal =
              total > 0 ? total : (release.expectedSize ?? 0);
          final progress = resolvedTotal > 0
              ? (received / resolvedTotal).clamp(0.0, 1.0)
              : 0.0;
          state = state.copyWith(
            phase: progress >= 1.0
                ? WindowsUpdatePhase.verifying
                : WindowsUpdatePhase.downloading,
            downloadProgress: progress,
            receivedBytes: received,
            totalBytes: resolvedTotal,
          );
        },
      );

      state = state.copyWith(
        phase: WindowsUpdatePhase.installing,
        downloadProgress: 1.0,
      );

      await _service.installAndRestart(installerPath);
      if (isAndroidDevice) {
        // Android opens the system package installer activity while this app
        // stays alive; return to available state so the user can retry if needed.
        state = state.copyWith(
          phase: WindowsUpdatePhase.available,
          downloadProgress: 0,
        );
      }
    } catch (e) {
      if (e is DioException && e.type == DioExceptionType.cancel) {
        state = state.copyWith(
          phase: WindowsUpdatePhase.available,
          downloadProgress: 0,
        );
        return;
      }
      debugPrint('Windows update install failed: $e');
      state = state.copyWith(
        phase: WindowsUpdatePhase.error,
        errorMessage: extractErrorMessage(e),
      );
    }
  }

  void dismissBanner() {
    if (state.isBusy) return;
    state = state.copyWith(bannerDismissed: true);
  }
}

final windowsUpdateProvider =
    NotifierProvider<WindowsUpdateNotifier, WindowsUpdateState>(
  WindowsUpdateNotifier.new,
);
