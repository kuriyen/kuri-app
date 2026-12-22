import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'files.dart';

/// Every word the pages of the drive show, in English and Chinese. One class,
/// two instances: a sentence missing from one is an error when it is compiled.
final class DriveStrings {
  const DriveStrings._({
    required this.drive,
    required this.nothingShared,
    required this.nothingSharedWhy,
    required this.own,
    required this.readOnly,
    required this.empty,
    required this.emptyWrite,
    required this.emptyRead,
    required this.notHere,
    required this.notHereWhy,
    required this.toStart,
    required this.toFolder,
    required this.tryAgain,
    required this.readAgain,
    required this.cut,
    required this.back,
    required this.up,
    required this.more,
    required this.sendFiles,
    required this.newFolder,
    required this.folderName,
    required this.make,
    required this.order,
    required this.byName,
    required this.byModified,
    required this.bySize,
    required this.reversed,
    required this.download,
    required this.rename,
    required this.newName,
    required this.move,
    required this.moveHere,
    required this.moveTo,
    required this.remove,
    required this.removed,
    required this.undo,
    required this.backAgain,
    required this.trash,
    required this.trashEmpty,
    required this.trashEmptyWhy,
    required this.trashWhy,
    required this.restore,
    required this.earlier,
    required this.wasIn,
    required this.removedAt,
    required this.cancel,
    required this.close,
    required this.folder,
    required this.link,
    required this.badName,
    required this.badNameWhy,
    required this.size,
    required this.modified,
    required this.where,
    required this.show,
    required this.cannotDraw,
    required this.firstPart,
    required this.dropHere,
    required this.transfers,
    required this.waiting,
    required this.sent,
    required this.saved,
    required this.stopped,
    required this.stop,
    required this.clear,
    required this.fold,
    required this.unfold,
    required this.taken,
    required this.takenByFolder,
    required this.takenByOther,
    required this.replace,
    required this.keepBoth,
    required this.skip,
    required this.forAll,
    required this.progress,
    required this.allSent,
    required this.someFailed,
    required this.someAsk,
    required this.sentence,
    required this.troubles,
    required this.unreachable,
    required this.trouble,
  });

  static DriveStrings of(BuildContext context) =>
      forLocale(Localizations.maybeLocaleOf(context));

  static DriveStrings forLocale(Locale? locale) =>
      locale?.languageCode == 'zh' ? zh : en;

  final String drive;
  final String nothingShared;
  final String nothingSharedWhy;
  final String own;
  final String readOnly;
  final String empty;
  final String emptyWrite;
  final String emptyRead;
  final String notHere;
  final String notHereWhy;
  final String toStart;
  final String toFolder;
  final String tryAgain;
  final String readAgain;
  final String Function(int n) cut;
  final String back;
  final String Function(String folder) up;
  final String Function(String name) more;
  final String sendFiles;
  final String newFolder;
  final String folderName;
  final String make;
  final String order;
  final String byName;
  final String byModified;
  final String bySize;
  final String reversed;
  final String download;
  final String rename;
  final String newName;
  final String move;
  final String moveHere;
  final String Function(String name) moveTo;
  final String remove;
  final String Function(String name) removed;
  final String undo;
  final String Function(String name) backAgain;
  final String trash;
  final String trashEmpty;
  final String trashEmptyWhy;
  final String trashWhy;
  final String restore;
  final String earlier;
  final String Function(String folder) wasIn;
  final String Function(String when) removedAt;
  final String cancel;
  final String close;
  final String folder;
  final String link;
  final String badName;
  final String badNameWhy;
  final String size;
  final String modified;
  final String where;
  final String Function(String size) show;
  final String cannotDraw;
  final String firstPart;
  final String Function(String folder) dropHere;
  final String transfers;
  final String waiting;
  final String sent;
  final String saved;
  final String stopped;
  final String Function(String name) stop;
  final String clear;
  final String fold;
  final String unfold;
  final String Function(String size, String when) taken;
  final String takenByFolder;
  final String takenByOther;
  final String replace;
  final String keepBoth;
  final String skip;
  final String Function(int n) forAll;
  final String Function(String moved, String length) progress;
  final String Function(int n) allSent;
  final String Function(int n) someFailed;
  final String Function(int n) someAsk;

  /// The three above in one sentence.
  final String Function(List<String> parts) sentence;

  /// What a refusal's code is in words.
  final Map<String, String> troubles;
  final String unreachable;
  final String trouble;

  /// Why something could not be done.
  String why(BackendError e) => e.offline || e.code == 'unavailable'
      ? unreachable
      : troubles[e.code] ?? trouble;

