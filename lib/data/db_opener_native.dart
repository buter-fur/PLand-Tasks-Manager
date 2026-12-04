import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

Future<CommonDatabase> openPersistentDatabase() async {
  await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
  final directory = await getApplicationSupportDirectory();
  await directory.create(recursive: true);
  return sqlite3.open('${directory.path}/pland.sqlite3');
}

CommonDatabase openMemoryDatabase() => sqlite3.openInMemory();
