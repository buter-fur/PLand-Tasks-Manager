import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'parser.dart';
import 'key_vault.dart';
import 'text_repair.dart';
import 'prompts.dart';

class AiClientException implements Exception {
  final String message;

  const AiClientException(this.message);

  @override
  String toString() => message;
}

class AiClient {
  static const String _apiKeyStorageKey = 'pland_ai_api_key';
  static const Duration _requestTimeout = Duration(seconds: 30);

  final http.Client _httpClient;
  final FlutterSecureStorage _storage;

  AiClient({
    http.Client? httpClient,
    FlutterSecureStorage? storage,
  })  : _httpClient = httpClient ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage();

  Future<String?> readApiKey() async {
    try {
      final String? value = await _storage.read(key: _apiKeyStorageKey);
      final String? normalized = value?.trim();
      if (normalized != null && normalized.isNotEmpty) return normalized;
    } catch (_) {
      // 钥匙串不可用（未签名/无 team 的 debug 包常见），退回本机文件
    }
    try {
      final String? local = await readLocalSecret(_apiKeyStorageKey);
      return local;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveApiKey(String value) async {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      throw const AiClientException('API Key 不能为空。');
    }
    try {
      await _storage.write(key: _apiKeyStorageKey, value: normalized);
      return;
    } catch (_) {
      // 落到本机文件（仅本人可读），保证功能可用
    }
    try {
      await writeLocalSecret(_apiKeyStorageKey, normalized);
    } catch (_) {
      throw const AiClientException('API Key 保存失败，请检查磁盘权限。');
    }
  }

  Future<void> clearApiKey() async {
    try {
      await _storage.delete(key: _apiKeyStorageKey);
    } catch (_) {}
    try {
      await deleteLocalSecret(_apiKeyStorageKey);
    } catch (_) {}
  }

  Future<String> complete({
    required String apiBase,
    required String model,
    required String systemPrompt,
    required String userPrompt,
    Uint8List? imageBytes,
    String? imageMimeType,
  }) async {
    final endpoint = chatCompletionsUri(apiBase);
    if (model.trim().isEmpty) {
      throw const AiClientException('模型名称不能为空。');
    }
    final key = await readApiKey();
    if (key == null) {
      throw const AiClientException('请先在设置中填写 API Key。');
    }

    final userContent = _buildUserContent(
      userPrompt,
      imageBytes,
      imageMimeType,
    );
    final body = jsonEncode(<String, Object?>{
      'model': model.trim(),
      'temperature': 0.2,
      'stream': false,
      'messages': <Map<String, Object?>>[
        <String, Object?>{'role': 'system', 'content': systemPrompt},
        <String, Object?>{'role': 'user', 'content': userContent},
      ],
    });

    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _postOnce(
          endpoint: endpoint,
          apiKey: key,
          body: body,
        );
      } on AiClientException {
        if (attempt == 1) {
          rethrow;
        }
      }
    }
    throw const AiClientException('请求失败，请稍后重试。');
  }

  Future<String> _postOnce({
    required Uri endpoint,
    required String apiKey,
    required String body,
  }) async {
    final http.Response response;
    try {
      response = await _httpClient
          .post(
            endpoint,
            headers: <String, String>{
              'Content-Type': 'application/json; charset=utf-8',
              'Authorization': 'Bearer $apiKey',
            },
            body: body,
          )
          .timeout(_requestTimeout);
    } on TimeoutException {
      throw const AiClientException('请求超时，请稍后重试。');
    } on http.ClientException {
      throw const AiClientException('网络连接失败，请检查网络或接口地址。');
    } catch (_) {
      throw const AiClientException('网络请求失败，请稍后重试。');
    }

    if (response.statusCode != 200) {
      final String hint = response.statusCode == 401 || response.statusCode == 403
          ? 'API Key 无效或没有权限。'
          : response.statusCode == 404
              ? '接口地址不对，检查是否填到了正确的域名。'
              : '请稍后重试。';
      throw AiClientException('服务返回 HTTP ' + response.statusCode.toString() + '。' + hint);
    }
    // 服务端常常只回 application/json 不带 charset，http 会按 latin1 解码 → 中文乱码
    final String responseText = decodeResponseText(response.bodyBytes);
    if (responseText.trim().isEmpty) {
      throw const AiClientException('服务返回了空响应，请重试。');
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(responseText);
    } on FormatException {
      throw const AiClientException('服务返回了无法解析的响应。');
    }
    final content = _responseText(decoded);
    if (content == null || content.trim().isEmpty) {
      throw const AiClientException('服务未返回有效内容，请重试。');
    }
    // 模型若把收到的乱码原样吐回来，这里再兜一次
    return repairMojibake(content.trim());
  }

  Object _buildUserContent(
    String text,
    Uint8List? imageBytes,
    String? imageMimeType,
  ) {
    if (imageBytes == null || imageBytes.isEmpty) {
      return text;
    }
    final mimeType = imageMimeType?.trim().toLowerCase();
    if (mimeType != 'image/jpeg' && mimeType != 'image/png') {
      throw const AiClientException('仅支持 JPEG 或 PNG 图片。');
    }
    final dataUrl = 'data:$mimeType;base64,${base64Encode(imageBytes)}';
    return <Map<String, Object?>>[
      <String, Object?>{'type': 'text', 'text': text},
      <String, Object?>{
        'type': 'image_url',
        'image_url': <String, String>{'url': dataUrl},
      },
    ];
  }

  static Uri chatCompletionsUri(String apiBase) {
    var normalized = apiBase.trim().replaceFirst(RegExp(r'/+$'), '');
    if (normalized.isNotEmpty &&
        !normalized.startsWith('http://') &&
        !normalized.startsWith('https://')) {
      normalized = 'https://' + normalized;
    }
    final uri = Uri.tryParse(normalized);
    if (normalized.isEmpty ||
        uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      throw const AiClientException('接口地址无效，请检查 API Base。');
    }
    return Uri.parse('$normalized/chat/completions');
  }

  static String? _responseText(dynamic decoded) {
    if (decoded is! Map<String, dynamic>) {
      return null;
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      return null;
    }
    final first = choices.first;
    if (first is! Map<String, dynamic>) {
      return null;
    }
    final message = first['message'];
    if (message is! Map<String, dynamic>) {
      return null;
    }
    final content = message['content'];
    if (content is String) {
      return content;
    }
    if (content is List) {
      final parts = <String>[];
      for (final part in content) {
        if (part is Map<String, dynamic> && part['text'] is String) {
          parts.add(part['text'] as String);
        }
      }
      return parts.isEmpty ? null : parts.join('\n');
    }
    return null;
  }

  void close() {
    _httpClient.close();
  }
}

