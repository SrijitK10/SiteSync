import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'app_database.g.dart';

class SyncQueueItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get clientSyncId => text().unique()();
  TextColumn get endpoint => text()();
  TextColumn get method => text()(); // 'POST', 'PATCH', 'PUT', 'DELETE'
  TextColumn get payload => text()(); // JSON string
  TextColumn get localFilePath => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))(); // 'pending', 'syncing', 'failed', 'completed'
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(tables: [SyncQueueItems])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(QueryExecutor e) : super(e);

  @override
  int get schemaVersion => 1;

  Future<int> enqueueItem({
    required String clientSyncId,
    required String endpoint,
    required String method,
    required String payload,
    String? localFilePath,
  }) {
    return into(syncQueueItems).insertOnConflictUpdate(
      SyncQueueItemsCompanion(
        clientSyncId: Value(clientSyncId),
        endpoint: Value(endpoint),
        method: Value(method),
        payload: Value(payload),
        localFilePath: Value(localFilePath),
        status: const Value('pending'),
        retryCount: const Value(0),
        createdAt: Value(DateTime.now()),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<List<SyncQueueItem>> getPendingItems() {
    return (select(syncQueueItems)
          ..where((t) => t.status.isIn(['pending', 'failed']))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  Stream<int> watchPendingCount() {
    final count = syncQueueItems.id.count();
    final query = selectOnly(syncQueueItems)
      ..addColumns([count])
      ..where(syncQueueItems.status.equals('pending'));
    return query.map((row) => row.read(count) ?? 0).watchSingle();
  }

  Stream<int> watchFailedCount() {
    final count = syncQueueItems.id.count();
    final query = selectOnly(syncQueueItems)
      ..addColumns([count])
      ..where(syncQueueItems.status.equals('failed'));
    return query.map((row) => row.read(count) ?? 0).watchSingle();
  }

  Future<void> markItemSyncing(int id) {
    return (update(syncQueueItems)..where((t) => t.id.equals(id))).write(
      SyncQueueItemsCompanion(
        status: const Value('syncing'),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> markItemCompleted(int id) {
    return (delete(syncQueueItems)..where((t) => t.id.equals(id))).go();
  }

  Future<void> markItemFailed(int id, String error) async {
    final item = await (select(syncQueueItems)..where((t) => t.id.equals(id))).getSingleOrNull();
    final newRetries = (item?.retryCount ?? 0) + 1;
    await (update(syncQueueItems)..where((t) => t.id.equals(id))).write(
      SyncQueueItemsCompanion(
        status: const Value('failed'),
        retryCount: Value(newRetries),
        lastError: Value(error),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> resetFailedItemsToPending() {
    return (update(syncQueueItems)..where((t) => t.status.equals('failed'))).write(
      SyncQueueItemsCompanion(
        status: const Value('pending'),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'sitesync_queue.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
