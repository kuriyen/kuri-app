import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'rules.dart';

/// Every word an owner's page of the drive shows, in English and Chinese. One
/// class, two instances: a sentence missing from one is an error when it is
/// compiled.
final class RulesStrings {
  const RulesStrings._({
    required this.title,
    required this.about,
    required this.none,
    required this.noneWhy,
    required this.add,
    required this.again,
    required this.tryAgain,
    required this.back,
    required this.edit,
    required this.stop,
    required this.stopSure,
    required this.stopWhy,
    required this.stopped,
    required this.cancel,
    required this.groups,
    required this.and,
    required this.looks,
    required this.changes,
    required this.eachHas,
    required this.eachOwn,
    required this.closed,
    required this.pick,
    required this.pickWhy,
    required this.noRoots,
    required this.noRootsWhy,
    required this.noFolders,
    required this.shareThis,
    required this.notFree,
    required this.already,
    required this.alreadyWhy,
    required this.holds,
    required this.badName,
    required this.chooseWhy,
    required this.chooseThis,
    required this.notWhole,
    required this.takenWhy,
    required this.more,
    required this.up,
    required this.folder,
    required this.fixed,
    required this.name,
    required this.nameNeeded,
    required this.kind,
    required this.kinds,
    required this.each,
    required this.eachWhy,
    required this.mayLook,
    required this.mayChange,
    required this.eachLook,
    required this.eachChange,
    required this.ownersToo,
    required this.changersToo,
    required this.nobodyWhy,
    required this.onlyRead,
    required this.persons,
    required this.personsWhy,
    required this.choosePerson,
    required this.nobodyLeft,
    required this.notHere,
    required this.addPerson,
    required this.takeOut,
    required this.share,
    required this.save,
    required this.leave,
    required this.leaveWhy,
    required this.stay,
    required this.discard,
    required this.shared,
    required this.saved,
    required this.unsure,
    required this.notDone,
    required this.changedElsewhere,
    required this.removedElsewhere,
    required this.unreachable,
    required this.trouble,
    required this.troubles,
    required this.notOwner,
  });