class AiImportException implements Exception {
  final String message;

  const AiImportException(this.message);

  @override
  String toString() => message;
}

class AiImportService {
  final AiClient _client;
  final AiTaskParser _parser;

  AiImportService({
    AiClient? client,
    AiTaskParser parser = const AiTaskParser(),
  })  : _client = client ?? AiClient(),
        _parser = parser;

  Future<List<AiTaskDraft>> importDrafts({
    required String apiBase,
    required String model,
    required String text,
    Uint8List? imageBytes,
    String? imageMimeType,
  }) async {
    final firstOutput = await _client.complete(
      apiBase: apiBase,
      model: model,
      systemPrompt: taskExtractionSystemPrompt,
      userPrompt: text,
      imageBytes: imageBytes,
      imageMimeType: imageMimeType,
    );
    try {
      return _parser.parse(firstOutput);
    } on FormatException {
      final repairedOutput = await _client.complete(
        apiBase: apiBase,
        model: model,
        systemPrompt: repairJsonSystemPrompt,
        userPrompt: buildRepairJsonUserPrompt(firstOutput),
      );
      try {
        return _parser.parse(repairedOutput);
      } on FormatException {
        throw const AiImportException('无法识别，请改用手动新建');
      }
    }
  }
}


/// 统一按 UTF-8 解码响应体，避免服务端未声明 charset 时中文乱码。
String decodeResponseText(List<int> bytes) {
  return utf8.decode(bytes, allowMalformed: true);
}
