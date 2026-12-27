import 'dart:async';

import 'package:web/web.dart' as web;

import 'key_value_store.dart';

/// [KeyValueStore] backed by `window.localStorage`, which keeps its content
/// across visits until the user clears the site's data.
class LocalStorageKeyValueStore implements KeyValueStore {
  const LocalStorageKeyValueStore();

  @override
  String? read(String key) => web.window.localStorage.getItem(key);

  @override
  void write(String key, String value) {
    web.window.localStorage.setItem(key, value);
  }

  @override
  Stream<void> writtenElsewhere(String key) {
    final subscriptions = <StreamSubscription<web.Event>>[];
    late final StreamController<void> controller;
    controller = StreamController.broadcast(
      onListen: () {
        subscriptions
          ..add(
            web.EventStreamProviders.storageEvent
                .forTarget(web.window)
                .listen((event) {
              // Null when the whole storage was cleared.
              if (event.key == null || event.key == key) {
                controller.add(null);
              }
            }),
          )
          // A browser may hold back or drop the events of a tab it has put
          // to sleep.
          ..add(
            const web.EventStreamProvider<web.Event>('visibilitychange')
                .forTarget(web.document)
                .listen((_) {
              if (web.document.visibilityState == 'visible') {
                controller.add(null);
              }
            }),
          );
      },
      onCancel: () {
        for (final subscription in subscriptions) {
          unawaited(subscription.cancel());
        }
        subscriptions.clear();
      },
    );
    return controller.stream;
  }
}
