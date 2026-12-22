import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'library.dart' show LibraryShelf, ShelfKind;

/// Every word the library shows, in English and Chinese. One class, two
/// instances: a sentence missing from one is an error when it is compiled.
/// The titles and names of books, shelves and devices are the home's.
final class LibraryStrings {
  const LibraryStrings._({
    required this.allBooks,
    required this.wantToRead,
    required this.wanted,
    required this.collections,
    required this.readingLists,
    required this.reading,
    required this.found,
    required this.more,
    required this.findSeries,
    required this.findWork,
    required this.sample,
    required this.outOfReach,
    required this.searchAgain,
    required this.shelfAgain,
    required this.backAgain,
    required this.tryAgain,
    required this.noBooks,
    required this.noBooksWhy,
    required this.listEmpty,
    required this.listEmptyWhy,
    required this.shelfEmpty,
    required this.shelfEmptyWhy,
    required this.nothingHolds,
    required this.nothingHoldsWhy,
    required this.epub,
    required this.otherForm,
    required this.noPages,
    required this.pages,
    required this.chapters,
    required this.volumes,
    required this.chaptersHere,
    required this.volumesHere,
    required this.page,
    required this.pageOf,
    required this.pageIn,
    required this.onDevice,
    required this.deviceAt,
    required this.author,
    required this.edition,
    required this.collection,
    required this.languages,
    required this.and,
    required this.pagesTurn,
    required this.rightToLeft,
    required this.leftToRight,
    required this.nothingToRead,
    required this.read,
    required this.goOn,
    required this.notKept,
    required this.noPagesLong,
    required this.epubLong,
    required this.otherFormLong,
    required this.turnsLeft,
    required this.turnsRight,
    required this.twoPages,
    required this.onePage,
    required this.slow,
    required this.long,
    required this.notAnImage,
    required this.unreachable,
    required this.troubles,
  });

