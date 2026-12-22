// The home's library as the service `pub-library` tells it (kuri-pub's
// docs/library.md). Every answer is the caller's person's: what they may
// read, and where they are.

import 'dart:typed_data';

import 'package:kuri_shell/kuri_shell.dart';

/// The contract of the library's service.
const libraryContract = 'pub-library/1';

/// The longest text `search` takes, in characters.
const maxQuery = 200;

/// How a chapter's files are read. A format this front does not know reads
/// as [other].
enum Format {
  images,
  pdf,
  epub,
  other;

  static Format parse(Object? v) => switch (v) {
    'images' => images,
    'pdf' => pdf,
    'epub' => epub,
    _ => other,
  };

  /// Whether the reader shows it: pages as images.
  bool get readable => this == images || this == pdf;
}

/// A library the person may read.
class ShelfLibrary {
  const ShelfLibrary(this.id, this.name);
  final int id;
  final String name;
}

/// A series: one work, in one or more volumes.
class Series {
  const Series({
    required this.id,
    required this.name,
    required this.library,
    required this.pages,
    required this.format,
  });

  final int id;
  final String name;

  /// The library it is in.
  final int library;

  /// Pages in all its volumes.
  final int pages;
  final Format format;
}

/// One page of the series, and whether a next page has more.
class SeriesPage {
  const SeriesPage(this.items, this.more);
  final List<Series> items;
  final bool more;
}

/// A chapter: the unit that is read. A page of it is `0..pages`.
class Chapter {
  const Chapter({
    required this.id,
    required this.title,
    required this.pages,
    required this.format,
  });

  final int id;

  /// Empty if it has no title of its own.
  final String title;
  final int pages;
  final Format format;

  static Chapter of(Object? v) {
    final m = v as Map;
    return Chapter(
      id: m['id'] as int,
      title: m['title'] as String,
      pages: m['pages'] as int,
      format: Format.parse(m['format']),
    );
  }
}

/// A volume of a series, with its chapters in reading order.
class SeriesVolume {
  const SeriesVolume(this.id, this.name, this.chapters);
  final int id;

  /// Empty for the files of a series that are in no volume.
  final String name;
  final List<Chapter> chapters;
}

/// A collection of series, with how many it holds.
class SeriesCollection {
  const SeriesCollection(this.id, this.title, this.count);
  final int id;
  final String title;
  final int count;
}

/// A reading list: chapters of any series, in an order of its own.
class ReadingList {
  const ReadingList(this.id, this.title, this.count);
  final int id;
  final String title;

  /// How many chapters it holds.
  final int count;
}

/// One page of reading lists, and whether a next page has more.
class ReadingListPage {
  const ReadingListPage(this.items, this.more);
  final List<ReadingList> items;
  final bool more;
}

/// A chapter on a reading list, with what opening it needs.
class ListItem {
  const ListItem({
    required this.chapter,
    required this.series,
    required this.seriesName,
    required this.title,
    required this.pages,
    required this.format,
  });

  final int chapter;
  final int series;
  final String seriesName;
  final String title;
  final int pages;
  final Format format;
}

/// Where the person is in a chapter: the page, from 0; the chapter's number
/// of pages once they have read it through.
class Progress {
  const Progress(this.chapter, this.page);
  final int chapter;
  final int page;

  @override
  bool operator ==(Object other) =>
      other is Progress && other.chapter == chapter && other.page == page;

  @override
  int get hashCode => Object.hash(chapter, page);

  @override
  String toString() => 'chapter $chapter, page $page';
}

/// The library's service, over the backend the shell gives.
///
/// Its refusals are [BackendError]s: `no_person` for a device paired for no
/// one, `not_found` for a book that is not there or not the person's,
/// `bad_range` for a page past a chapter's end.
class LibraryClient {
  LibraryClient(this._backend);

  final Backend _backend;

  Future<Object?> _call(String method, Map<String, Object?> args) =>
      _backend.call(libraryContract, method, args);

  Future<List<ShelfLibrary>> libraries() async {
    final r = await _call('libraries', {}) as List;
    return [
      for (final l in r.cast<Map>())
        ShelfLibrary(l['id'] as int, l['name'] as String),
    ];
  }

  /// Page `page` (from 1) of the series in `library`, or in `collection`,
  /// or in every library the person may read; `perPage` of them, or the
  /// bridge's default.
  Future<SeriesPage> series({
    int? library,
    int? collection,
    int? page,
    int? perPage,
  }) async => _seriesPage(
    await _call('series', {
      'library': ?library,
      'collection': ?collection,
      'page': ?page,
      'per_page': ?perPage,
    }),
  );

