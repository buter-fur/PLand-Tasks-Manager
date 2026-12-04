import 'package:sqlite3/wasm.dart';

Future<CommonDatabase> openPersistentDatabase() async {
  final sqlite = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
  final fileSystem = await IndexedDbFileSystem.open(dbName: 'pland');
  sqlite.registerVirtualFileSystem(fileSystem, makeDefault: true);
  return sqlite.open('/pland.sqlite3');
}

CommonDatabase openMemoryDatabase() {
  throw UnsupportedError('Web 测试请通过 AppDatabase.open() 打开持久化数据库。');
}
