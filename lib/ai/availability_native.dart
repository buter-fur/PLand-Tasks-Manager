import 'dart:io';

Future<bool> hasNetworkConnection({String? apiBase}) async {
  final host = Uri.tryParse(apiBase?.trim() ?? '')?.host.toLowerCase();
  if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
    return true;
  }
  try {
    final addresses = await InternetAddress.lookup(host == null || host.isEmpty
            ? 'example.com'
            : host)
        .timeout(const Duration(seconds: 3));
    return addresses.isNotEmpty;
  } catch (_) {
    return false;
  }
}
