/// 长文档送模型之前先切段：一段一次调用，识别连续推进，
/// 不会因为文档太长只识别出开头一小部分。
library;

/// 单次送模型的正文上限。5000 字符约 3500 汉字，够装一份作业说明。
const int defaultSegmentChars = 5000;

/// 后续每段附带文档开头的字符数。多数作业把统一截止时间写在最前面，
/// 带上开头，模型才能把同一个截止时间给到所有任务。
const int defaultHeaderChars = 400;

/// 把长文本切成语义完整的段：优先按空行分段，其次按行，最后按句末标点。
List<String> splitForExtraction(
  String text, {
  int maxChars = defaultSegmentChars,
}) {
  final normalized =
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (normalized.isEmpty) {
    return const <String>[];
  }
  if (maxChars < 200) {
    throw ArgumentError.value(maxChars, 'maxChars', '至少要 200 个字符。');
  }
  if (normalized.length <= maxChars) {
    return <String>[normalized];
  }

  final blocks = <String>[];
  for (final rawBlock in normalized.split(RegExp(r'\n[ \t]*\n'))) {
    blocks.addAll(_blocksFrom(rawBlock.trim(), maxChars));
  }

  final segments = <String>[];
  final buffer = StringBuffer();
  void flush() {
    final value = buffer.toString().trim();
    if (value.isNotEmpty) {
      segments.add(value);
    }
    buffer.clear();
  }

  for (final block in blocks) {
    if (buffer.isEmpty) {
      buffer.write(block);
      continue;
    }
    if (buffer.length + 2 + block.length <= maxChars) {
      buffer.write('\n\n');
      buffer.write(block);
    } else {
      flush();
      buffer.write(block);
    }
  }
  flush();
  return List<String>.unmodifiable(segments);
}

/// 文档开头，作为后续各段的背景信息。
String documentHeader(String text, {int maxChars = defaultHeaderChars}) {
  final normalized =
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (normalized.isEmpty) {
    return '';
  }
  if (normalized.length <= maxChars) {
    return normalized;
  }
  var end = maxChars;
  final lastBreak = normalized.lastIndexOf('\n', end);
  if (lastBreak > maxChars ~/ 2) {
    end = lastBreak;
  }
  final cut = _safeSubstring(normalized, 0, end).trim();
  return cut.isEmpty ? '' : cut + '…';
}

List<String> _blocksFrom(String block, int maxChars) {
  if (block.isEmpty) {
    return const <String>[];
  }
  if (block.length <= maxChars) {
    return <String>[block];
  }
  final output = <String>[];
  final buffer = StringBuffer();
  for (final rawLine in block.split('\n')) {
    final line = rawLine.trimRight();
    if (line.trim().isEmpty) {
      continue;
    }
    if (line.length > maxChars) {
      if (buffer.isNotEmpty) {
        output.add(buffer.toString());
        buffer.clear();
      }
      output.addAll(_splitSentences(line, maxChars));
      continue;
    }
    if (buffer.isEmpty) {
      buffer.write(line);
      continue;
    }
    if (buffer.length + 1 + line.length <= maxChars) {
      buffer.write('\n');
      buffer.write(line);
    } else {
      output.add(buffer.toString());
      buffer.clear();
      buffer.write(line);
    }
  }
  if (buffer.isNotEmpty) {
    output.add(buffer.toString());
  }
  return output;
}

List<String> _splitSentences(String line, int maxChars) {
  final sentences = <String>[];
  for (final match in RegExp(r'[^。！？；!?;\n]+[。！？；!?;]?')
      .allMatches(line)) {
    final sentence = match.group(0)!.trim();
    if (sentence.isNotEmpty) {
      sentences.add(sentence);
    }
  }

  final output = <String>[];
  final buffer = StringBuffer();
  for (final sentence in sentences) {
    if (sentence.length > maxChars) {
      if (buffer.isNotEmpty) {
        output.add(buffer.toString());
        buffer.clear();
      }
      var rest = sentence;
      while (rest.length > maxChars) {
        final cut = _safeSubstring(rest, 0, maxChars);
        output.add(cut);
        rest = rest.substring(cut.length);
      }
      if (rest.isNotEmpty) {
        buffer.write(rest);
      }
      continue;
    }
    if (buffer.isEmpty) {
      buffer.write(sentence);
      continue;
    }
    if (buffer.length + sentence.length <= maxChars) {
      buffer.write(sentence);
    } else {
      output.add(buffer.toString());
      buffer.clear();
      buffer.write(sentence);
    }
  }
  if (buffer.isNotEmpty) {
    output.add(buffer.toString());
  }
  return output;
}

/// 按码元裁剪时避开代理对，避免把 emoji 切成两半。
String _safeSubstring(String value, int start, int end) {
  var safeEnd = end < value.length ? end : value.length;
  if (safeEnd > start) {
    final unit = value.codeUnitAt(safeEnd - 1);
    if (unit >= 0xd800 && unit <= 0xdbff && safeEnd < value.length) {
      safeEnd--;
    }
  }
  return value.substring(start, safeEnd);
}