  /// To the minute, in the person's own time zone, so that two files beside
  /// each other can be compared.
  static String when(DateTime at) {
    final l = at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${l.year}-${two(l.month)}-${two(l.day)} '
        '${two(l.hour)}:${two(l.minute)}';
  }

  /// How far a file is.
  String far(int moved, int length) => progress(sizeOf(moved), sizeOf(length));

  static final en = DriveStrings._(
    drive: 'Drive',
    nothingShared: 'Nothing is shared yet',
    nothingSharedWhy:
        'The folders this home shares with you are here, once an owner of '
        'the home adds one.',
    own: 'Only you see what is in it',
    readOnly: 'You can look here, and not change anything.',
    empty: 'Nothing in here',
    emptyWrite: 'Send files, or let go of some over this page.',
    emptyRead: 'This folder is empty.',
    notHere: 'Not here',
    notHereWhy:
        'It was moved, renamed or removed, or it is not shared with you.',
    toStart: 'To the places',
    toFolder: 'To its folder',
    tryAgain: 'Try again',
    readAgain: 'Load again',
    cut: (n) => 'Only the first $n are shown.',
    back: 'Back',
    up: (folder) => 'Up to $folder',
    more: (name) => 'More for $name',
    sendFiles: 'Send files',
    newFolder: 'New folder',
    folderName: 'The folder\'s name',
    make: 'Make',
    order: 'Order',
    byName: 'Name',
    byModified: 'Changed',
    bySize: 'Size',
    reversed: 'The other way round',
    download: 'Download',
    rename: 'Rename',
    newName: 'New name',
    move: 'Move',
    moveHere: 'Move here',
    moveTo: (name) => 'Move $name',
    remove: 'Remove',
    removed: (name) => '$name is in the trash.',
    undo: 'Put back',
    backAgain: (name) => '$name is back where it was.',
    trash: 'Trash',
    trashEmpty: 'The trash is empty',
    trashEmptyWhy: 'What is removed here waits in it.',
    trashWhy: 'What was removed or replaced here. It can be put back.',
    restore: 'Put back',
    earlier: 'Earlier ones',
    wasIn: (folder) => 'was in $folder',
    removedAt: (when) => 'removed $when',
    cancel: 'Cancel',
    close: 'Close',
    folder: 'Folder',
    link: 'A link to somewhere else, which the drive does not follow.',
    badName: 'A name that not every computer can open',
    badNameWhy:
        'Its name is one that not every computer can open. Rename it on '
        'the computer it came from to change it here.',
    size: 'Size',
    modified: 'Changed',
    where: 'In',
    show: (size) => 'Show it ($size)',
    cannotDraw: 'This cannot be shown here.',
    firstPart: 'Only its beginning is shown.',
    dropHere: (folder) => 'Let go to send to $folder',
    transfers: 'Files on their way',
    waiting: 'Waiting',
    sent: 'Sent',
    saved: 'Downloaded',
    stopped: 'Stopped',
    stop: (name) => 'Stop $name',
    clear: 'Clear',
    fold: 'Fold',
    unfold: 'Unfold',
    taken: (size, when) =>
        'There is a file of this name already: $size, changed $when.',
    takenByFolder: 'There is a folder of this name already.',
    takenByOther:
        'There is something of this name already, perhaps with other large '
        'and small letters.',
    replace: 'Replace',
    keepBoth: 'Keep both',
    skip: 'Skip',
    forAll: (n) => 'For all $n:',
    progress: (moved, length) => '$moved of $length',
    allSent: (n) => n == 1 ? '1 file arrived' : '$n files arrived',
    someFailed: (n) => n == 1 ? '1 file did not' : '$n files did not',
    someAsk: (n) => n == 1
        ? '1 file has a name that is taken'
        : '$n files have names that are taken',
    sentence: (parts) => '${parts.join('; ')}.',
    troubles: const {
      'no_person':
          'This device isn\'t paired for a person of this home. Ask '
          'whoever keeps the home to pair it for you.',
      'denied': 'This page\'s pairing does not include the drive.',
      'not_ready':
          'The drive does not run yet: an owner has to finish setting up the '
          'home.',
      'not_found': 'It is not there any more.',
      'read_only': 'You may look there, and not change anything.',
      'conflict':
          'It was changed somewhere else meanwhile. Load it again to see '
          'how it is now.',
      'taken': 'There is something of this name there already.',
      'no_way_back':
          'The folder it was in is not there any more, or it was put back '
          'already.',
      'bad_name':
          'The drive takes no name like this one: no / \\ : < > " | ? *, '
          'and no dot or space at the end.',
      'too_large': 'It is too large.',
      'size_mismatch': 'Not all of it came. Try again.',
      'storage': 'The disk of the home could not do it. It may be full.',
      'unreadable':
          'This device could not read it. A folder can\'t be sent as it is: '
          'pick the files in it.',
      'device': 'This device could not save it. Its disk may be full.',
    },
    unreachable: 'The drive can\'t be reached right now.',
    trouble: 'That did not work.',
  );

