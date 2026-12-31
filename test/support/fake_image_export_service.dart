import 'dart:typed_data';

import 'package:arknight_nexus/services/image_export_service.dart';

/// Keeps what it was asked to save. [accept] false is a user who cancels the
/// dialog; [error] is thrown instead of saving.
class FakeImageExportService implements ImageExportService {
  FakeImageExportService({this.accept = true, this.error});

  bool accept;
  Object? error;

  /// Every request, cancelled ones included.
  final saved = <({String fileName, Uint8List bytes})>[];

  @override
  Future<bool> savePng(Uint8List bytes, {required String fileName}) async {
    if (error case final error?) {
      throw error;
    }
    saved.add((fileName: fileName, bytes: bytes));
    return accept;
  }
}
