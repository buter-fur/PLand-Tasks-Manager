import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pland/ai/pdf_text_fallback.dart';

void main() {
  test('纯 Dart PDF 兜底提取未压缩 Tj/TJ 文本', () {
    const source = '''%PDF-1.4
1 0 obj
<< /Length 96 >>
stream
BT /F1 12 Tf 72 720 Td (Hello PLand) Tj
0 -20 Td [(A) -200 (CJK) -200 (note)] TJ
ET
endstream
endobj
%%EOF
''';
    final text = extractPdfTextFallback(Uint8List.fromList(source.codeUnits));
    expect(text, contains('Hello PLand'));
    expect(text, contains('A CJK note'));
  });
}