  static final zh = DriveStrings._(
    drive: '文件',
    nothingShared: '还没有共享的文件夹',
    nothingSharedWhy: '家里的主人添加文件夹以后，共享给你的会出现在这里。',
    own: '里面的东西只有你看得到',
    readOnly: '这里只能看，不能改。',
    empty: '这里是空的',
    emptyWrite: '上传文件，或者把文件拖到这一页上。',
    emptyRead: '这个文件夹里没有东西。',
    notHere: '不在这里',
    notHereWhy: '它被移走、改名或删除了，或者没有共享给你。',
    toStart: '回到开始',
    toFolder: '到它的文件夹',
    tryAgain: '再试一次',
    readAgain: '重新载入',
    cut: (n) => '只显示了前 $n 个。',
    back: '返回',
    up: (folder) => '上一层：$folder',
    more: (name) => '$name 的更多操作',
    sendFiles: '上传文件',
    newFolder: '新建文件夹',
    folderName: '文件夹的名字',
    make: '新建',
    order: '排序',
    byName: '名字',
    byModified: '修改时间',
    bySize: '大小',
    reversed: '倒过来',
    download: '下载',
    rename: '改名',
    newName: '新名字',
    move: '移动',
    moveHere: '移到这里',
    moveTo: (name) => '移动 $name',
    remove: '删除',
    removed: (name) => '$name 已放进回收站。',
    undo: '放回去',
    backAgain: (name) => '$name 已放回原处。',
    trash: '回收站',
    trashEmpty: '回收站是空的',
    trashEmptyWhy: '在这里删除的东西会先放在回收站里。',
    trashWhy: '在这里删除或被替换的东西，可以放回去。',
    restore: '放回去',
    earlier: '更早的',
    wasIn: (folder) => '原来在 $folder',
    removedAt: (when) => '$when 删除',
    cancel: '取消',
    close: '关闭',
    folder: '文件夹',
    link: '这是指向别处的链接，这里不会打开它。',
    badName: '不是每台电脑都能打开的名字',
    badNameWhy: '不是每台电脑都能打开这个名字。要在这里改动它，请先在原来的电脑上改名。',
    size: '大小',
    modified: '修改时间',
    where: '位置',
    show: (size) => '显示（$size）',
    cannotDraw: '这里显示不了它。',
    firstPart: '只显示了开头。',
    dropHere: (folder) => '松手就上传到 $folder',
    transfers: '传输中的文件',
    waiting: '等待中',
    sent: '已上传',
    saved: '已下载',
    stopped: '已停止',
    stop: (name) => '停止 $name',
    clear: '清除',
    fold: '收起',
    unfold: '展开',
    taken: (size, when) => '这里已经有同名的文件：$size，$when 改过。',
    takenByFolder: '这里已经有同名的文件夹。',
    takenByOther: '这里已经有这个名字的东西，也许只是大小写不同。',
    replace: '替换',
    keepBoth: '两个都留',
    skip: '跳过',
    forAll: (n) => '全部 $n 个：',
    progress: (moved, length) => '$moved / $length',
    allSent: (n) => '$n 个文件传好了',
    someFailed: (n) => '$n 个没有成功',
    someAsk: (n) => '$n 个的名字已被占用',
    sentence: (parts) => '${parts.join('，')}。',
    troubles: const {
      'no_person': '这台设备还没有配对给家里的某个人。请管家的人为你配对。',
      'denied': '这一页的配对不包括文件。',
      'not_ready': '文件服务还没开始工作：主人要先把家里的设置做完。',
      'not_found': '它已经不在了。',
      'read_only': '那里只能看，不能改。',
      'conflict': '它在别处被改动了。请重新载入，看看现在的样子。',
      'taken': '那里已经有这个名字的东西。',
      'no_way_back': '它原来的文件夹已经不在了，或者它已经放回去了。',
      'bad_name': '这个名字不能用：不能有 / \\ : < > " | ? *，结尾不能是点或空格。',
      'too_large': '它太大了。',
      'size_mismatch': '没有收全，请再试一次。',
      'storage': '家里的磁盘没能完成，也许是满了。',
      'unreadable': '这台设备读不了它。文件夹不能直接上传，请选里面的文件。',
      'device': '这台设备没能保存它，也许是磁盘满了。',
    },
    unreachable: '现在连不上家里的文件。',
    trouble: '没有成功。',
  );
}
