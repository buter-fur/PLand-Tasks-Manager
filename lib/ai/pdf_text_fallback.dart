import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Best-effort text extraction for PDFs on platforms not covered by `pdf_text`.
///
/// It handles uncompressed and Flate-compressed content streams, literal and
/// hexadecimal strings, Tj/TJ operators and common PDF escapes. Encrypted PDFs
/// and exotic font encodings may still fail; callers should offer paste fallback.
String extractPdfTextFallback(Uint8List bytes) {
  final latin = latin1.decode(bytes, allowInvalid: true);
  final output = <String>[];
  final streamPattern = RegExp(r'(?<!end)stream\r?\n');
  var searchFrom = 0;

  while (true) {
    final streamMatch = streamPattern.firstMatch(latin.substring(searchFrom));
    if (streamMatch == null) break;
    final streamStart = searchFrom + streamMatch.end;
    final endStream = latin.indexOf('endstream', streamStart);
    if (endStream < 0) break;
    final dictionaryStart = streamStart - 900 < searchFrom
        ? searchFrom
        : streamStart - 900;
    final dictionary = latin.substring(dictionaryStart, streamStart);
    var payload = bytes.sublist(streamStart, endStream);
    if (dictionary.contains('/FlateDecode')) {
      payload = _inflate(payload);
      if (payload.isEmpty) {
        searchFrom = endStream + 'endstream'.length;
        continue;
      }
    }
    final content = latin1.decode(payload, allowInvalid: true);
    final text = _extractContentText(content).trim();
    if (text.isNotEmpty) output.add(text);
    searchFrom = endStream + 'endstream'.length;
  }

  return _normalize(output.join('\n'));
}

Uint8List _inflate(Uint8List payload) {
  try {
    return Uint8List.fromList(ZLibDecoder().decodeBytes(payload));
  } catch (_) {
    return Uint8List(0);
  }
}

String _extractContentText(String content) {
  final buffer = StringBuffer();
  var pending = <int>[];
  var inArray = false;
  var i = 0;

  void flushLine() {
    final text = _decodePdfBytes(pending).trim();
    if (text.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.write('\n');
      buffer.write(text);
    }
    pending = <int>[];
  }

  void appendSeparator() {
    if (pending.isNotEmpty &&
        pending.last != 0x20 &&
        pending.last != 0x0A) {
      pending.add(0x20);
    }
  }

  while (i < content.length) {
    final char = content.codeUnitAt(i);
    if (char == 0x28) {
      final parsed = _readLiteral(content, i);
      pending.addAll(parsed.bytes);
      i = parsed.next;
      continue;
    }
    if (char == 0x3C &&
        i + 1 < content.length &&
        content.codeUnitAt(i + 1) != 0x3C) {
      final end = content.indexOf('>', i + 1);
      if (end < 0) break;
      final hex = content.substring(i + 1, end).replaceAll(RegExp(r'\s'), '');
      if (hex.isNotEmpty) {
        final padded = hex.length.isOdd ? '${hex}0' : hex;
        final decoded = <int>[];
        for (var index = 0; index < padded.length; index += 2) {
          decoded.add(int.parse(padded.substring(index, index + 2), radix: 16));
        }
        pending.addAll(decoded);
      }
      i = end + 1;
      continue;
    }
    if (char == 0x5B) {
      inArray = true;
      i++;
      continue;
    }
    if (char == 0x5D) {
      inArray = false;
      i++;
      continue;
    }
    if ((char == 0x2D || char == 0x2B || (char >= 0x30 && char <= 0x39))) {
      final start = i;
      i++;
      while (i < content.length) {
        final next = content.codeUnitAt(i);
        if ((next >= 0x30 && next <= 0x39) ||
            next == 0x2E ||
            next == 0x2D ||
            next == 0x2B) {
          i++;
        } else {
          break;
        }
      }
      final number = num.tryParse(content.substring(start, i));
      if (inArray && number != null && number <= -120) appendSeparator();
      continue;
    }
    if (_isWordStart(char)) {
      final start = i;
      i++;
      while (i < content.length && _isWordPart(content.codeUnitAt(i))) {
        i++;
      }
      final operator = content.substring(start, i);
      switch (operator) {
        case 'Tj':
        case 'TJ':
        case "'":
        case '"':
          flushLine();
          break;
        case 'Td':
        case 'TD':
        case 'T*':
          if (pending.isNotEmpty) flushLine();
          break;
      }
      continue;
    }
    i++;
  }
  flushLine();
  return buffer.toString();
}

bool _isWordStart(int code) =>
    (code >= 0x41 && code <= 0x5A) ||
    (code >= 0x61 && code <= 0x7A) ||
    code == 0x27 ||
    code == 0x22 ||
    code == 0x2A;

bool _isWordPart(int code) =>
    (code >= 0x41 && code <= 0x5A) ||
    (code >= 0x61 && code <= 0x7A) ||
    (code >= 0x30 && code <= 0x39) ||
    code == 0x2A;

_ParsedLiteral _readLiteral(String source, int start) {
  final bytes = <int>[];
  var depth = 1;
  var i = start + 1;
  while (i < source.length) {
    final code = source.codeUnitAt(i);
    if (code == 0x5C) {
      i++;
      if (i >= source.length) break;
      final escaped = source.codeUnitAt(i);
      switch (escaped) {
        case 0x6E:
          bytes.add(0x0A);
          i++;
          break;
        case 0x72:
          bytes.add(0x0D);
          i++;
          break;
        case 0x74:
          bytes.add(0x09);
          i++;
          break;
        case 0x62:
          bytes.add(0x08);
          i++;
          break;
        case 0x66:
          bytes.add(0x0C);
          i++;
          break;
        case 0x0D:
          i++;
          if (i < source.length && source.codeUnitAt(i) == 0x0A) i++;
          break;
        case 0x0A:
          i++;
          break;
        default:
          if (escaped >= 0x30 && escaped <= 0x37) {
            var octal = '';
            var count = 0;
            while (i < source.length &&
                count < 3 &&
                source.codeUnitAt(i) >= 0x30 &&
                source.codeUnitAt(i) <= 0x37) {
              octal += source[i];
              i++;
              count++;
            }
            bytes.add(int.parse(octal, radix: 8) & 0xFF);
          } else {
            bytes.add(escaped & 0xFF);
            i++;
          }
      }
      continue;
    }
    if (code == 0x28) {
      depth++;
      bytes.add(code);
      i++;
      continue;
    }
    if (code == 0x29) {
      depth--;
      if (depth == 0) return _ParsedLiteral(bytes, i + 1);
      bytes.add(code);
      i++;
      continue;
    }
    if (code <= 0xFF) {
      bytes.add(code);
    } else {
      bytes.addAll(utf8.encode(String.fromCharCode(code)));
    }
    i++;
  }
  return _ParsedLiteral(bytes, source.length);
}

String _decodePdfBytes(List<int> bytes) {
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
    final units = <int>[];
    for (var i = 2; i + 1 < bytes.length; i += 2) {
      units.add((bytes[i] << 8) | bytes[i + 1]);
    }
    return String.fromCharCodes(units);
  }
  try {
    return utf8.decode(bytes, allowMalformed: true);
  } catch (_) {
    return latin1.decode(bytes, allowInvalid: true);
  }
}

String _normalize(String value) => value
    .replaceAll('\u0000', '')
    .replaceAll(RegExp(r'[ \t]+\n'), '\n')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

class _ParsedLiteral {
  final List<int> bytes;
  final int next;

  const _ParsedLiteral(this.bytes, this.next);
}
