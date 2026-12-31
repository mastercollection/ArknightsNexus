import 'dart:typed_data';

/// Hands a finished picture (a pull history card, a roster card) to the
/// user: a save dialog on Windows and Android, a download on the web.
abstract interface class ImageExportService {
  /// False when the user cancels. [fileName] ends in `.png`.
  Future<bool> savePng(Uint8List bytes, {required String fileName});
}
