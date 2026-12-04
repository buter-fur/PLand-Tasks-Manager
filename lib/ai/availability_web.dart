import 'package:web/web.dart' as web;

Future<bool> hasNetworkConnection({String? apiBase}) async {
  return web.window.navigator.onLine;
}