  static SeriesPage _seriesPage(Object? reply) {
    final r = reply as Map;
    return SeriesPage([
      for (final s in (r['items'] as List).cast<Map>())
        Series(
          id: s['id'] as int,
          name: s['name'] as String,
          library: s['library'] as int,
          // A series found by a search says nothing of its pages.
          pages: s['pages'] == null ? 0 : s['pages'] as int,
          format: Format.parse(s['format']),
        ),
    ], r['more'] as bool);
  }

  /// The series whose names hold `query`: at most [maxQuery] characters,
  /// and not only spaces.
  Future<List<Series>> search(String query) async {
    final r = await _call('search', {'query': query}) as List;
    return _seriesPage({'items': r, 'more': false}).items;
  }

  /// Page `page` (from 1) of the series the person wants to read.
  Future<SeriesPage> wantToRead({int? page, int? perPage}) async => _seriesPage(
    await _call('want_to_read', {'page': ?page, 'per_page': ?perPage}),
  );

  /// Puts `series` on what the person wants to read, or takes it off.
  Future<void> want(int series, bool want) =>
      _call('want', {'series': series, 'want': want});

  /// Whether `series` is on what the person wants to read.
  Future<bool> wanted(int series) async =>
      await _call('wanted', {'series': series}) as bool;

  /// The collections the person may see.
  Future<List<SeriesCollection>> collections() async {
    final r = await _call('collections', {}) as List;
    return [
      for (final c in r.cast<Map>())
        SeriesCollection(
          c['id'] as int,
          c['title'] as String,
          c['count'] as int,
        ),
    ];
  }

  /// Page `page` (from 1) of the person's reading lists.
  Future<ReadingListPage> readingLists({int? page, int? perPage}) async {
    final r =
        await _call('reading_lists', {'page': ?page, 'per_page': ?perPage})
            as Map;
    return ReadingListPage([
      for (final l in (r['items'] as List).cast<Map>())
        ReadingList(l['id'] as int, l['title'] as String, l['count'] as int),
    ], r['more'] as bool);
  }

  /// A reading list's chapters, in its order.
  Future<List<ListItem>> readingList(int list) async {
    final r = await _call('reading_list', {'list': list}) as List;
    return [
      for (final i in r.cast<Map>())
        ListItem(
          chapter: i['chapter'] as int,
          series: i['series'] as int,
          seriesName: i['series_name'] as String,
          title: i['title'] as String,
          pages: i['pages'] as int,
          format: Format.parse(i['format']),
        ),
    ];
  }

  Future<List<SeriesVolume>> volumes(int series) async {
    final r = await _call('volumes', {'series': series}) as List;
    return [
      for (final v in r.cast<Map>())
        SeriesVolume(v['id'] as int, v['name'] as String, [
          for (final c in v['chapters'] as List) Chapter.of(c),
        ]),
    ];
  }

  Future<Progress> progress(int chapter) async {
    final r = await _call('progress', {'chapter': chapter}) as Map;
    return Progress(r['chapter'] as int, r['page'] as int);
  }

  Future<void> setProgress(Progress at) =>
      _call('set_progress', {'chapter': at.chapter, 'page': at.page});

  /// The chapter of `series` the person reads next.
  Future<Chapter> continueAt(int series) async =>
      Chapter.of(await _call('continue', {'series': series}));

  /// Page `page` (from 0) of `chapter`: the image's bytes, a JPEG, PNG,
  /// WebP or GIF as its first bytes say.
  Future<Uint8List> page(int chapter, int page) async {
    final file = await _backend.download(libraryContract, 'page', {
      'chapter': chapter,
      'page': page,
    });
    final image = BytesBuilder(copy: false);
    await file.bytes.forEach(image.add);
    // A refusal comes before the file: one with nothing in it broke.
    if (image.isEmpty || image.length != (file.length ?? image.length)) {
      throw BackendError(
        'bad_answer',
        message: 'page $page of $chapter came as ${image.length} bytes',
      );
    }
    return image.takeBytes();
  }
}

/// What to tell a person when the library refused or failed them, in words
/// rather than the wire's code.
String libraryTrouble(Object e) => switch (e) {
  BackendError(code: 'no_person') =>
    'This device isn\'t paired for a person yet. Ask whoever keeps the home '
        'to pair it for you.',
  BackendError(code: 'not_found') => 'Not found, or not yours to read.',
  BackendError(code: 'denied') =>
    'This page\'s pairing does not include the library.',
  _ => 'The library can\'t be reached right now.',
};