  static LibraryStrings of(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh' ? zh : en;

  final String allBooks;

  /// What the person means to read: the shelf, and the way onto it.
  final String wantToRead;
  final String wanted;
  final String collections;
  final String readingLists;
  final String reading;
  final String found;
  final String more;
  final String findSeries;
  final String findWork;
  final String sample;
  final String outOfReach;
  final String searchAgain;
  final String shelfAgain;
  final String backAgain;
  final String tryAgain;
  final String noBooks;
  final String noBooksWhy;
  final String listEmpty;
  final String listEmptyWhy;
  final String shelfEmpty;
  final String shelfEmptyWhy;
  final String Function(String words) nothingHolds;
  final String nothingHoldsWhy;
  final String epub;
  final String otherForm;
  final String noPages;
  final String Function(int n) pages;
  final String Function(int n) chapters;
  final String Function(int n) volumes;
  final String chaptersHere;
  final String volumesHere;
  final String Function(int page) page;
  final String Function(int page, int of) pageOf;
  final String Function(String part, String page) pageIn;
  final String Function(String device) onDevice;
  final String Function(String device, String where) deviceAt;
  final String author;
  final String edition;
  final String collection;
  final String languages;
  final String and;
  final String pagesTurn;
  final String rightToLeft;
  final String leftToRight;
  final String nothingToRead;
  final String read;
  final String Function(String where) goOn;
  final String Function(String why) notKept;
  final String noPagesLong;
  final String epubLong;
  final String otherFormLong;

  /// The way a book's pages turn, on the button that changes it.
  final String turnsLeft;
  final String turnsRight;
  final String twoPages;
  final String onePage;

  /// What is said of a page that is long in coming, and of one that is longer
  /// than it should be.
  final String slow;
  final String long;
  final String notAnImage;
  final String unreachable;
  final Map<String, String> troubles;

  /// A shelf by its name, which for all but one the home gave it.
  String shelf(LibraryShelf shelf) =>
      shelf.kind == ShelfKind.wanted ? wantToRead : shelf.title;

  /// Why the library refused or failed, in words rather than the wire's code.
  String why(Object e) => switch (e) {
    BackendError(:final code) => troubles[code] ?? unreachable,
    _ => unreachable,
  };

  static final en = LibraryStrings._(
    allBooks: 'All books',
    wantToRead: 'Want to read',
    wanted: 'Wanted',
    collections: 'Collections',
    readingLists: 'Reading lists',
    reading: 'Reading',
    found: 'Found',
    more: 'More',
    findSeries: 'A series\' name',
    findWork: 'Title, author or collection',
    sample: 'What is shown is a sample, to try the reader with.',
    outOfReach: 'The library is out of reach',
    searchAgain: 'Search again in a while.',
    shelfAgain: 'Another shelf, or this one again in a while.',
    backAgain: 'Back, and try again in a while.',
    tryAgain: 'Try again',
    noBooks: 'No books here yet',
    noBooksWhy: 'Books in the home\'s library show up here.',
    listEmpty: 'Nothing on this list yet',
    listEmptyWhy: 'Chapters put on it show up here, in its order.',
    shelfEmpty: 'Nothing on this shelf yet',
    shelfEmptyWhy: 'Books put on it show up here.',
    nothingHolds: (words) => 'Nothing here holds "$words"',
    nothingHoldsWhy: 'Other words, or another collection.',
    epub: 'EPUB: not read here yet',
    otherForm: 'Not read here yet',
    noPages: 'No pages',
    pages: (n) => n == 1 ? '1 page' : '$n pages',
    chapters: (n) => n == 1 ? '1 chapter' : '$n chapters',
    volumes: (n) => n == 1 ? '1 volume' : '$n volumes',
    chaptersHere: 'Chapters',
    volumesHere: 'Volumes',
    page: (page) => 'p. $page',
    pageOf: (page, of) => 'p. $page of $of',
    pageIn: (part, page) => '$part, $page',
    onDevice: (device) => 'On $device',
    deviceAt: (device, where) => '$device: $where',
    author: 'Author',
    edition: 'Edition',
    collection: 'Collection',
    languages: 'Languages',
    and: ', ',
    pagesTurn: 'Pages turn',
    rightToLeft: 'right to left',
    leftToRight: 'left to right',
    nothingToRead: 'Nothing in it to read',
    read: 'Read',
    goOn: (where) => 'Go on: $where',
    notKept: (why) => 'Where you stopped is not kept yet: $why',
    noPagesLong: 'This has no pages to show.',
    epubLong: 'This is an EPUB, which cannot be read here yet.',
    otherFormLong: 'This is in a form that cannot be read here yet.',
    turnsLeft: 'Pages turn right to left',
    turnsRight: 'Pages turn left to right',
    twoPages: 'Two pages',
    onePage: 'One page',
    slow:
        'Fetching this volume from the home\'s library. The first page of a '
        'large scan can take a while.',
    long:
        'Still fetching after a minute. You can go back and try again in a '
        'while.',
    notAnImage: 'This page\'s image cannot be shown here.',
    unreachable: 'The library can\'t be reached right now.',
    troubles: const {
      'no_person':
          'This device isn\'t paired for a person yet. Ask whoever keeps the '
          'home to pair it for you.',
      'not_found': 'Not found, or not yours to read.',
      'denied': 'This page\'s pairing does not include the library.',
    },
  );

  static final zh = LibraryStrings._(
    allBooks: '所有的书',
    wantToRead: '想读',
    wanted: '已在想读里',
    collections: '合集',
    readingLists: '书单',
    reading: '在读',
    found: '找到的',
    more: '更多',
    findSeries: '系列的名字',
    findWork: '书名、作者或合集',
    sample: '现在显示的是样书，可以拿来试试阅读器。',
    outOfReach: '连不上书库',
    searchAgain: '过一会儿再搜。',
    shelfAgain: '换一个书架，或过一会儿再来看这个。',
    backAgain: '请返回，过一会儿再试。',
    tryAgain: '再试一次',
    noBooks: '这里还没有书',
    noBooksWhy: '家里书库的书会出现在这里。',
    listEmpty: '这个书单还是空的',
    listEmptyWhy: '加进来的章节会按书单的次序出现在这里。',
    shelfEmpty: '这个书架还是空的',
    shelfEmptyWhy: '放上来的书会出现在这里。',
    nothingHolds: (words) => '没有找到「$words」',
    nothingHoldsWhy: '换个词，或换个合集。',
    epub: 'EPUB，这里还不能读',
    otherForm: '这里还不能读',
    noPages: '没有页',
    pages: (n) => '$n 页',
    chapters: (n) => '$n 章',
    volumes: (n) => '$n 册',
    chaptersHere: '章节',
    volumesHere: '各册',
    page: (page) => '第 $page 页',
    pageOf: (page, of) => '第 $page 页，共 $of 页',
    pageIn: (part, page) => '$part，$page',
    onDevice: (device) => '在 $device 上',
    deviceAt: (device, where) => '$device：$where',
    author: '作者',
    edition: '版本',
    collection: '合集',
    languages: '语言',
    and: '、',
    pagesTurn: '翻页',
    rightToLeft: '从右往左',
    leftToRight: '从左往右',
    nothingToRead: '里面没有可读的',
    read: '开始读',
    goOn: (where) => '接着读：$where',
    notKept: (why) => '读到哪里还没有记下来：$why',
    noPagesLong: '这一本没有可以显示的页。',
    epubLong: '这是 EPUB，这里还不能读。',
    otherFormLong: '这种格式这里还不能读。',
    turnsLeft: '从右往左翻',
    turnsRight: '从左往右翻',
    twoPages: '两页并排',
    onePage: '一次一页',
    slow: '正在从家里的书库取这一册。大的扫描本，第一页要等一会儿。',
    long: '一分钟了还没取到。可以先返回，过一会儿再试。',
    notAnImage: '这一页的图片在这里显示不了。',
    unreachable: '现在连不上书库。',
    troubles: const {
      'no_person': '这台设备还没有配对给家里的某个人。请管家的人为你配对。',
      'not_found': '没有找到，或者你不能读它。',
      'denied': '这一页的配对不包括书库。',
    },
  );
}
