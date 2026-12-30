import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'household.dart';

/// What a person is in the home.
enum Standing {
  minor,
  adult,
  owner;

  static Standing of(Person p) => p.owner
      ? owner
      : p.minor
      ? minor
      : adult;
}

/// Every word these pages show, in English and Chinese. One class, two
/// instances: a sentence missing from one is an error when it is compiled.
final class HouseholdStrings {
  const HouseholdStrings._({
    required this.people,
    required this.peopleWhy,
    required this.again,
    required this.tryAgain,
    required this.back,
    required this.cancel,
    required this.save,
    required this.add,
    required this.remove,
    required this.owner,
    required this.adult,
    required this.minor,
    required this.devices,
    required this.noDevice,
    required this.open,
    required this.addPerson,
    required this.name,
    required this.nameWhy,
    required this.nameWrong,
    required this.nameTaken,
    required this.called,
    required this.calledWhy,
    required this.calledWrong,
    required this.calledNot,
    required this.which,
    required this.whichWhy,
    required this.isMinor,
    required this.isMinorWhy,
    required this.ownerIsAdult,
    required this.agentsFirst,
    required this.minorSure,
    required this.minorWhy,
    required this.grownSure,
    required this.grownWhy,
    required this.yes,
    required this.isOwner,
    required this.isOwnerWhy,
    required this.adultFirst,
    required this.ownerSure,
    required this.ownerWhy,
    required this.notOwnerSure,
    required this.notOwnerWhy,
    required this.mayUse,
    required this.usesAll,
    required this.keeps,
    required this.nothingToGive,
    required this.notRunByHome,
    required this.takeSure,
    required this.takeWhy,
    required this.takeBack,
    required this.devicesOf,
    required this.devicesWhy,
    required this.roles,
    required this.thisBrowser,
    required this.notPaired,
    required this.unpair,
    required this.unpairThis,
    required this.unpairSure,
    required this.unpairWhy,
    required this.unpairMeWhy,
    required this.pair,
    required this.pairFor,
    required this.pairAs,
    required this.pairWhy,
    required this.program,
    required this.programWhy,
    required this.address,
    required this.noAddress,
    required this.makeTicket,
    required this.forOne,
    required this.until,
    required this.scan,
    required this.openLink,
    required this.giveTicket,
    required this.copyLink,
    required this.copyTicket,
    required this.copied,
    required this.notCopied,
    required this.codeFor,
    required this.waitsForDevice,
    required this.paired,
    required this.ticketGone,
    required this.another,
    required this.done,
    required this.withdraw,
    required this.tickets,
    required this.withdrawThis,
    required this.agents,
    required this.agentsWhy,
    required this.addAgent,
    required this.agentName,
    required this.agentNameWhy,
    required this.renameThis,
    required this.agentCalled,
    required this.pairThis,
    required this.removeThis,
    required this.removeAgentSure,
    required this.removeAgentWhy,
    required this.rename,
    required this.removeSure,
    required this.removeWhy,
    required this.removed,
    required this.removePerson,
    required this.goneMeanwhile,
    required this.services,
    required this.servicesWhy,
    required this.serviceNames,
    required this.serviceWhy,
    required this.serviceNext,
    required this.lacks,
    required this.runs,
    required this.notRunning,
    required this.notAdded,
    required this.ownersOnly,
    required this.addService,
    required this.addThis,
    required this.starting,
    required this.addedNow,
    required this.stopSure,
    required this.stopWhy,
    required this.waiting,
    required this.making,
    required this.forgets,
    required this.starts,
    required this.stops,
    required this.owes,
    required this.stuck,
    required this.unsure,
    required this.unsureTicket,
    required this.unreachable,
    required this.trouble,
    required this.troubles,
    required this.and,
  });

