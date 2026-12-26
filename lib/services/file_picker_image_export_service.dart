import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'image_export_service.dart';

/// Native save dialog (Windows, Android).
class FilePickerImageExportService implements ImageExportService {
  const FilePickerImageExportService();

  @override
  Future<bool> savePng(Uint8List bytes, {required String fileName}) async {
    final destination = await FilePicker.platform.saveFile(
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['png'],
      // Android/iOS write the bytes themselves; desktop only returns a path.
      bytes: Platform.isAndroid || Platform.isIOS ? bytes : null,
    );
    if (destination == null) {
      return false;
    }
    if (!(Platform.isAndroid || Platform.isIOS)) {
      final path = destination.toLowerCase().endsWith('.png')
          ? destination
          : '$destination.png';
      await File(path).writeAsBytes(bytes, flush: true);
    }
    return true;
  }
}
