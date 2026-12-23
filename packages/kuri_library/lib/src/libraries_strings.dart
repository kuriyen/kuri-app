import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'libraries.dart';

/// Every word an owner's page of the library shows, in English and Chinese.
/// One class, two instances: a sentence missing from one is an error when it
/// is compiled. The names of libraries, books and ratings are the home's.
final class LibrariesStrings {
  const LibrariesStrings._({
    required this.title,
    required this.about,
    required this.again,
    required this.tryAgain,
    required this.back,
    required this.none,
    required this.noneWhy,
    required this.add,
    required this.reads,
    required this.readers,
    required this.gone,
    required this.making,
    required this.notMade,
    required this.change,
    required this.leave,
    required this.name,
    required this.nameWrong,
    required this.folder,
    required this.folderWhy,
    required this.folderWrong,
    required this.choose,
    required this.addWhy,
    required this.make,
    required this.made,
    required this.minors,
    required this.minorsWhy,
    required this.upTo,
    required this.nothingRated,
    required this.otherRating,
    required this.unratedToo,
    required this.unratedTooWhy,
    required this.rateThem,
    required this.unrated,
    required this.unratedWhy,
    required this.noneUnrated,
    required this.noneUnratedWhy,
    required this.rating,
    required this.rated,
    required this.more,
    required this.unsure,
    required this.unsureMade,
    required this.unreachable,
    required this.trouble,
    required this.troubles,
    required this.notOwner,
  });

