import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pland/ai/text_repair.dart';

void main() {
  test('修复 UTF-8 被当 latin1 解码的乱码', () {
    const String origin = '近代史论文：按章节完成，截止 12 月 8 日';
    final String broken = latin1.decode(utf8.encode(origin));
    expect(broken.contains('æ'), isTrue);
    expect(repairMojibake(broken), origin);
  });

  test('正常中文不被改动', () {
    const String ok = '高数习题册：第 4 章到第 6 章，按章节完成。';
    expect(repairMojibake(ok), ok);
  });

  test('英文与数字不受影响', () {
    const String ok = 'TeleAgent v2 使用 DeepSeek，覆盖率 70%。';
    expect(repairMojibake(ok), ok);
  });
}
