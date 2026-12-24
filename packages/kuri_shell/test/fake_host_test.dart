import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_shell/testing.dart';

void main() {
  test('a place, and back to the one before', () {
    final host = FakeHost(place: 'a')..go('b');
    host.go('c', replace: true);
    expect(host.place.value, 'c');
    host.back();
    expect(host.place.value, 'a');
    host.back();
    expect(host.place.value, 'a', reason: 'nothing before it');
  });

  test('told only while it is not seen', () {
    final host = FakeHost()..notify(const Notice(id: 'n', title: 'Bo'));
    expect(host.notices, isEmpty);
    host.seen.value = false;
    host.notify(const Notice(id: 'n', title: 'Bo'));
    expect(host.notices.keys, ['n']);
    host.withdraw('n');
    expect(host.notices, isEmpty);
  });

  test('opens only an app the shell has', () async {
    final host = FakeHost(others: {'chat'});
    expect(await host.open('chat', 'c/1'), isTrue);
    expect(await host.open('mail'), isFalse);
    expect(host.opened, [('chat', 'c/1')]);
  });

  test('files dropped, pasted, picked and saved', () async {
    final file = PickedFile(
      name: 'a.txt',
      type: 'text/plain',
      length: 2,
      open: () => Stream.fromIterable([
        [1],
        [2],
      ]),
    );
    final host = FakeHost(picks: [file, file]);
    expect(await host.pickFiles(many: false), hasLength(1));
    final dropped = host.dropped.first;
    host.drop([file]);
    expect((await dropped).single.name, 'a.txt');
    final pasted = host.pasted.first;
    host.paste([file]);
    expect((await pasted).single.name, 'a.txt');
    await host.saveFile('a.txt', 'text/plain', file.open());
    expect(host.saved.single.$3, [1, 2]);
  });
}