  static RulesStrings of(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh' ? zh : en;

  final String title;
  final String about;
  final String none;
  final String noneWhy;
  final String add;
  final String again;
  final String tryAgain;
  final String back;
  final String Function(String name) edit;
  final String stop;
  final String Function(String name) stopSure;
  final String stopWhy;
  final String Function(String name) stopped;
  final String cancel;
  final Map<Group, String> groups;
  final String and;
  final String Function(String who) looks;
  final String Function(String who) changes;
  final String Function(String who) eachHas;
  final String eachOwn;
  final String closed;
  final String pick;
  final String pickWhy;
  final String noRoots;
  final String noRootsWhy;
  final String noFolders;
  final String shareThis;
  final String notFree;
  final String Function(String? name) already;
  final String alreadyWhy;
  final String holds;
  final String badName;

  /// Where a folder is chosen for something else than sharing it.
  final String chooseWhy;
  final String chooseThis;
  final String notWhole;
  final String takenWhy;
  final String more;
  final String Function(String folder) up;
  final String folder;
  final String fixed;
  final String name;
  final String nameNeeded;
  final String kind;
  final Map<String, String> kinds;
  final String each;
  final String eachWhy;
  final String mayLook;
  final String mayChange;
  final String eachLook;
  final String eachChange;
  final String ownersToo;
  final String changersToo;
  final String nobodyWhy;
  final String onlyRead;
  final String persons;
  final String personsWhy;
  final String choosePerson;
  final String nobodyLeft;
  final String Function(String person) notHere;
  final String addPerson;
  final String Function(String person) takeOut;
  final String share;
  final String save;
  final String leave;
  final String leaveWhy;
  final String stay;
  final String discard;
  final String Function(String name) shared;
  final String Function(String name) saved;
  final String unsure;
  final String notDone;
  final String changedElsewhere;
  final String removedElsewhere;
  final String unreachable;
  final String trouble;
  final Map<String, String> troubles;
  final String notOwner;

  /// `Adults, Bo, cy`: persons as they are [called], where that is known.
  String whom(Allowed who, [Map<String, String>? called]) => [
    groups[who.group]!,
    for (final person in who.persons) called?[person] ?? person,
  ].join(and);

  String kindOf(String kind) => kinds[kind] ?? kinds['other']!;

  /// Why something could not be done, in words for the person; and, where
  /// the drive says more than they do, its own.
  String why(BackendError e) {
    if (e.offline || e.code == 'unavailable') return unreachable;
    final text = troubles[e.code] ?? trouble;
    return switch (e.message) {
      final said?
          when said.isNotEmpty &&
              const {'not_apart', 'storage', 'bad_name'}.contains(e.code) =>
        '$text ($said)',
      _ => text,
    };
  }

  static final en = RulesStrings._(
    title: 'Shared folders',
    about:
        'The folders of the home that its people reach from anywhere, and who '
        'may look at each and change it.',
    none: 'No folder is shared yet',
    noneWhy:
        'Share one, and whoever you say finds it in their files. It stays '
        'where it is.',
    add: 'Share a folder',
    again: 'Look again',
    tryAgain: 'Try again',
    back: 'Back',
    edit: (name) => 'Change $name',
    stop: 'Stop sharing',
    stopSure: (name) => 'Stop sharing $name?',
    stopWhy:
        'Nobody reaches it from their files any more. The folder and all that '
        'is in it stay where they are.',
    stopped: (name) => '$name is no longer shared.',
    cancel: 'Cancel',
    groups: const {
      Group.nobody: 'Nobody',
      Group.owners: 'Owners',
      Group.adults: 'Adults',
      Group.everyone: 'Everyone',
      Group.other: 'A group this page does not know',
    },
    and: ', ',
    looks: (who) => 'May look: $who',
    changes: (who) => 'May change: $who',
    eachHas: (who) => 'Have a folder in it: $who',
    eachOwn: 'A folder of their own for each person',
    closed: 'Nobody can open it now:',
    pick: 'Which folder?',
    pickWhy:
        'Go into a folder to share one inside it. What the library or the '
        'drive keeps to itself is not listed.',
    noRoots: 'The drive was given no folder',
    noRootsWhy: 'It is told which it may share when it is installed.',
    noFolders: 'There is no folder in this one.',
    shareThis: 'Share this folder',
    notFree:
        'This one cannot be shared as a whole: it holds a folder that is '
        'shared already, or one that is kept apart. One inside it may be free.',
    already: (name) => name == null ? 'Shared already' : 'Shared as $name',
    alreadyWhy:
        'To share something inside it apart, stop sharing the whole first.',
    holds: 'Not as a whole: look inside',
    badName: 'Its name cannot be used here',
    chooseWhy:
        'To choose one of these, open it. Folders that are the library\'s '
        'already are not listed.',
    chooseThis: 'Choose this folder',
    notWhole:
        'This one cannot be chosen as a whole: it holds a folder that is '
        'shared, or one that is kept apart. Another in it may be free.',
    takenWhy: 'Stop sharing it first, under Shared folders.',
    more: 'More',
    up: (folder) => 'Up to $folder',
    folder: 'Folder',
    fixed:
        'The folder, and whether each person has their own in it, cannot be '
        'changed. Stop sharing it and share it again instead.',
    name: 'Name',
    nameNeeded: 'It needs a name.',
    kind: 'What is in it',
    kinds: const {
      'files': 'Files',
      'books': 'Books',
      'video': 'Films and video',
      'music': 'Music',
      'games': 'Games',
      'other': 'Something else',
    },
    each: 'Give each person a folder of their own in it',
    eachWhy:
        'It is made when they first look, and nobody sees another\'s, not even '
        'an owner. This cannot be changed later.',
    mayLook: 'Who may look',
    mayChange: 'Who may change it',
    eachLook: 'Who has one',
    eachChange: 'Who may change what is in theirs',
    ownersToo: 'An owner always may.',
    changersToo: 'Whoever may change it may look too.',
    nobodyWhy: 'It is only looked at, by the owners too.',
    onlyRead: 'Nobody: its disk takes no change.',
    persons: 'And this person',
    personsWhy:
        'The name they were paired with, letter for letter. A name that '
        'nobody has lets nobody in.',
    choosePerson: 'Choose',
    nobodyLeft: 'Everyone in the home is named already.',
    notHere: (person) => '$person (not in the home)',
    addPerson: 'Add',
    takeOut: (person) => 'Take out $person',
    share: 'Share it',
    save: 'Save',
    leave: 'Leave this as it is?',
    leaveWhy: 'What you chose here is not saved.',
    stay: 'Stay',
    discard: 'Leave',
    shared: (name) => '$name is shared.',
    saved: (name) => '$name is changed.',
    unsure:
        'No answer came. It may have been done all the same: look at the '
        'list before you try again.',
    notDone: 'It did not get through, and nothing was changed. Try again.',
    changedElsewhere:
        'Another owner changed it meanwhile. This is how it is now; your '
        'choices are not saved.',
    removedElsewhere: 'Another owner stopped sharing it meanwhile.',
    unreachable: 'The drive can\'t be reached right now.',
    trouble: 'That did not work.',
    troubles: const {
      'denied':
          'This page\'s pairing does not include the drive. Pair the browser '
          'again, with the drive among its services.',
      'no_person': 'This device is not paired for a person of this home.',
      'not_ready':
          'The drive does not run yet: the home\'s setup has still to tell it '
          'which folders are the library\'s.',
      'not_apart':
          'This folder cannot be shared: it is, holds or is in one that is '
          'shared already or kept apart.',
      'not_found': 'It is not there any more.',
      'conflict':
          'Another owner changed it meanwhile, and how it is now could not be '
          'read. Look at the list again.',
      'read_only':
          'The disk this folder is on takes no change, so nobody can be let '
          'change it. Choose Nobody.',
      'bad_name':
          'The drive does not take this name. Another folder may have it, or '
          'it is too long.',
      'too_large':
          'That is more than the drive takes: 100 folders, and 50 '
          'people named for one.',
      'storage': 'The disk failed, or does not let the drive into this folder.',
    },
    notOwner: 'Only an owner decides what is shared, on the setup page.',
  );

  static final zh = RulesStrings._(
    title: '共享的文件夹',
    about: '家里人在哪里都能打开的文件夹，以及每个文件夹谁能看、谁能改。',
    none: '还没有共享文件夹',
    noneWhy: '共享一个，你指定的人就会在自己的文件里看到它。文件夹留在原来的地方。',
    add: '共享文件夹',
    again: '重新载入',
    tryAgain: '再试一次',
    back: '返回',
    edit: (name) => '更改$name',
    stop: '不再共享',
    stopSure: (name) => '不再共享$name？',
    stopWhy: '大家的文件里不会再有它。文件夹和里面的东西都留在原处。',
    stopped: (name) => '$name已不再共享。',
    cancel: '取消',
    groups: const {
      Group.nobody: '没有人',
      Group.owners: '主人',
      Group.adults: '成年人',
      Group.everyone: '所有人',
      Group.other: '这一页不认识的一组人',
    },
    and: '、',
    looks: (who) => '能看：$who',
    changes: (who) => '能改：$who',
    eachHas: (who) => '在里面有文件夹：$who',
    eachOwn: '每人一个自己的文件夹',
    closed: '现在谁也打不开：',
    pick: '哪个文件夹？',
    pickWhy: '要共享里面的某一个，就点进去。书库和文件服务自己用的文件夹不列出来。',
    noRoots: '文件服务没有得到任何文件夹',
    noRootsWhy: '安装它的时候会指定可以共享哪些。',
    noFolders: '这里面没有文件夹。',
    shareThis: '共享这个文件夹',
    notFree: '这个文件夹不能整个共享：里面有已经共享的，或要单独保留的文件夹。里面别的文件夹也许可以。',
    already: (name) => name == null ? '已经共享' : '已共享为$name',
    alreadyWhy: '要单独共享里面的某一个，请先不再共享整个。',
    holds: '不能整个共享，可以进去选',
    badName: '这里用不了它的名字',
    chooseWhy: '要选里面的某一个，就点进去。已经属于书库的文件夹不列出来。',
    chooseThis: '选这个文件夹',
    notWhole: '这个文件夹不能整个选：里面有已经共享的，或要单独保留的文件夹。里面别的文件夹也许可以。',
    takenWhy: '请先在「共享的文件夹」里不再共享它。',
    more: '更多',
    up: (folder) => '上一层：$folder',
    folder: '文件夹',
    fixed: '文件夹本身，以及是否每人一个自己的，定了就不能改。要改，请不再共享，然后重新共享。',
    name: '名称',
    nameNeeded: '要有一个名称。',
    kind: '里面是什么',
    kinds: const {
      'files': '文件',
      'books': '书',
      'video': '影视',
      'music': '音乐',
      'games': '游戏',
      'other': '其他',
    },
    each: '在里面给每人一个自己的文件夹',
    eachWhy: '第一次打开时才建，谁也看不到别人的，主人也不行。以后不能改。',
    mayLook: '谁能看',
    mayChange: '谁能改',
    eachLook: '谁有一个',
    eachChange: '谁能改自己那个里面的东西',
    ownersToo: '主人总是可以。',
    changersToo: '能改的人也能看。',
    nobodyWhy: '只能看，主人也不能改。',
    onlyRead: '没有人：它所在的磁盘不能写入。',
    persons: '还有这个人',
    personsWhy: '配对时用的名字，一个字母都不能差。写了没人用的名字，不会放进任何人。',
    choosePerson: '选择',
    nobodyLeft: '家里的人都已经点名了。',
    notHere: (person) => '$person（不在家里）',
    addPerson: '添加',
    takeOut: (person) => '去掉$person',
    share: '共享',
    save: '保存',
    leave: '就这样离开？',
    leaveWhy: '你在这里选的还没有保存。',
    stay: '留下',
    discard: '离开',
    shared: (name) => '$name已共享。',
    saved: (name) => '$name已更改。',
    unsure: '没有收到回应，但可能已经做成了。再试之前，请先看看列表。',
    notDone: '没有送到，什么都没有改。请再试一次。',
    changedElsewhere: '另一位主人刚改过它。下面是现在的样子，你选的没有保存。',
    removedElsewhere: '另一位主人已不再共享它。',
    unreachable: '现在连不上文件服务。',
    trouble: '没有做成。',
    troubles: const {
      'denied': '这一页的配对不包括文件服务。请重新配对这个浏览器，把文件服务算进去。',
      'no_person': '这台设备还没有配对给家里的某个人。',
      'not_ready': '文件服务还没开始工作：家里的设置还没告诉它哪些文件夹属于书库。',
      'not_apart': '不能共享这个文件夹：它就是、包含或位于已经共享或要单独保留的文件夹。',
      'not_found': '它已经不在了。',
      'conflict': '另一位主人刚改过它，而现在的样子读不出来。请重新载入列表。',
      'read_only': '这个文件夹所在的磁盘不能写入，所以不能让任何人改。请选「没有人」。',
      'bad_name': '文件服务不接受这个名称。可能别的文件夹已经用了，或者太长。',
      'too_large': '超过了上限：最多 100 个文件夹，每个最多另外点名 50 人。',
      'storage': '磁盘出错，或者不让文件服务进入这个文件夹。',
    },
    notOwner: '只有主人能在设置页决定共享什么。',
  );
}