  static LibrariesStrings of(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh' ? zh : en;

  final String title;
  final String about;
  final String again;
  final String tryAgain;
  final String back;
  final String none;
  final String noneWhy;
  final String add;
  final String reads;
  final Map<Readers, String> readers;
  final String gone;
  final String Function(String name) making;
  final String Function(String name) notMade;
  final String change;
  final String leave;
  final String name;
  final String nameWrong;
  final String folder;
  final String folderWhy;
  final String folderWrong;
  final String choose;
  final String addWhy;
  final String make;
  final String Function(String name) made;
  final String minors;
  final String minorsWhy;
  final String upTo;
  final String nothingRated;
  final String Function(int rating) otherRating;
  final String unratedToo;
  final String unratedTooWhy;
  final String rateThem;
  final String unrated;
  final String unratedWhy;
  final String noneUnrated;
  final String noneUnratedWhy;
  final String rating;
  final String Function(String name, String rating) rated;
  final String more;
  final String unsure;
  final String unsureMade;
  final String unreachable;
  final String trouble;
  final Map<String, String> troubles;
  final String notOwner;

  /// Why something could not be done, in words for the person; and, where the
  /// home says more than they do, its own.
  String why(BackendError e, {bool made = false}) {
    if (isLost(e)) return made ? unsureMade : unsure;
    if (e.offline || e.code == 'unavailable') return unreachable;
    final text = troubles[e.code] ?? trouble;
    return switch (e.message) {
      final said?
          when said.isNotEmpty &&
              const {
                'not_apart',
                'not_ready',
                'not_found',
                'storage',
                'bad_name',
              }.contains(e.code) =>
        '$text ($said)',
      _ => text,
    };
  }

  /// Why something could not be read: nothing was asked to be done.
  String notRead(BackendError e) => isLost(e) ? unreachable : why(e);

  static final en = LibrariesStrings._(
    title: 'Libraries',
    about:
        'Folders of books the home reads from, who reads each, and what is '
        'kept from anyone under age.',
    again: 'Look again',
    tryAgain: 'Try again',
    back: 'Back',
    none: 'No library yet',
    noneWhy:
        'Make one of a folder with books in it. The books stay where they are.',
    add: 'Make a library',
    reads: 'Who reads it',
    readers: const {
      Readers.nobody: 'Nobody',
      Readers.adults: 'Adults',
      Readers.everyone: 'Everyone',
      Readers.other: 'Some whom this page does not know',
    },
    gone:
        'This library is not there any more. Until you choose Nobody, whoever '
        'is new and should read it gets no book at all.',
    making: (name) => 'Making $name. This may take a minute or two…',
    notMade: (name) => '$name was not made',
    change: 'Change it',
    leave: 'Leave it',
    name: 'Name',
    nameWrong: 'A name of 1 to 100 characters is needed.',
    folder: 'Folder',
    folderWhy: 'Its whole path on the machine that has the files.',
    folderWrong: 'A whole path is needed, such as /srv/books/novels.',
    choose: 'Choose',
    addWhy:
        'Adults read it at first. You say afterwards whether others do. A '
        'folder that is shared as files cannot be a library as well.',
    make: 'Make it',
    made: (name) => '$name is made, for adults to read.',
    minors: 'Under age',
    minorsWhy:
        'Whoever is under age reads the libraries that everyone reads, and '
        'there only what these let through.',
    upTo: 'Rated no higher than',
    nothingRated: 'Nothing that is rated',
    otherRating: (rating) => 'Rating $rating',
    unratedToo: 'Books with no rating too',
    unratedTooWhy: 'If not, a book is theirs to read once it is rated.',
    rateThem: 'Give a rating to the books that have none',
    unrated: 'Books with no rating',
    unratedWhy:
        'A rating given here stays, whatever the book\'s file says later. Rate '
        'first what everyone reads: a file may say that its rating is pending, '
        'and anyone under age is shown such a book until it has one.',
    noneUnrated: 'Every book has a rating',
    noneUnratedWhy: 'One that comes without any shows up here.',
    rating: 'Rating',
    rated: (name, rating) => '$name: $rating',
    more: 'More',
    unsure:
        'No answer came. It may have been done all the same: look here again '
        'before you try once more.',
    unsureMade:
        'No answer came. It may still be made. You can try again with the same '
        'name and folder: it is not made twice.',
    unreachable: 'The library can\'t be reached right now.',
    trouble: 'That did not work.',
    troubles: const {
      'denied':
          'This page\'s pairing does not include the library. Pair the '
          'browser again, as a setup page.',
      'no_person': 'This device is not paired for a person of this home.',
      'not_owner': 'Only an owner can do this.',
      'read_only': 'Only an owner can do this.',
      'not_ready': 'The home is not ready for this yet, and nothing was done.',
      'not_apart':
          'A library shares no folder with the shared files or with another '
          'library.',
      'not_found': 'It is not there.',
      'conflict': 'Another library has this name. Choose another.',
      'bad_name': 'The home does not take this name or this folder.',
      'bad_range': 'There is no such rating any more. Look again.',
      'storage': 'The home\'s books or what it keeps could not be reached.',
      'no_such_method': 'The home is too old for this. Update it first.',
    },
    notOwner: 'Only an owner decides who reads what, on the setup page.',
  );

  static final zh = LibrariesStrings._(
    title: '书库',
    about: '家里从哪些文件夹读书，每个书库谁能看，哪些书不给未成年人看。',
    again: '重新载入',
    tryAgain: '再试一次',
    back: '返回',
    none: '还没有书库',
    noneWhy: '选一个放书的文件夹，把它建成书库。书留在原来的地方。',
    add: '新建书库',
    reads: '谁能看',
    readers: const {
      Readers.nobody: '没有人',
      Readers.adults: '成年人',
      Readers.everyone: '所有人',
      Readers.other: '这一页不认识的一些人',
    },
    gone: '这个书库已经不在了。在你选「没有人」之前，本来该能看它的新成员什么书都看不了。',
    making: (name) => '正在新建$name，可能要一两分钟…',
    notMade: (name) => '$name没有建成',
    change: '修改',
    leave: '不建了',
    name: '名称',
    nameWrong: '名称要有 1 到 100 个字。',
    folder: '文件夹',
    folderWhy: '它在存放文件的那台机器上的完整路径。',
    folderWrong: '要写完整路径，例如 /srv/books/novels。',
    choose: '选择',
    addWhy: '刚建好时只有成年人能看，之后你再决定要不要给别人看。已经作为文件共享的文件夹不能同时是书库。',
    make: '新建',
    made: (name) => '$name已建好，成年人能看。',
    minors: '未成年人',
    minorsWhy: '未成年人能看「所有人」都能看的书库，而且只看得到下面允许的书。',
    upTo: '分级最高到',
    nothingRated: '有分级的都不能看',
    otherRating: (rating) => '分级 $rating',
    unratedToo: '没有分级的书也能看',
    unratedTooWhy: '如果关着，一本书要先有分级，他们才看得到。',
    rateThem: '给没有分级的书定分级',
    unrated: '没有分级的书',
    unratedWhy:
        '在这里定的分级会一直有效，不管书的文件以后怎么写。请先给所有人都能看的书定分级：有的文件写着「分级待定」，这样的书在定好之前，未成年人看得到。',
    noneUnrated: '每本书都有分级',
    noneUnratedWhy: '以后有没分级的书，会出现在这里。',
    rating: '分级',
    rated: (name, rating) => '$name：$rating',
    more: '更多',
    unsure: '没有收到回应，但可能已经做成了。再试之前，请先看看这里。',
    unsureMade: '没有收到回应，可能还在建。可以用同样的名称和文件夹再试一次，不会建出两个。',
    unreachable: '现在连不上书库。',
    trouble: '没有做成。',
    troubles: const {
      'denied': '这一页的配对不包括书库。请把这个浏览器重新配对为设置页。',
      'no_person': '这台设备还没有配对给家里的某个人。',
      'not_owner': '只有主人能做这件事。',
      'read_only': '只有主人能做这件事。',
      'not_ready': '家里还没准备好，什么都没有做。',
      'not_apart': '书库的文件夹不能和共享的文件或别的书库重叠。',
      'not_found': '它不在那里。',
      'conflict': '已经有书库叫这个名称。请换一个。',
      'bad_name': '这个名称或这个文件夹用不了。',
      'bad_range': '已经没有这个分级了。请重新载入。',
      'storage': '家里的书或保存的东西读写不了。',
      'no_such_method': '家里的版本太旧，还做不了这件事。请先更新。',
    },
    notOwner: '只有主人能在设置页决定谁看什么。',
  );
}
