import 'package:drift/drift.dart';

QueryExecutor openConnection() {
  return LazyDatabase(() async {
    throw UnsupportedError('Offline SQLite queue is not enabled on web.');
  });
}
