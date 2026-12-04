import 'dart:typed_data';

String fileNameFromPath(String path) => path.split(RegExp(r'[\\/]')).last;

Future<Uint8List> readPathBytes(String path) async {
  throw UnsupportedError('浏览器请通过文件选择器读取文件。');
}

Future<String> pdfTextFromPath(String path) async {
  throw UnsupportedError('Web 版暂不支持 PDF 本地解析，请复制文本后粘贴，或改用 TXT、MD、DOCX。');
}

Future<String> pdfTextFromBytes(Uint8List bytes) async {
  throw UnsupportedError('Web 版暂不支持 PDF 本地解析，请复制文本后粘贴，或改用 TXT、MD、DOCX。');
}
