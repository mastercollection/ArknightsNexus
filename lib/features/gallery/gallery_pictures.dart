import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../data_sources/image_source.dart';
import '../../domain/packs/gallery.dart';
import '../../services/image_cache_service.dart';

/// Where the download of a picture stands.
enum GalleryPictureState { loading, ready, missing }

/// How many images of a story are in which state.
typedef GalleryProgress = ({int waiting, int loading, int ready, int missing});

/// Pictures "load all" downloads at a time.
const _parallelDownloads = 4;

/// The pictures the user asked for and the spoilers they uncovered, for as
/// long as the gallery is open.
///
/// There are no thumbnails and a picture weighs some 1.3 MB, so none is
/// asked for before a tap ([show], [loadAll]); a page shows only pictures
/// that are [GalleryPictureState.ready].
class GalleryPictures extends ChangeNotifier {
  GalleryPictures(this._images);

  final ImageCacheService _images;
  final _states = <String, GalleryPictureState>{};

  /// Pictures that were ready and could not be shown.
  final _lost = <String>{};
  final _revealed = <String>{};

  /// What [loadAll] still has to ask for.
  final _queue = Queue<String>();
  String? _loadingGroup;

  /// Counts the runs of [loadAll]: the downloads of a stopped one end
  /// without a word.
  int _run = 0;
  bool _disposed = false;

  /// Null while nobody asked for the image [pictureId].
  GalleryPictureState? stateOf(String pictureId) => _states[pictureId];

  bool _isMissing(String id) => _states[id] == GalleryPictureState.missing;

  /// Where [page] stands with all of its parts, none of which is missing;
  /// null when there is still something to ask for.
  GalleryPictureState? pageStateOf(GalleryPage page) {
    final states = [for (final id in page.parts) _states[id]];
    return states.contains(GalleryPictureState.loading)
        ? GalleryPictureState.loading
        : states.contains(null)
            ? null
            : GalleryPictureState.ready;
  }

  /// The pictures of [illustration] that are not known to be missing. One
  /// that lacks a part does not join: its other parts stand on their own.
  List<GalleryPage> pagesOf(GalleryIllustration illustration) => [
        for (final page in illustration.pages)
          if (!page.parts.any(_isMissing))
            page
          else
            for (final id in page.parts)
              if (!_isMissing(id)) GalleryPage([id]),
      ];

  /// The picture that stands for [illustration] in its row: the first that
  /// is not known to be missing. Null when all of them are.
  GalleryPage? leadOf(GalleryIllustration illustration) =>
      pagesOf(illustration).firstOrNull;

  GalleryProgress progressOf(GalleryGroup group) {
    var (waiting, loading, ready, missing) = (0, 0, 0, 0);
    for (final illustration in group.illustrations) {
      for (final id in illustration.pictures) {
        switch (_states[id]) {
          case null:
            waiting++;
          case GalleryPictureState.loading:
            loading++;
          case GalleryPictureState.ready:
            ready++;
          case GalleryPictureState.missing:
            missing++;
        }
      }
    }
    return (waiting: waiting, loading: loading, ready: ready, missing: missing);
  }

  /// Whether [loadAll] of the story [groupId] is running.
  bool isLoadingAll(String groupId) => _loadingGroup == groupId;

  /// Loads the first picture of [illustration] that is there, with all of its
  /// parts; its other ones wait for the viewer. Asks again for those that
  /// failed.
  Future<void> show(GalleryIllustration illustration) async {
    illustration.pictures.where(_isMissing).toList().forEach(_states.remove);
    for (final page in illustration.pages) {
      if (pageStateOf(page) != null) {
        return;
      }
      await Future.wait([
        for (final id in page.parts)
          if (_states[id] == null) _show(id),
      ]);
      if (_disposed || !page.parts.every(_isMissing)) {
        return;
      }
    }
  }

  Future<void> _show(String id) async {
    _set(id, GalleryPictureState.loading);
    final state = await _load(id);
    if (!_disposed) {
      _set(id, state);
    }
  }

  /// Loads every image of [group] that is not there yet, a few at a time.
  Future<void> loadAll(GalleryGroup group) async {
    stopLoading();
    final run = _run;
    for (final illustration in group.illustrations) {
      for (final id in illustration.pictures) {
        if (_states[id] == null || _states[id] == GalleryPictureState.missing) {
          _states[id] = GalleryPictureState.loading;
          _queue.add(id);
        }
      }
    }
    if (_queue.isEmpty) {
      return;
    }
    _loadingGroup = group.id;
    notifyListeners();
    await Future.wait([
      for (var i = 0; i < _parallelDownloads; i++) _work(run),
    ]);
    if (!_disposed && run == _run) {
      _loadingGroup = null;
      notifyListeners();
    }
  }

  Future<void> _work(int run) async {
    while (!_disposed && run == _run && _queue.isNotEmpty) {
      final id = _queue.removeFirst();
      final state = await _load(id);
      if (!_disposed) {
        _set(id, state);
      }
    }
  }

  /// Ends [loadAll]: the downloads under way finish, the others go back to
  /// waiting for a tap.
  void stopLoading() {
    _run++;
    if (_loadingGroup == null) {
      return;
    }
    _loadingGroup = null;
    _queue
      ..forEach(_states.remove)
      ..clear();
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<GalleryPictureState> _load(String id) async {
    try {
      final image = await _images.resolve(
        ImageRequest(
          kind: CachedImageKind.storyImage,
          id: id,
          // What the service has of a lost picture is of no use.
          forceRefresh: _lost.contains(id),
        ),
      );
      if (!image.isReady) {
        return GalleryPictureState.missing;
      }
      _lost.remove(id);
      return GalleryPictureState.ready;
    } catch (_) {
      // The service has logged it.
      return GalleryPictureState.missing;
    }
  }

  /// The picture [id] was ready and is not any more: the service had dropped
  /// it and could not fetch it again, or it does not decode. Its row offers a
  /// retry instead of an empty frame.
  void markLost(String id) {
    if (!_disposed && _states[id] == GalleryPictureState.ready) {
      _lost.add(id);
      _set(id, GalleryPictureState.missing);
    }
  }

  void _set(String id, GalleryPictureState state) {
    _states[id] = state;
    notifyListeners();
  }

  /// Whether the user uncovered [illustration].
  bool isRevealed(GalleryIllustration illustration) =>
      _revealed.contains(illustration.id);

  void reveal(GalleryIllustration illustration) {
    if (_revealed.add(illustration.id)) {
      notifyListeners();
    }
  }

  /// Covers everything again.
  void coverAll() {
    if (_revealed.isNotEmpty) {
      _revealed.clear();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
