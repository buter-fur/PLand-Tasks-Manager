import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<File> _file() async {
  final Directory dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  return File(dir.path + '/secret_vault.json');
}

Future<Map<String, String>> _readAll() async {
  try {
    final File f = await _file();
    if (!f.existsSync()) return <String, String>{};
    final Object? decoded = jsonDecode(await f.readAsString());
    if (decoded is Map) {
      return decoded.map((Object? k, Object? v) =>
          MapEntry<String, String>(k.toString(), v.toString()));
    }
  } catch (_) {}
  return <String, String>{};
}

Future<String?> readLocalSecret(String key) async {
  final Map<String, String> all = await _readAll();
  final String? value = all[key];
  return value == null || value.isEmpty ? null : value;
}

Future<void> writeLocalSecret(String key, String value) async {
  final Map<String, String> all = await _readAll();
  all[key] = value;
  final File f = await _file();
  await f.writeAsString(jsonEncode(all), flush: true);
  // 仅本人可读
  try {
    await Process.run('chmod', <String>['600', f.path]);
  } catch (_) {}
}

Future<void> deleteLocalSecret(String key) async {
  final Map<String, String> all = await _readAll();
  if (!all.containsKey(key)) return;
  all.remove(key);
  final File f = await _file();
  await f.writeAsString(jsonEncode(all), flush: true);
}
