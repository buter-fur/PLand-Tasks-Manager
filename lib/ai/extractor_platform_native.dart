import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:pdf_text/pdf_text.dart';

import 'pdf_text_fallback.dart';

String fileNameFromPath(String path) => path.split(Platform.pathSeparator).last;

Future<Uint8List> readPathBytes(String path) => File(path).readAsBytes();

Future<String> pdfTextFromPath(String path) async {
  final bytes = await File(path).readAsBytes();
  if (Platform.isAndroid || Platform.isIOS) {
    try {
      final document = await PDFDoc.fromPath(path);
      final text = await document.text;
      if (text.trim().isNotEmpty) return text;
    } catch (_) {
      // Fall through to the pure-Dart parser.
    }
  }
  return extractPdfTextFallback(bytes);
}

Future<String> pdfTextFromBytes(Uint8List bytes) async {
  if (!Platform.isAndroid && !Platform.isIOS) {
    return extractPdfTextFallback(bytes);
  }
  Directory? temporaryDirectory;
  try {
    final root = await getTemporaryDirectory();
    temporaryDirectory = await root.createTemp('pland_ai_pdf_');
    final file = File('${temporaryDirectory.path}/input.pdf');
    await file.writeAsBytes(bytes, flush: true);
    try {
      final document = await PDFDoc.fromPath(file.path);
      final text = await document.text;
      if (text.trim().isNotEmpty) return text;
    } catch (_) {
      // Fall through to the pure-Dart parser.
    }
    return extractPdfTextFallback(bytes);
  } finally {
    if (temporaryDirectory != null) {
      try {
        await temporaryDirectory.delete(recursive: true);
      } catch (_) {
        // Best-effort cleanup; the operating system can remove stale files.
      }
    }
  }
}
