import 'package:arknight_nexus/domain/packs/gallery.dart';
import 'package:arknight_nexus/features/gallery/gallery_pictures.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures/packs/gallery/gallery_fixture.dart';
import 'gallery_test_support.dart';

void main() {
  final group = galleryFixtureData().group(prologue)!;
  final pair = group.illustrations[1];

  GalleryPictures picturesOf(GalleryTestImages images) {
    final pictures = GalleryPictures(images);
    addTearDown(pictures.dispose);
    return pictures;
  }

  test('showing an illustration loads its first picture only', () async {
    final images = GalleryTestImages();
    final pictures = picturesOf(images);
    expect(pictures.stateOf('avg_0_2'), isNull);

    await pictures.show(pair);

    expect(images.asked, ['avg_0_2']);
    expect(pictures.stateOf('avg_0_2'), GalleryPictureState.ready);
    expect(pictures.leadOf(pair)!.parts, ['avg_0_2']);

    await pictures.show(pair);
    expect(images.asked, ['avg_0_2']);
  });

  test('a missing first picture gives way to the next', () async {
    final images = GalleryTestImages(missing: {'avg_0_2'});
    final pictures = picturesOf(images);

    await pictures.show(pair);

    expect(images.asked, ['avg_0_2', 'avg_0_1']);
    expect(pictures.leadOf(pair)!.parts, ['avg_0_1']);
  });

  test('with all of them missing, another tap asks again', () async {
    final images = GalleryTestImages(missing: {'avg_0_2', 'avg_0_1'});
    final pictures = picturesOf(images);
    await pictures.show(pair);
    expect(pictures.leadOf(pair), isNull);

    images.missing.clear();
    await pictures.show(pair);

    expect(pictures.leadOf(pair)!.parts, ['avg_0_2']);
    expect(pictures.stateOf('avg_0_2'), GalleryPictureState.ready);
  });

  test('a ready picture that got lost is fetched anew by the next tap',
      () async {
    final images = GalleryTestImages();
    final pictures = picturesOf(images);
    pictures.markLost('avg_0_2');
    expect(pictures.stateOf('avg_0_2'), isNull);

    await pictures.show(pair);
    pictures.markLost('avg_0_2');
    expect(pictures.stateOf('avg_0_2'), GalleryPictureState.missing);
    expect(images.refreshed, isEmpty);

    images.missing.add('avg_0_2');
    await pictures.show(pair);
    images.missing.clear();
    await pictures.show(pair);
    expect(pictures.stateOf('avg_0_2'), GalleryPictureState.ready);
    // The service may keep what could not be shown until it has better.
    expect(images.refreshed, ['avg_0_2', 'avg_0_2']);
  });

  final tall =
      galleryFixtureData().group('setId_mainline_2_6')!.illustrations.last;
  const upper = '50_g21_1';
  const lower = '50_g21_2';

  test('a picture of parts loads with one tap and stands for both', () async {
    final images = GalleryTestImages(hold: true);
    final pictures = picturesOf(images);
    final done = pictures.show(tall);
    expect(images.asked, [upper, lower]);
    final lead = pictures.leadOf(tall)!;
    expect(lead.parts, [upper, lower]);
    expect(pictures.pageStateOf(lead), GalleryPictureState.loading);

    images.release(upper);
    await pumpEventQueue();
    expect(pictures.pageStateOf(lead), GalleryPictureState.loading);
    images.release(lower);
    await done;
    expect(pictures.pageStateOf(lead), GalleryPictureState.ready);
    expect(pictures.pagesOf(tall), hasLength(1));
  });

  test('a picture of parts gives way to the part that is there', () async {
    final images = GalleryTestImages(missing: {upper});
    final pictures = picturesOf(images);
    await pictures.show(tall);
    expect(
      [for (final page in pictures.pagesOf(tall)) page.parts],
      [
        [lower],
      ],
    );
    expect(
      pictures.pageStateOf(pictures.leadOf(tall)!),
      GalleryPictureState.ready,
    );
  });

  test('a picture of parts asks for the part that "load all" left', () async {
    final images = GalleryTestImages(hold: true);
    final pictures = picturesOf(images);
    final story = GalleryGroup(
      id: 'g',
      name: '',
      illustrations: [
        for (final id in ['1', '2', '3'])
          GalleryIllustration(id: id, title: '', caption: '', pictures: [id]),
        tall,
      ],
    );
    final all = pictures.loadAll(story);
    pictures.stopLoading();
    ['1', '2', '3', upper].forEach(images.release);
    await all;
    final lead = pictures.leadOf(tall)!;
    expect(pictures.pageStateOf(lead), isNull);
    images.asked.clear();
    final done = pictures.show(tall);
    images.release(lower);
    await done;
    expect(images.asked, [lower]);
    expect(pictures.pageStateOf(lead), GalleryPictureState.ready);
  });

  test('a picture of parts is asked for again as a whole when it was missing',
      () async {
    final images = GalleryTestImages(missing: {upper, lower});
    final pictures = picturesOf(images);
    await pictures.show(tall);
    expect(pictures.leadOf(tall), isNull);
    images.missing.clear();
    await pictures.show(tall);
    expect(pictures.leadOf(tall)!.parts, [upper, lower]);
  });

  test('load all takes every picture once, a few at a time', () async {
    final images = GalleryTestImages(missing: {'avg_1_1'}, hold: true);
    final pictures = picturesOf(images);
    final done = pictures.loadAll(group);

    expect(pictures.isLoadingAll(group.id), isTrue);
    expect(images.heldCount, 4);
    expect(pictures.progressOf(group).loading, 8);

    while (images.heldCount > 0) {
      images.release(
        images.asked.firstWhere(
          (id) => pictures.stateOf(id) == GalleryPictureState.loading,
        ),
      );
      await pumpEventQueue();
      expect(images.heldCount, lessThanOrEqualTo(4));
    }
    await done;

    expect(images.asked, [
      for (final GalleryIllustration(:pictures) in group.illustrations)
        ...pictures,
    ]);
    expect(pictures.isLoadingAll(group.id), isFalse);
    expect(
      pictures.progressOf(group),
      (waiting: 0, loading: 0, ready: 7, missing: 1),
    );

    // Again: only what failed.
    images.asked.clear();
    final again = pictures.loadAll(group);
    images.release('avg_1_1');
    await again;
    expect(images.asked, ['avg_1_1']);
  });

  test('stopping leaves what has not begun to a later tap', () async {
    final images = GalleryTestImages(hold: true);
    final pictures = picturesOf(images);
    final done = pictures.loadAll(group);

    pictures.stopLoading();

    expect(pictures.isLoadingAll(group.id), isFalse);
    expect(pictures.progressOf(group).waiting, 4);
    for (final id in images.asked.toList()) {
      images.release(id);
    }
    await done;
    // The four under way arrived; no other was asked for.
    expect(images.asked, hasLength(4));
    expect(
      pictures.progressOf(group),
      (waiting: 4, loading: 0, ready: 4, missing: 0),
    );
  });

  test('a download that ends after the page does no harm', () async {
    final images = GalleryTestImages(hold: true);
    final pictures = GalleryPictures(images);
    final all = pictures.loadAll(group);
    final one = pictures.show(group.illustrations.last);
    pictures.dispose();
    for (final id in images.asked.toList()) {
      images.release(id);
    }
    await Future.wait([all, one]);
    pictures.stopLoading();
  });

  test('uncovered illustrations are covered together', () {
    final pictures = picturesOf(GalleryTestImages());
    pictures.reveal(pair);
    expect(pictures.isRevealed(pair), isTrue);
    expect(pictures.isRevealed(group.illustrations.first), isFalse);
    pictures.coverAll();
    expect(pictures.isRevealed(pair), isFalse);
  });
}
