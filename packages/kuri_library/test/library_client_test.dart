// The client of the service `pub-library`: each call asks with the arguments
// the contract names (kuri-pub's crates/kuri-pub/src/library.rs), each reply
// reads as the service meant, and each refusal is told to a person in words.

import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_library/src/library_client.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'fake_library.dart';

void main() {
  late FakeLibrary bridge;
  late LibraryClient library;

  setUp(() {
    bridge = FakeLibrary();
    library = LibraryClient(bridge);
  });

  test('libraries', () async {
    final all = await library.libraries();
    expect([for (final l in all) '${l.id}:${l.name}'], ['1:Comics', '2:Scans']);
    expect(bridge.asked.single.args, <Object?, Object?>{});
  });

  test('series come a page at a time, and say when more follow', () async {
    final first = await library.series();
    expect([for (final s in first.items) s.name], ['Akira', 'Bone']);
    expect(first.more, isTrue);
    expect(bridge.asked.last.args, <Object?, Object?>{}, reason: 'none unsaid');

    final next = await library.series(page: 2, perPage: 2);
    expect([for (final s in next.items) s.name], ['Codex']);
    expect(next.more, isFalse);
    expect(next.items.single.format, Format.pdf);
    expect(bridge.asked.last.args, {'page': 2, 'per_page': 2});

    final one = await library.series(library: 2);
    expect([for (final s in one.items) s.library], [2]);
    expect(bridge.asked.last.args, {'library': 2});
  });

  test('a collection\'s series, a page at a time', () async {
    final all = await library.collections();
    expect(
      [for (final c in all) '${c.id}:${c.title}:${c.count}'],
      ['7:Classics:2'],
    );
    final page = await library.series(collection: 7, page: 1);
    expect([for (final s in page.items) s.name], ['Akira', 'Codex']);
    expect(bridge.asked.last.args, {'collection': 7, 'page': 1});
  });

  test('a search finds series by their names, and says nothing of their '
      'pages', () async {
    final found = await library.search('o');
    expect([for (final s in found) s.name], ['Bone', 'Codex']);
    expect(found.last.library, 2);
    expect(found.last.format, Format.pdf);
    expect(found.last.pages, 0);
    expect(bridge.asked.last.args, {'query': 'o'});
  });

  test('what the person wants to read: a page of it, and putting a series '
      'on it and off', () async {
    expect([for (final s in (await library.wantToRead()).items) s.id], [11]);
    expect(bridge.asked.last.args, <Object?, Object?>{});
    await library.want(10, true);
    expect(bridge.asked.last.args, {'series': 10, 'want': true});
    final page = await library.wantToRead(page: 1, perPage: 2);
    expect([for (final s in page.items) s.id], [11, 10]);
    expect(bridge.asked.last.args, {'page': 1, 'per_page': 2});
    await library.want(11, false);
    expect([for (final s in (await library.wantToRead()).items) s.id], [10]);
  });

  test('whether one series is on what the person wants to read', () async {
    expect(await library.wanted(11), isTrue);
    expect(bridge.asked.last.args, {'series': 11});
    expect(await library.wanted(10), isFalse);
    await expectLater(
      library.wanted(99),
      throwsA(isA<BackendError>().having((f) => f.code, 'code', 'not_found')),
    );
  });

  test('reading lists, a page at a time, and a list\'s chapters in its '
      'order', () async {
    final first = await library.readingLists();
    expect([for (final l in first.items) l.title], ['Start here', 'Later']);
    expect(first.items.first.count, 2);
    expect(first.more, isTrue);
    final next = await library.readingLists(page: 2);
    expect([for (final l in next.items) l.id], [32]);
    expect(next.more, isFalse);
    expect(bridge.asked.last.args, {'page': 2});

    final items = await library.readingList(30);
    expect(bridge.asked.last.args, {'list': 30});
    expect(
      [for (final i in items) '${i.seriesName}/${i.chapter}'],
      ['Akira/1001', 'Bone/1101'],
    );
    expect(items.first.series, 10);
    expect(items.first.title, 'Two');
    expect(items.first.pages, 3);
    expect(items.last.format, Format.epub);
  });

  test('a series\' volumes, their chapters in order', () async {
    final vs = await library.volumes(10);
    expect(vs.single.name, '1');
    expect([for (final c in vs.single.chapters) c.title], ['One', 'Two']);
    expect(vs.single.chapters.first.pages, 3);
    expect(bridge.asked.single.args, {'series': 10});
  });

  test('a format this front does not know is other, and only images and '
      'PDFs are read here', () {
    expect(Format.parse('images'), Format.images);
    expect(Format.parse('pdf'), Format.pdf);
    expect(Format.parse('epub'), Format.epub);
    expect(Format.parse('audio'), Format.other);
    expect(
      [
        for (final f in Format.values)
          if (f.readable) f,
      ],
      [Format.images, Format.pdf],
    );
  });

  test('progress, kept, and where a series goes on', () async {
    expect(await library.progress(1001), const Progress(1001, 1));
    await library.setProgress(const Progress(1000, 2));
    expect(bridge.asked.last.method, 'set_progress');
    expect(bridge.asked.last.args, {'chapter': 1000, 'page': 2});
    expect(bridge.progress[1000], 2);

    final at = await library.continueAt(10);
    expect(at.id, 1001);
    expect(at.title, 'Two');
    expect(bridge.asked.last.args, {'series': 10});
  });

  test('a page is the stream\'s bytes, read to its end', () async {
    final image = await library.page(1000, 2);
    expect(image, onePixel);
    expect(bridge.asked.single.method, 'page');
    expect(bridge.asked.single.args, {'chapter': 1000, 'page': 2});
  });

  test('a refusal is the bridge\'s code, on the open as on a call', () async {
    await expectLater(
      library.page(1000, 3),
      throwsA(isA<BackendError>().having((f) => f.code, 'code', 'bad_range')),
    );
    bridge.fails['volumes'] = fault('no_person', 'no one');
    await expectLater(
      library.volumes(10),
      throwsA(
        isA<BackendError>().having((f) => f.message, 'message', 'no one'),
      ),
    );
  });

  test(
    'a page with nothing in it, or less than it said, is not a page',
    () async {
      for (final file in [
        FakeFile([]),
        FakeFile([onePixel.sublist(0, 16)], length: onePixel.length),
      ]) {
        bridge.file = file;
        await expectLater(
          library.page(1000, 0),
          throwsA(
            isA<BackendError>().having((e) => e.code, 'code', 'bad_answer'),
          ),
        );
      }
      bridge.file = FakeFile([onePixel], length: onePixel.length);
      expect(await library.page(1000, 0), onePixel);
    },
  );

  test('a page cut short is not a page', () async {
    const cut = BackendError('unreachable', offline: true);
    bridge.file = FakeFile([onePixel.sublist(0, 16)], breaks: cut);
    await expectLater(library.page(1000, 0), throwsA(cut));
  });

  test('each refusal is told in words', () {
    expect(
      libraryTrouble(fault('no_person', 'device abc')),
      startsWith('This device isn\'t paired for a person yet.'),
    );
    expect(
      libraryTrouble(fault('not_found', 'chapter 9')),
      'Not found, or not yours to read.',
    );
    for (final other in [
      fault('storage', 'kavita said 500'),
      const BackendError('unreachable', offline: true),
      StateError('broken'),
    ]) {
      expect(libraryTrouble(other), 'The library can\'t be reached right now.');
    }
    expect(
      libraryTrouble(fault('denied', 'no')),
      'This page\'s pairing does not include the library.',
    );
  });
}
