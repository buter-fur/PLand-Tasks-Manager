Future<String?> readLocalSecret(String key) async => null;

Future<void> writeLocalSecret(String key, String value) async {
  throw UnsupportedError('local vault unavailable');
}

Future<void> deleteLocalSecret(String key) async {}
