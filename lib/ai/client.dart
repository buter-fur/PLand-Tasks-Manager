import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'parser.dart';
import 'key_vault.dart';
import 'merge.dart';
import 'segmenter.dart';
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

class AiImportProgress {
  /// 当前正在识别的段号（从 1 开始）；核对截止时间时为 0。
  final int segment;
  final int total;
  final bool checkingDeadlines;

  const AiImportProgress({
    this.segment = 0,
    this.total = 0,
    this.checkingDeadlines = false,
  });

  String get label {
    if (checkingDeadlines) {
      return '正在核对截止时间';
    }
    if (total <= 1) {
      return '正在识别';
    }
    final current = segment < 1 ? 1 : (segment > total ? total : segment);
    return '正在识别第 ' + current.toString() + '/' + total.toString() + ' 段';
  }
}

class AiImportResult {
  final List<AiTaskDraft> drafts;

  /// 分段识别时成功识别的段数 / 总段数 / 失败的段数。
  final int segments;
  final int failedSegments;

  const AiImportResult({
    required this.drafts,
    this.segments = 1,
    this.failedSegments = 0,
  });

  bool get partial => failedSegments > 0;
}

class AiImportService {
  final AiClient _client;
  final AiTaskParser _parser;

  /// 核对截止时间时随原文一起送出的字符上限。
  static const int deadlineDocumentChars = 14000;

  AiImportService({
    AiClient? client,
    AiTaskParser parser = const AiTaskParser(),
  })  : _client = client ?? AiClient(),
        _parser = parser;

  /// 一次导入 = 切段 → 逐段识别 → 合并去重 → 补齐截止时间。
  /// 长文档不会因为只送了一次就只识别出开头一小部分。
  Future<AiImportResult> importDrafts({
    required String apiBase,
    required String model,
    required String text,
    Uint8List? imageBytes,
    String? imageMimeType,
    DateTime? now,
    void Function(AiImportProgress progress)? onProgress,
  }) async {
    final today = now ?? DateTime.now();
    final trimmed = text.trim();
    final hasImage = imageBytes != null && imageBytes.isNotEmpty;
    if (hasImage) {
      onProgress?.call(const AiImportProgress(segment: 1, total: 1));
      final drafts = await _extractOnce(
        apiBase: apiBase,
        model: model,
        prompt: trimmed,
        imageBytes: imageBytes,
        imageMimeType: imageMimeType,
      );
      return AiImportResult(drafts: drafts);
    }

    final segments = splitForExtraction(trimmed);
    if (segments.isEmpty) {
      throw const AiImportException('没有可识别的文字，请粘贴作业要求或选择文件。');
    }
    final header = segments.length > 1 ? documentHeader(trimmed) : '';
    final collected = <AiTaskDraft>[];
    var failed = 0;
    Object? firstError;

    for (var index = 0; index < segments.length; index++) {
      onProgress?.call(AiImportProgress(
        segment: index + 1,
        total: segments.length,
      ));
      final prompt = buildExtractionUserPrompt(
        segment: segments[index],
        index: index,
        total: segments.length,
        header: header,
        today: today,
      );
      try {
        collected.addAll(await _extractOnce(
          apiBase: apiBase,
          model: model,
          prompt: prompt,
        ));
      } on AiClientException catch (error) {
        firstError ??= error;
        failed++;
      } on AiImportException catch (error) {
        firstError ??= error;
        failed++;
      }
      if (index == 0 && collected.isEmpty && firstError != null) {
        // 第一段就失败，多半是地址、Key 或网络的问题，直接报出来。
        throw firstError;
      }
    }

    var drafts = rollPastDeadlinesForward(mergeTaskDrafts(collected), today);
    if (drafts.isEmpty) {
      return AiImportResult(
        drafts: const <AiTaskDraft>[],
        segments: segments.length,
        failedSegments: failed,
      );
    }
    final needsDeadline =
        drafts.any((draft) => draft.dueAt == null) && mayContainDates(trimmed);
    if (needsDeadline) {
      onProgress?.call(AiImportProgress(
        segment: 0,
        total: segments.length,
        checkingDeadlines: true,
      ));
      try {
        drafts = rollPastDeadlinesForward(
          applyDeadlinePatches(
            drafts,
            await _resolveDeadlines(
              apiBase: apiBase,
              model: model,
              drafts: drafts,
              document: trimmed,
              today: today,
            ),
          ),
          today,
        );
      } on AiClientException {
        // 补时间失败不影响已经识别出来的任务，用户可手动选截止时间。
      } on FormatException {
        // 同上。
      } on AiImportException {
        // 同上。
      }
    }
    return AiImportResult(
      drafts: drafts,
      segments: segments.length,
      failedSegments: failed,
    );
  }

  Future<List<AiTaskDraft>> _extractOnce({
    required String apiBase,
    required String model,
    required String prompt,
    Uint8List? imageBytes,
    String? imageMimeType,
  }) async {
    final output = await _client.complete(
      apiBase: apiBase,
      model: model,
      systemPrompt: taskExtractionSystemPrompt,
      userPrompt: prompt,
      imageBytes: imageBytes,
      imageMimeType: imageMimeType,
    );
    try {
      return _parser.parse(output);
    } on FormatException {
      final repairedOutput = await _client.complete(
        apiBase: apiBase,
        model: model,
        systemPrompt: repairJsonSystemPrompt,
        userPrompt: buildRepairJsonUserPrompt(output),
      );
      try {
        return _parser.parse(repairedOutput);
      } on FormatException {
        throw const AiImportException('有一段内容没能识别成任务');
      }
    }
  }

  Future<List<AiDeadlinePatch>> _resolveDeadlines({
    required String apiBase,
    required String model,
    required List<AiTaskDraft> drafts,
    required String document,
    required DateTime today,
  }) async {
    final clipped = _clipForDeadline(document);
    final output = await _client.complete(
      apiBase: apiBase,
      model: model,
      systemPrompt: deadlineFillSystemPrompt,
      userPrompt: buildDeadlineFillUserPrompt(
        tasksJson: buildDeadlineTasksJson(drafts),
        document: clipped,
        today: today,
      ),
    );
    try {
      return const AiDeadlineParser().parse(output);
    } on FormatException {
      return const <AiDeadlinePatch>[];
    }
  }

  /// 长文档截断时保留头尾：统一截止时间多半写在开头，进度表多半在结尾。
  static String _clipForDeadline(String document) {
    if (document.length <= deadlineDocumentChars) {
      return document;
    }
    final half = deadlineDocumentChars ~/ 2;
    return document.substring(0, half) +
        '\n……（中间省略）……\n' +
        document.substring(document.length - half);
  }
}

/// 统一按 UTF-8 解码响应体，避免服务端未声明 charset 时中文乱码。
String decodeResponseText(List<int> bytes) {
  return utf8.decode(bytes, allowMalformed: true);
}