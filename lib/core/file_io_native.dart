import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

Future<Uint8List> readPickedFileBytes(PlatformFile file) async {
  if (file.bytes != null) return file.bytes!;
  if (file.path == null) {
    throw const FormatException('无法读取所选文件，请重新选择。');
  }
  try {
    return await File(file.path!).readAsBytes();
  } catch (_) {
    throw const FormatException('无法读取所选文件，请重新选择。');
  }
}

Future<String?> savePickedFileBytes({
  required String dialogTitle,
  required String fileName,
  required String extension,
  required Uint8List bytes,
}) async {
  final desktop = Platform.isMacOS || Platform.isWindows || Platform.isLinux;
  final savedPath = await FilePicker.platform.saveFile(
    dialogTitle: dialogTitle,
    fileName: fileName,
    type: FileType.custom,
    allowedExtensions: <String>[extension],
    bytes: desktop ? null : bytes,
  );
  if (savedPath == null) return null;
  if (!desktop) return savedPath;
  var outputPath = savedPath;
  if (!outputPath.toLowerCase().endsWith('.${extension.toLowerCase()}')) {
    outputPath = '$outputPath.$extension';
  }
  await File(outputPath).writeAsBytes(bytes, flush: true);
  return outputPath;
}
