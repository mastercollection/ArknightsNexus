import '../domain/user_data.dart';

abstract interface class UserDataRepository {
  Future<UserData> read();

  Future<void> write(UserData data);

  Future<void> backup();
}

/// A [UserDataRepository] whose document has other writers than this app: on
/// the web, the app in another browser tab.
abstract interface class SharedUserDataRepository
    implements UserDataRepository {
  /// Fires when another writer may have changed the document. A broadcast
  /// stream; this app's own writes do not count.
  Stream<void> get writtenElsewhere;
}