  static HouseholdStrings of(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'zh' ? zh : en;

  final String people;
  final String peopleWhy;
  final String again;
  final String tryAgain;
  final String back;
  final String cancel;
  final String save;
  final String add;
  final String remove;
  final String owner;
  final String adult;
  final String minor;
  final String Function(String n) devices;
  final String noDevice;
  final String Function(String who) open;
  final String addPerson;
  final String name;
  final String nameWhy;
  final String nameWrong;
  final String nameTaken;
  final String called;
  final String calledWhy;
  final String calledWrong;
  final String calledNot;
  final String which;
  final Map<Standing, String> whichWhy;
  final String isMinor;
  final String isMinorWhy;
  final String ownerIsAdult;
  final String agentsFirst;
  final String Function(String who) minorSure;
  final String minorWhy;
  final String Function(String who) grownSure;
  final String grownWhy;
  final String yes;
  final String isOwner;
  final String isOwnerWhy;
  final String adultFirst;
  final String Function(String who) ownerSure;
  final String ownerWhy;
  final String Function(String who) notOwnerSure;
  final String notOwnerWhy;
  final String mayUse;
  final String usesAll;
  final String Function(String what) keeps;
  final String nothingToGive;
  final String notRunByHome;
  final String Function(String what, String who) takeSure;
  final String takeWhy;
  final String takeBack;
  final String devicesOf;
  final String devicesWhy;
  final Map<Role, String> roles;
  final String thisBrowser;
  final String notPaired;
  final String unpair;
  final String Function(String what) unpairThis;
  final String Function(String what) unpairSure;
  final String unpairWhy;
  final String unpairMeWhy;
  final String pair;
  final String Function(String who) pairFor;
  final String pairAs;
  final Map<Role, String> pairWhy;
  final String program;
  final String programWhy;
  final String address;
  final String noAddress;
  final String makeTicket;
  final String forOne;
  final String Function(String time) until;
  final String scan;
  final String openLink;
  final String giveTicket;
  final String copyLink;
  final String copyTicket;
  final String copied;
  final String notCopied;
  final String codeFor;
  final String waitsForDevice;
  final String paired;
  final String ticketGone;
  final String another;
  final String done;
  final String withdraw;
  final String tickets;
  final String Function(String what) withdrawThis;
  final String agents;
  final String agentsWhy;
  final String addAgent;
  final String agentName;
  final String agentNameWhy;
  final String Function(String what) renameThis;
  final String agentCalled;
  final String Function(String what) pairThis;
  final String Function(String what) removeThis;
  final String Function(String what) removeAgentSure;
  final String removeAgentWhy;
  final String rename;
  final String Function(String who) removeSure;
  final String removeWhy;
  final String Function(String who) removed;
  final String removePerson;
  final String goneMeanwhile;
  final String services;
  final String servicesWhy;
  final Map<String, String> serviceNames;
  final Map<String, String> serviceWhy;

  /// What an owner says of one once it runs.
  final Map<String, String> serviceNext;
  final Map<Lacks, String> lacks;
  final String runs;
  final String notRunning;
  final String notAdded;
  final String ownersOnly;
  final String addService;
  final String Function(String what) addThis;
  final String starting;
  final String addedNow;
  final String Function(String what) stopSure;
  final String stopWhy;
  final String waiting;
  final String making;
  final String Function(String service, String who) forgets;
  final String Function(String service) starts;
  final String Function(String service) stops;
  final String Function(String service) owes;
  final String stuck;
  final String unsure;
  final String unsureTicket;
  final String unreachable;
  final String trouble;
  final Map<String, String> troubles;
  final String and;

  String standing(Person p) => switch (Standing.of(p)) {
    Standing.minor => minor,
    Standing.adult => adult,
    Standing.owner => owner,
  };

  /// What a service is called; one this page does not know, by its name.
  String service(String name) => serviceNames[name] ?? name;

  /// What a device or a ticket is: a program by its name.
  String device(Role role, String? agent) =>
      agent == null ? roles[role]! : '${roles[role]}$and$agent';

  /// What a change waits for.
  String waits(Waiting waiting, Home home) {
    final what = service(waiting.service);
    final whom = waiting.person;
    return switch (waiting.to) {
      Owed.forget when whom != null => forgets(
        what,
        home.person(whom)?.called ?? whom,
      ),
      Owed.start => starts(what),
      Owed.stop => stops(what),
      _ => owes(what),
    };
  }

  /// Why something could not be done, in words for the person; and, where the
  /// home says more than they do, its own.
  String why(BackendError e) {
    if (e.offline && e.code != 'unavailable') return unreachable;
    final text = troubles[e.code] ?? trouble;
    return switch (e.message) {
      final said?
          when said.isNotEmpty &&
              const {'not_started', 'gateway', 'storage'}.contains(e.code) =>
        '$text $said',
      _ => text,
    };
  }

  static final en = HouseholdStrings._(
    people: 'People',
    peopleWhy:
        'Who lives in the home, their devices, and what each of them may use.',
    again: 'Look again',
    tryAgain: 'Try again',
    back: 'Back',
    cancel: 'Cancel',
    save: 'Save',
    add: 'Add',
    remove: 'Remove',
    owner: 'Owner',
    adult: 'Adult',
    minor: 'Under age',
    devices: (n) => 'Devices: $n',
    noDevice: 'No device yet',
    open: (who) => 'Show $who',
    addPerson: 'Add a person',
    name: 'Their name for the home',
    nameWhy:
        'Small letters a to z, digits and hyphens. It is theirs for good: it cannot be changed, nor given to anyone else later.',
    nameWrong: 'Only a to z, 0 to 9 and -, not a hyphen first, and 64 at most.',
    nameTaken: 'Someone in the home has this name.',
    called: 'What people call them',
    calledWhy: 'In any script. Without it, the name is shown.',
    calledWrong: '64 characters at most, on one line.',
    calledNot:
        'The person is added. What people call them could not be saved: try it again here.',
    which: 'They are',
    whichWhy: const {
      Standing.minor:
          'Sees only what is fit for them, and no program can act for them.',
      Standing.adult: 'Uses what an owner gives them.',
      Standing.owner:
          'An adult who uses everything the home runs, and decides here as '
          'you do.',
    },
    isMinor: 'Under age',
    isMinorWhy:
        'Sees only what is fit for them, and no program can act for them.',
    ownerIsAdult: 'An owner is an adult. Make them no owner first.',
    agentsFirst:
        'They have agents of their own, and someone under age has none. Remove those first.',
    minorSure: (who) => 'Say that $who is under age?',
    minorWhy: 'The programs that act for them are unpaired.',
    grownSure: (who) => 'Say that $who is an adult?',
    grownWhy:
        'They no longer see only what is fit for someone under age, and programs can act for them.',
    yes: 'Yes',
    isOwner: 'Owner of the home',
    isOwnerWhy: 'Uses everything the home runs, and decides here as you do.',
    adultFirst: 'Only an adult can be an owner.',
    ownerSure: (who) => 'Make $who an owner?',
    ownerWhy: 'They can change everything here, and remove other owners too.',
    notOwnerSure: (who) => 'Stop $who being an owner?',
    notOwnerWhy:
        'They keep only what was given to them by name. If this is you, this page stops working for you.',
    mayUse: 'May use',
    usesAll: 'An owner uses everything the home runs.',
    keeps: (what) => 'Kept if they stop being an owner: $what.',
    nothingToGive: 'The home runs nothing yet that can be given.',
    notRunByHome: 'The home does not run it now.',
    takeSure: (what, who) => 'Take $what back from $who?',
    takeWhy:
        'It forgets them, and what it kept for them can be gone if you give it back later.',
    takeBack: 'Take back',
    devicesOf: 'Devices',
    devicesWhy: 'A device shows up here once it is paired.',
    roles: const {
      Role.app: 'The app',
      Role.setup: 'The setup page',
      Role.page: 'The everyday page',
      Role.preview: 'The page for looking at changes',
      Role.agent: 'A program',
      Role.other: 'Something this page does not know',
    },
    thisBrowser: 'This browser',
    notPaired:
        'It can use nothing: the home does not hold it as this. Unpair it, and pair it again.',
    unpair: 'Unpair',
    unpairThis: (what) => 'Unpair $what',
    unpairSure: (what) => 'Unpair $what?',
    unpairWhy: 'It reaches the home no more until it is paired again.',
    unpairMeWhy:
        'This is the browser you are using. To come back here you need a new link from another owner.',
    pair: 'Pair a device',
    pairFor: (who) => 'Pair a device for $who',
    pairAs: 'What is it?',
    pairWhy: const {
      Role.app: 'On a phone or a computer. It scans a code.',
      Role.page: 'In a browser. It opens a link.',
      Role.setup: 'This page, in another browser. It opens a link.',
      Role.agent:
          'It acts for them, as the assistant does. It is given a ticket.',
    },
    program: 'The program\'s name',
    programWhy: 'Such as tinker, for the assistant.',
    address: 'Which address',
    noAddress: 'This home has no address for that page.',
    makeTicket: 'Make it',
    forOne:
        'It pairs one device, once. Whoever has it can use it, so show it to nobody else.',
    until: (time) => 'Good until $time.',
    scan: 'Scan this with the app.',
    openLink:
        'Open this on the device: scan it with its camera, or copy the link and open it there.',
    giveTicket: 'Give this to the program.',
    copyLink: 'Copy the link',
    copyTicket: 'Copy the ticket',
    copied: 'Copied. It stays in the clipboard until something else is copied.',
    notCopied: 'The browser did not let this be copied.',
    codeFor: 'The code to scan',
    waitsForDevice: 'Waiting for the device…',
    paired: 'It is paired.',
    ticketGone:
        'It is no longer good: it was used, taken back, or ran out. Their devices say which.',
    another: 'Make another',
    done: 'Done',
    withdraw: 'Take it back',
    tickets: 'Waiting to be paired',
    withdrawThis: (what) => 'Take back the ticket: $what',
    agents: 'Agents',
    agentsWhy:
        'A program that talks in the home\'s chat as itself, for this person.',
    addAgent: 'Add an agent',
    agentName: 'Its name for the home',
    agentNameWhy:
        'Small letters a to z, digits and hyphens. It cannot be changed, nor given again.',
    renameThis: (what) => 'Change what people call $what',
    agentCalled: 'What people call it',
    pairThis: (what) => 'Pair the program of $what',
    removeThis: (what) => 'Remove $what',
    removeAgentSure: (what) => 'Remove $what?',
    removeAgentWhy: 'Its programs are unpaired. Its name is not given again.',
    rename: 'Change what people call them',
    removeSure: (who) => 'Remove $who from the home?',
    removeWhy:
        'Their devices are unpaired, and every service forgets them. Their name is never given again. This cannot be taken back.',
    removed: (who) => '$who is no longer in the home.',
    removePerson: 'Remove from the home',
    goneMeanwhile: 'This person was removed meanwhile.',
    services: 'Services',
    servicesWhy: 'What the home runs, and what it could.',
    serviceNames: const {
      'pub': 'Apps and mods',
      'library': 'Library',
      'drive': 'Files',
      'chat': 'Chat',
      'calendar': 'Calendar',
      'note': 'Notes',
      'tinker': 'Assistant',
      'builder': 'Builder',
      'previewer': 'Previews',
    },
    serviceWhy: const {
      'pub': 'Keeps the home\'s apps, each of their versions, and its mods.',
      'library': 'Books and comics, read on any device.',
      'drive': 'The home\'s folders, reached from anywhere.',
      'chat': 'The people of the home, talking to each other.',
      'calendar': 'What is on for the home\'s people, and who comes.',
      'note': 'Notes and lists of things to do, shared at home.',
      'tinker': 'Makes the changes an owner asks for.',
      'builder': 'Builds a changed app for the assistant.',
      'previewer': 'Shows a change before it is kept.',
    },
    serviceNext: const {
      'library': 'Say what is in it, and who reads it',
      'drive': 'Say which folders, and for whom',
    },
    lacks: const {
      Lacks.library: 'There is nothing in it yet that anyone may read.',
      Lacks.server:
          'Its own server does not answer yet. It is asked again by itself.',
      Lacks.admin:
          'Its own server was set up by someone else, and does not let it in.',
      Lacks.other: 'It needs something before it can be used.',
    },
    runs: 'Runs',
    notRunning: 'Does not run',
    notAdded: 'Not in the home',
    ownersOnly: 'For owners alone',
    addService: 'Add',
    addThis: (what) => 'Add $what',
    starting: 'Starting it. This may take a minute…',
    addedNow: 'It is for the owners until you give it to someone.',
    stopSure: (what) => 'Stop running $what?',
    stopWhy: 'Nobody reaches it any more. What it serves stays where it is.',
    waiting: 'Not done yet',
    making: 'The last change is on its way.',
    forgets: (service, who) => '$service has yet to forget $who',
    starts: (service) => '$service has yet to start',
    stops: (service) => '$service has yet to stop',
    owes: (service) =>
        '$service has something yet to do that this page does not know',
    stuck: 'Setup cannot go on:',
    unsure:
        'No answer came. It may have been done all the same: look here again before you try once more.',
    unsureTicket:
        'No answer came. If a ticket was made nobody has it: take it back under the devices, and make another.',
    unreachable: 'The home can\'t be reached right now.',
    trouble: 'That did not work.',
    troubles: const {
      'unavailable':
          'The part of the home that does this does not run now, or the home '
          'does not have it yet.',
      'denied':
          'The home does not let this page do that. Its person is no owner, or '
          'it was paired without it: pair it again as a setup page.',
      'not_owner': 'Only an owner can do this.',
      'no_person': 'This device is not paired for a person of this home.',
      'bad_name': 'The home does not take this name.',
      'not_found': 'It is not there any more.',
      'not_apart': 'That folder is shared or a library already.',
      'not_ready': 'The home is not ready for this yet. Nothing was changed.',
      'name_used':
          'This name is, or was, someone\'s or some program\'s. It is never '
          'given again: choose another.',
      'conflict': 'It was changed meanwhile. This is how it is now.',
      'no_change': 'It is so already.',
      'last_owner':
          'They are the last owner, and a home has one. Make someone else an '
          'owner first.',
      'minor_owner': 'An owner is an adult.',
      'minor_agent': 'No program can act for someone under age.',
      'gateway':
          'The home\'s gateway refused, or did not answer. Nothing was changed.',
      'storage':
          'What the home keeps could not be read or written. Nothing was '
          'changed.',
      'not_started': 'It could not start, and was not added:',
    },
    and: ', ',
  );

  static final zh = HouseholdStrings._(
    people: '家里的人',
    peopleWhy: '家里住着谁，各有哪些设备，各能用什么。',
    again: '重新载入',
    tryAgain: '再试一次',
    back: '返回',
    cancel: '取消',
    save: '保存',
    add: '添加',
    remove: '移除',
    owner: '主人',
    adult: '成年人',
    minor: '未成年人',
    devices: (n) => '设备：$n',
    noDevice: '还没有设备',
    open: (who) => '查看$who',
    addPerson: '添加一个人',
    name: '在家里用的名字',
    nameWhy: '小写字母 a 到 z、数字和连字符。定了就一直是这个人的：不能改，以后也不能给别人用。',
    nameWrong: '只能用 a 到 z、0 到 9 和 -，不能以 - 开头，最多 64 个。',
    nameTaken: '家里已经有人用这个名字。',
    called: '大家怎么叫',
    calledWhy: '用什么文字都行。不填就显示名字。',
    calledWrong: '最多 64 个字，写在一行里。',
    calledNot: '人已经添加了，但称呼没有存上，请在这里再试。',
    which: '这个人是',
    whichWhy: const {
      Standing.minor: '只看得到适合的东西，也没有程序能替这个人做事。',
      Standing.adult: '能用主人给的东西。',
      Standing.owner: '能用家里运行的一切，也能像你一样在这里做决定。',
    },
    isMinor: '未成年',
    isMinorWhy: '只看得到适合的东西，也没有程序能替这个人做事。',
    ownerIsAdult: '主人一定是成年人。请先取消主人的身份。',
    agentsFirst: '这个人有自己的助手，而未成年人不能有。请先移除助手。',
    minorSure: (who) => '把$who设为未成年？',
    minorWhy: '替这个人做事的程序都会解除配对。',
    grownSure: (who) => '把$who设为成年人？',
    grownWhy: '不再只看得到适合未成年人的东西，也可以有程序替这个人做事。',
    yes: '是',
    isOwner: '家里的主人',
    isOwnerWhy: '能用家里运行的一切，也能像你一样在这里做决定。',
    adultFirst: '只有成年人能当主人。',
    ownerSure: (who) => '让$who当主人？',
    ownerWhy: '这个人可以改这里的一切，也可以移除别的主人。',
    notOwnerSure: (who) => '不再让$who当主人？',
    notOwnerWhy: '只保留单独给过的东西。如果就是你自己，这一页就不再为你工作。',
    mayUse: '能用',
    usesAll: '主人能用家里运行的一切。',
    keeps: (what) => '不当主人之后还能用：$what。',
    nothingToGive: '家里还没有运行可以给人用的服务。',
    notRunByHome: '家里现在没有运行它。',
    takeSure: (what, who) => '不再让$who用$what？',
    takeWhy: '它会忘掉这个人。以后再给，原来替这个人保存的东西可能已经没有了。',
    takeBack: '收回',
    devicesOf: '设备',
    devicesWhy: '配对之后，设备会出现在这里。',
    roles: const {
      Role.app: '应用',
      Role.setup: '设置页',
      Role.page: '日常页',
      Role.preview: '查看改动的页面',
      Role.agent: '程序',
      Role.other: '这一页不认识的设备',
    },
    thisBrowser: '就是这个浏览器',
    notPaired: '它什么都用不了：家里没有把它当作这种设备。请解除配对，再重新配对。',
    unpair: '解除配对',
    unpairThis: (what) => '解除配对：$what',
    unpairSure: (what) => '解除$what的配对？',
    unpairWhy: '它再也连不上家里，除非重新配对。',
    unpairMeWhy: '这就是你正在用的浏览器。要再回到这里，需要另一位主人给你新的链接。',
    pair: '配对一台设备',
    pairFor: (who) => '给$who配对一台设备',
    pairAs: '这是什么？',
    pairWhy: const {
      Role.app: '在手机或电脑上，扫一个码。',
      Role.page: '在浏览器里，打开一个链接。',
      Role.setup: '在另一个浏览器里打开这一页，用一个链接。',
      Role.agent: '像助手那样替这个人做事，给它一张票。',
    },
    program: '程序的名字',
    programWhy: '例如助手是 tinker。',
    address: '用哪个地址',
    noAddress: '这个家没有这一页的地址。',
    makeTicket: '生成',
    forOne: '只能配对一台设备，用一次。谁拿到都能用，所以不要给别人看。',
    until: (time) => '有效到 $time。',
    scan: '用应用扫这个码。',
    openLink: '在那台设备上打开：用相机扫码，或把链接复制过去打开。',
    giveTicket: '把它交给那个程序。',
    copyLink: '复制链接',
    copyTicket: '复制这张票',
    copied: '已复制。在复制别的内容之前，它会一直留在剪贴板里。',
    notCopied: '浏览器不让复制。',
    codeFor: '要扫的码',
    waitsForDevice: '正在等那台设备…',
    paired: '已经配对。',
    ticketGone: '它已经失效：用过了、被收回了，或者过期了。看看这个人的设备就知道。',
    another: '再生成一个',
    done: '完成',
    withdraw: '收回',
    tickets: '等待配对',
    withdrawThis: (what) => '收回这张票：$what',
    agents: '助手',
    agentsWhy: '替这个人在家里的聊天中以自己的名义说话的程序。',
    addAgent: '添加助手',
    agentName: '它在家里用的名字',
    agentNameWhy: '小写字母 a 到 z、数字和连字符。不能改，也不会再给别人用。',
    renameThis: (what) => '更改$what的称呼',
    agentCalled: '大家怎么叫它',
    pairThis: (what) => '配对$what的程序',
    removeThis: (what) => '移除$what',
    removeAgentSure: (what) => '移除$what？',
    removeAgentWhy: '它的程序会解除配对，名字也不再给别人用。',
    rename: '更改称呼',
    removeSure: (who) => '把$who从家里移除？',
    removeWhy: '这个人的设备会解除配对，每项服务都会忘掉这个人，名字也永远不再给别人用。做了就不能恢复。',
    removed: (who) => '$who已不在家里。',
    removePerson: '从家里移除',
    goneMeanwhile: '这个人刚被移除了。',
    services: '服务',
    servicesWhy: '家里运行着什么，还能运行什么。',
    serviceNames: const {
      'pub': '应用和模组',
      'library': '书库',
      'drive': '文件',
      'chat': '聊天',
      'calendar': '日历',
      'note': '笔记',
      'tinker': '助手',
      'builder': '构建',
      'previewer': '预览',
    },
    serviceWhy: const {
      'pub': '保存家里的应用、它们的每个版本，还有模组。',
      'library': '书和漫画，在哪台设备上都能看。',
      'drive': '家里的文件夹，在哪里都能打开。',
      'chat': '家里的人互相说话。',
      'calendar': '家里有什么安排，谁会来。',
      'note': '笔记和待办清单，可以和家里人共用。',
      'tinker': '按主人说的做改动。',
      'builder': '替助手把改过的应用构建出来。',
      'previewer': '保留改动之前，先看看样子。',
    },
    serviceNext: const {'library': '决定里面放什么书、谁能看', 'drive': '决定共享哪些文件夹、给谁用'},
    lacks: const {
      Lacks.library: '里面还没有谁能看的书。',
      Lacks.server: '它自己的服务器还没有应答，这里会自动再问。',
      Lacks.admin: '它自己的服务器是别人设好的，不让它进去。',
      Lacks.other: '还缺一样东西，暂时用不了。',
    },
    runs: '运行中',
    notRunning: '没有运行',
    notAdded: '家里没有',
    ownersOnly: '只给主人用',
    addService: '添加',
    addThis: (what) => '添加$what',
    starting: '正在启动，可能要一分钟…',
    addedNow: '在你给别人之前，只有主人能用。',
    stopSure: (what) => '不再运行$what？',
    stopWhy: '谁都用不了它。它用到的文件留在原处。',
    waiting: '还没有完成',
    making: '刚才的改动正在进行。',
    forgets: (service, who) => '$service还没有忘掉$who',
    starts: (service) => '$service还没有启动',
    stops: (service) => '$service还没有停下',
    owes: (service) => '$service还有一件这一页不认识的事没有做完',
    stuck: '设置服务现在走不下去：',
    unsure: '没有收到回应，但可能已经做成了。再试之前，请先看看这里。',
    unsureTicket: '没有收到回应。如果票已经生成，也没有人拿到：请在设备下面把它收回，再生成一张。',
    unreachable: '现在连不上家里。',
    trouble: '没有做成。',
    troubles: const {
      'unavailable': '家里负责这件事的部分现在没有运行，或者还没有装上。',
      'denied': '家里不让这一页做这件事：这个人不是主人，或者配对时没有包括它。可以把它重新配对为设置页。',
      'not_owner': '只有主人能做这件事。',
      'no_person': '这台设备还没有配对给家里的某个人。',
      'bad_name': '这个名字用不了。',
      'not_found': '它已经不在了。',
      'not_apart': '那个文件夹已经共享了，或者已经是书库。',
      'not_ready': '家里还没准备好。什么都没有改。',
      'name_used': '这个名字现在或以前有人或程序用过，不会再给别人。请换一个。',
      'conflict': '刚刚有过改动，下面是现在的样子。',
      'no_change': '已经是这样了。',
      'last_owner': '这是最后一位主人，而家里不能没有主人。请先让别人当主人。',
      'minor_owner': '主人一定是成年人。',
      'minor_agent': '没有程序能替未成年人做事。',
      'gateway': '家里的网关拒绝了，或者没有回应。什么都没有改。',
      'storage': '家里保存的东西读不出来或写不进去。什么都没有改。',
      'not_started': '它启动不了，所以没有添加：',
    },
    and: '、',
  );
}
