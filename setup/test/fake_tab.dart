import 'package:kuri_pub_setup/platform/export.dart';

/// A tab that notes where it was sent.
class FakeTab implements EmptyTab {
  Uri? at;
  bool closed = false;

  @override
  void go(Uri url) => at = url;

  @override
  void close() => closed = true;
}
