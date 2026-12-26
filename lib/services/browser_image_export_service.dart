import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'image_export_service.dart';

/// [ImageExportService] of the web build: the browser downloads the picture.
class BrowserImageExportService implements ImageExportService {
  const BrowserImageExportService();

  @override
  Future<bool> savePng(Uint8List bytes, {required String fileName}) async {
    final blob = web.Blob(
      <web.BlobPart>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'image/png'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName
      ..style.display = 'none';
    web.document.body!.append(anchor);
    anchor.click();
    anchor.remove();
    // The download has started once click() returns, but some browsers read
    // the object URL asynchronously; release it a little later.
    Future<void>.delayed(
      const Duration(seconds: 30),
      () => web.URL.revokeObjectURL(url),
    );
    return true;
  }
}
