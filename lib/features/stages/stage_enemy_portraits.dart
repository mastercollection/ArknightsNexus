import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../data_sources/image_source.dart';
import '../../services/image_cache_service.dart';
import '../../widgets/resolved_image_provider.dart';

/// The portraits of a stage's enemies as decoded pictures, for a painter.
///
/// Each is read once per [load]; one that is missing or cannot be decoded
/// simply has no entry.
class StageEnemyPortraits {
  StageEnemyPortraits({required this.onChanged});

  /// A token on the map is at most 38 pixels wide: this covers a screen of
  /// three pixels each.
  static const _decodedWidth = 120;

  /// [images] is another map now.
  final VoidCallback onChanged;

  /// Decoded pictures by enemy id. A new map with every change, so a painter
  /// can compare it by identity.
  Map<String, ui.Image> get images => _images;
  Map<String, ui.Image> _images = const {};

  int _token = 0;

  /// Reads the portraits of [enemyIds] in place of the ones before.
  Future<void> load(ImageCacheService service, Set<String> enemyIds) async {
    final token = ++_token;
    _release();
    await Future.wait([
      for (final id in enemyIds) _loadOne(service, id, token),
    ]);
  }

  Future<void> _loadOne(
    ImageCacheService service,
    String enemyId,
    int token,
  ) async {
    try {
      final resolved = await service.resolve(
        ImageRequest(kind: CachedImageKind.enemyIcon, id: enemyId),
      );
      final provider = resolvedImageProvider(resolved);
      if (provider == null || token != _token) {
        return;
      }
      final image = await _decode(
        ResizeImage(
          provider,
          width: _decodedWidth,
          policy: ResizeImagePolicy.fit,
        ),
      );
      if (token != _token) {
        image.dispose();
        return;
      }
      _images = {..._images, enemyId: image};
      onChanged();
    } catch (_) {
      // A picture that cannot be read is a missing one: the numbered ring
      // stays.
    }
  }

  static Future<ui.Image> _decode(ImageProvider provider) {
    final result = Completer<ui.Image>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!result.isCompleted) {
          // The stream's own handle goes with the listener.
          result.complete(info.image.clone());
        }
        info.dispose();
        stream.removeListener(listener);
      },
      onError: (error, stackTrace) {
        if (!result.isCompleted) {
          result.completeError(error, stackTrace);
        }
        stream.removeListener(listener);
      },
    );
    stream.addListener(listener);
    return result.future;
  }

  void _release() {
    final images = _images;
    _images = const {};
    for (final image in images.values) {
      image.dispose();
    }
  }

  /// Lets go of the pictures; what is still being read is dropped.
  void dispose() {
    _token++;
    _release();
  }
}
