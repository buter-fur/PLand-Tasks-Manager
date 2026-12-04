import 'dart:convert';

import 'text_repair.dart';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';

import '../core/file_io.dart';
import 'extractor_platform.dart' as platform;

class ExtractedInput {
  final String text;
  final Uint8List? imageBytes;
  final String? mimeType;
  final String? fileName;

  const ExtractedInput({
    this.text = '',
    this.imageBytes,
    this.mimeType,
    this.fileName,
  });
}

class AiExtractionException implements Exception {
  final String message;

  const AiExtractionException(this.message);

  @override
  String toString() => message;
}

class AiInputExtractor {
  static const int maxTextLength = 40000;
  static const String truncationMarker = '\n\n[内容过长，已截断至 40000 字符]';
  static const Set<String> allowedExtensions = <String>{
    'txt',
    'md',
    'pdf',
    'docx',
    'png',
    'jpg',
    'jpeg',
  };

  const AiInputExtractor();

  ExtractedInput fromPaste(String text) {
    return ExtractedInput(text: _limitText(text));
  }

  Future<ExtractedInput?> pickAndExtract() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions.toList(growable: false),
      allowMultiple: false,
      withData: true,
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }
    return extractPickedFile(result.files.single);
  }

  Future<ExtractedInput> extractPickedFile(PlatformFile file) async {
    final extension = file.extension?.toLowerCase() ?? _extension(file.name);
    _checkExtension(extension);
    if (extension == 'pdf' && file.path != null) {
      return _extractPdf(file.path!, file.name);
    }
    final bytes = await _pickedFileBytes(file);
    return _extractBytes(bytes, extension, file.name);
  }

  Future<ExtractedInput> fromPath(String path, {String? fileName}) async {
    final name = fileName ?? platform.fileNameFromPath(path);
    final extension = _extension(name);
    _checkExtension(extension);
    if (extension == 'pdf') {
      return _extractPdf(path, name);
    }
    final Uint8List bytes;
    try {
      bytes = await platform.readPathBytes(path);
    } catch (_) {
      throw const AiExtractionException('无法读取所选文件，请重新选择。');
    }
    return _extractBytes(bytes, extension, name);
  }

  Future<ExtractedInput> fromBytes(
    Uint8List bytes, {
    required String fileName,
  }) async {
    final extension = _extension(fileName);
    _checkExtension(extension);
    return _extractBytes(bytes, extension, fileName);
  }

  Future<ExtractedInput> _extractBytes(
    Uint8List bytes,
    String extension,
    String fileName,
  ) async {
    switch (extension) {
      case 'txt':
      case 'md':
        return ExtractedInput(
          text: _limitText(utf8.decode(bytes, allowMalformed: true)),
          fileName: fileName,
        );
      case 'docx':
        return ExtractedInput(
          text: _limitText(_extractDocxText(bytes)),
          fileName: fileName,
        );
      case 'pdf':
        return _extractPdfBytes(bytes, fileName);
      case 'png':
        return ExtractedInput(
          imageBytes: bytes,
          mimeType: 'image/png',
          fileName: fileName,
        );
      case 'jpg':
      case 'jpeg':
        return ExtractedInput(
          imageBytes: bytes,
          mimeType: 'image/jpeg',
          fileName: fileName,
        );
    }
    throw const AiExtractionException('不支持的文件类型。');
  }

  Future<Uint8List> _pickedFileBytes(PlatformFile file) async {
    try {
      return await readPickedFileBytes(file);
    } catch (_) {
      throw const AiExtractionException('无法读取所选文件，请重新选择。');
    }
  }

  String _extractDocxText(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      ArchiveFile? document;
      for (final entry in archive.files) {
        if (entry.isFile &&
            entry.name.replaceAll('\\', '/') == 'word/document.xml') {
          document = entry;
          break;
        }
      }
      if (document == null) {
        throw const AiExtractionException('DOCX 文件缺少正文内容。');
      }
      final content = document.content;
      if (content is! List<int>) {
        throw const AiExtractionException('无法读取 DOCX 正文内容。');
      }
      final xml = utf8.decode(content, allowMalformed: true);
      return _docxXmlToText(xml);
    } on AiExtractionException {
      rethrow;
    } catch (_) {
      throw const AiExtractionException('DOCX 解析失败，请确认文件完整后重试。');
    }
  }

  String _docxXmlToText(String xml) {
    final withBreaks = xml
        .replaceAll(RegExp(r'<w:tab\b[^>]*/>'), '\t')
        .replaceAll(RegExp(r'<w:(?:br|cr)\b[^>]*/>'), '\n')
        .replaceAll(RegExp(r'</w:p\s*>'), '\n')
        .replaceAll(RegExp(r'</w:tc\s*>'), '\t')
        .replaceAll(RegExp(r'</w:tr\s*>'), '\n');
    final withoutTags = withBreaks.replaceAll(RegExp(r'<[^>]+>'), '');
    final decoded = _decodeXmlEntities(withoutTags)
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final lines = decoded.split('\n');
    final output = <String>[];
    var previousWasEmpty = false;
    for (final line in lines) {
      final normalized = line.trim();
      if (normalized.isEmpty) {
        if (!previousWasEmpty && output.isNotEmpty) {
          output.add('');
        }
        previousWasEmpty = true;
      } else {
        output.add(normalized);
        previousWasEmpty = false;
      }
    }
    return output.join('\n').trim();
  }

  String _decodeXmlEntities(String value) {
    return value.replaceAllMapped(
      RegExp(r'&(?:#(\d+)|#x([\da-fA-F]+)|(amp|lt|gt|quot|apos));'),
      (match) {
        final decimal = match.group(1);
        final hexadecimal = match.group(2);
        if (decimal != null || hexadecimal != null) {
          final codePoint = int.tryParse(
            decimal ?? hexadecimal!,
            radix: decimal == null ? 16 : 10,
          );
          if (codePoint == null ||
              codePoint < 0 ||
              codePoint > 0x10ffff ||
              (codePoint >= 0xd800 && codePoint <= 0xdfff)) {
            return match.group(0)!;
          }
          return String.fromCharCode(codePoint);
        }
        switch (match.group(3)) {
          case 'amp':
            return '&';
          case 'lt':
            return '<';
          case 'gt':
            return '>';
          case 'quot':
            return '"';
          case 'apos':
            return "'";
        }
        return match.group(0)!;
      },
    );
  }

  Future<ExtractedInput> _extractPdf(String path, String fileName) async {
    try {
      final text = await platform.pdfTextFromPath(path);
      return ExtractedInput(
        text: _limitText(text),
        fileName: fileName,
      );
    } on UnsupportedError catch (error) {
      throw AiExtractionException(error.message ?? '当前平台不支持 PDF 解析，请粘贴文本。');
    } on AiExtractionException {
      rethrow;
    } catch (_) {
      throw const AiExtractionException('PDF 文本读取失败，请确认文件未加密或损坏。');
    }
  }

  Future<ExtractedInput> _extractPdfBytes(
    Uint8List bytes,
    String fileName,
  ) async {
    try {
      final text = await platform.pdfTextFromBytes(bytes);
      return ExtractedInput(
        text: _limitText(text),
        fileName: fileName,
      );
    } on UnsupportedError catch (error) {
      throw AiExtractionException(error.message ?? '当前平台不支持 PDF 解析，请粘贴文本。');
    } catch (_) {
      throw const AiExtractionException('PDF 文本读取失败，请确认文件未加密或损坏。');
    }
  }

  static void _checkExtension(String extension) {
    if (!allowedExtensions.contains(extension)) {
      throw const AiExtractionException('仅支持 TXT、MD、PDF、DOCX、PNG、JPG 文件。');
    }
  }

  static String _extension(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot < 0 || dot == fileName.length - 1
        ? ''
        : fileName.substring(dot + 1).toLowerCase();
  }

  static String _limitText(String text) {
    text = repairMojibake(text);
    if (text.length <= maxTextLength) {
      return text;
    }
    var end = maxTextLength;
    final lastCodeUnit = text.codeUnitAt(end - 1);
    if (lastCodeUnit >= 0xd800 && lastCodeUnit <= 0xdbff) {
      end--;
    }
    return '${text.substring(0, end)}$truncationMarker';
  }
}
