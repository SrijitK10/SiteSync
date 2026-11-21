import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';
import '../services/sync_queue_service.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final syncQueueServiceProvider = Provider<SyncQueueService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return SyncQueueService(db);
});

class SyncQueueCounts {
  final int pending;
  final int failed;
  final bool isSyncing;

  const SyncQueueCounts({
    this.pending = 0,
    this.failed = 0,
    this.isSyncing = false,
  });

  bool get isClean => pending == 0 && failed == 0;
  bool get hasErrors => failed > 0;
}

final pendingQueueCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchPendingCount();
});

final failedQueueCountProvider = StreamProvider<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.watchFailedCount();
});

final syncQueueStatusProvider = Provider<SyncQueueCounts>((ref) {
  final pending = ref.watch(pendingQueueCountProvider).asData?.value ?? 0;
  final failed = ref.watch(failedQueueCountProvider).asData?.value ?? 0;
  final service = ref.watch(syncQueueServiceProvider);

  return SyncQueueCounts(
    pending: pending,
    failed: failed,
    isSyncing: service.isProcessing,
  );
});
