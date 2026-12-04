import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pland/ai/client.dart';

void main() {
  test('响应体按 UTF-8 解码，不出现乱码', () {
    const String chinese = '{"title":"近代史论文","detail":"按章节完成"}';
    final List<int> bytes = utf8.encode(chinese);
    expect(decodeResponseText(bytes), chinese);
    expect(decodeResponseText(bytes).contains('æ'), isFalse);
  });

  test('接口地址容错', () {
    expect(
      AiClient.chatCompletionsUri('api.deepseek.com').toString(),
      'https://api.deepseek.com/chat/completions',
    );
    expect(
      AiClient.chatCompletionsUri('https://api.deepseek.com/v1').toString(),
      'https://api.deepseek.com/v1/chat/completions',
    );
  });
}
