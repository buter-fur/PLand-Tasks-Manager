import 'dart:convert';

final RegExp _mojibakeHint =
    RegExp(r'[ÃÂåæäçèéêëìíîïñòóôõöøùúûüýÿðþ][-¿]');

/// 修复「UTF-8 字节被当成 latin1 解码」造成的乱码。
/// 只在文本明显像乱码、且修复后能拿到更多中日韩字符时才替换，避免误伤正常文本。
String repairMojibake(String input) {
  if (input.isEmpty) return input;
  if (!_looksBroken(input)) return input;
  try {
    final List<int> bytes = latin1.encode(input);
    final String fixed = utf8.decode(bytes, allowMalformed: false);
    if (_cjkCount(fixed) > _cjkCount(input)) return fixed;
  } on Object {
    return input;
  }
  return input;
}

bool _looksBroken(String value) {
  final int hits = _mojibakeHint.allMatches(value).length;
  if (hits < 3) return false;
  return hits / value.length > 0.04;
}

int _cjkCount(String value) {
  var count = 0;
  for (final int code in value.codeUnits) {
    if (code >= 0x4E00 && code <= 0x9FFF) count++;
  }
  return count;
}
