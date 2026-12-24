import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

/// Every word the pages of chat show, in English and Chinese. One class, two
/// instances: a sentence missing from one is an error when it is compiled.
final class ChatStrings {
  const ChatStrings._({
    required this.chat,
    required this.newTalk,
    required this.search,
    required this.nobody,
    required this.nobodyHere,
    required this.moreByName,
    required this.none,
    required this.noneYet,
    required this.choose,
    required this.chooseOne,
    required this.notHere,
    required this.notHereWhy,
    required this.noSuchDot,
    required this.said,
    required this.saidWhy,
    required this.beginning,
    required this.newBelow,
    required this.fresh,
    required this.toEnd,
    required this.finding,
    required this.stop,
    required this.messageGone,
    required this.write,
    required this.send,
    required this.tooLong,
    required this.answering,
    required this.changing,
    required this.save,
    required this.cancel,
    required this.close,
    required this.sending,
    required this.notSent,
    required this.tryAgain,
    required this.goOn,
    required this.discard,
    required this.react,
    required this.reply,
    required this.edit,
    required this.copy,
    required this.takeBack,
    required this.takenBack,
    required this.edited,
    required this.earlier,
    required this.cannotShow,
    required this.more,
    required this.back,
    required this.about,
    required this.people,
    required this.keeper,
    required this.agentOf,
    required this.add,
    required this.remove,
    required this.leave,
    required this.leaveAsk,
    required this.stay,
    required this.talk,
    required this.makeGroup,
    required this.groupName,
    required this.you,
    required this.everyone,
    required this.unread,
    required this.draft,
    required this.whoReacted,
    required this.today,
    required this.yesterday,
    required this.date,
    required this.troubles,
    required this.unreachable,
    required this.trouble,
  });

  static ChatStrings of(BuildContext context) =>
      forLocale(Localizations.maybeLocaleOf(context));

  static ChatStrings forLocale(Locale? locale) =>
      locale?.languageCode == 'zh' ? zh : en;

  final String chat;
  final String newTalk;
  final String search;
  final String nobody;
  final String nobodyHere;

  /// Under a list that is cut, with no way to the rest but its search.
  final String moreByName;
  final String none;
  final String noneYet;
  final String choose;
  final String chooseOne;
  final String notHere;
  final String notHereWhy;
  final String noSuchDot;
  final String said;
  final String saidWhy;
  final String beginning;
  final String Function(int n) newBelow;
  final String fresh;
  final String toEnd;
  final String finding;
  final String stop;
  final String messageGone;
  final String Function(String to) write;
  final String send;
  final String tooLong;
  final String Function(String name) answering;
  final String changing;
  final String save;
  final String cancel;
  final String close;
  final String sending;
  final String notSent;
  final String tryAgain;
  final String goOn;
  final String discard;
  final String Function(String emoji) react;
  final String reply;
  final String edit;
  final String copy;
  final String takeBack;
  final String takenBack;
  final String edited;
  final String earlier;
  final String cannotShow;
  final String more;
  final String back;
  final String about;
  final String Function(int n) people;
  final String keeper;
  final String Function(String name) agentOf;
  final String add;
  final String Function(String name) remove;
  final String leave;
  final String leaveAsk;
  final String stay;
  final String talk;
  final String makeGroup;
  final String groupName;
  final String you;

  /// Whom `@` and this call.
  final String everyone;
  final String Function(int n) unread;
  final String draft;
  final String Function(List<String> names, int more) whoReacted;
  final String today;
  final String yesterday;
  final String Function(DateTime at, {required bool year}) date;

  /// What a refusal's code is in words.
  final Map<String, String> troubles;
  final String unreachable;
  final String trouble;

  /// Why something could not be done.
  String why(BackendError e) => e.offline || e.code == 'unavailable'
      ? unreachable
      : troubles[e.code] ?? trouble;

  static String clock(DateTime at) =>
      '${at.hour.toString().padLeft(2, '0')}:'
      '${at.minute.toString().padLeft(2, '0')}';

  /// The day [at] is of, seen from [now].
  String day(DateTime at, DateTime now) {
    final days = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
    return switch (days) {
      0 => today,
      1 => yesterday,
      _ => date(at, year: at.year != now.year),
    };
  }

  /// When [at] was, in as few letters as a list has room for.
  String when(DateTime at, DateTime now) {
    final day = this.day(at, now);
    return day == today ? clock(at) : day;
  }

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static final en = ChatStrings._(
    chat: 'Chat',
    newTalk: 'New conversation',
    search: 'Name',
    nobody: 'Nobody by that name.',
    nobodyHere: 'There is nobody else here yet.',
    moreByName: 'There are more. Write more of the name to find them.',
    none: 'No conversations yet',
    noneYet: 'Begin one with somebody here.',
    choose: 'Nothing open',
    chooseOne: 'Choose a conversation, or begin one.',
    notHere: 'Not here',
    notHereWhy: 'There is no such conversation, or you are not in it.',
    noSuchDot: 'There is nobody here that this leads to.',
    said: 'Nothing said yet',
    saidWhy: 'What you write goes to the people in this conversation.',
    beginning: 'This is where it begins.',
    newBelow: (n) => n == 1 ? '1 new message' : '$n new messages',
    fresh: 'New',
    toEnd: 'To the newest',
    finding: 'Looking for the message…',
    stop: 'Stop looking',
    messageGone: 'That message is not here any more.',
    write: (to) => to.isEmpty ? 'Write' : 'Write to $to',
    send: 'Send',
    tooLong: 'That is too long for one message.',
    answering: (name) => 'Answering $name',
    changing: 'Changing what you said',
    save: 'Save',
    cancel: 'Cancel',
    close: 'Close',
    sending: 'Sending…',
    notSent: 'Not sent.',
    tryAgain: 'Try again',
    goOn: 'Go on here',
    discard: 'Discard',
    react: (emoji) => 'React with $emoji',
    reply: 'Answer',
    edit: 'Change',
    copy: 'Copy',
    takeBack: 'Take back',
    takenBack: 'Took this message back.',
    edited: 'changed',
    earlier: 'an earlier message',
    cannotShow: '[something this version cannot show]',
    more: 'More',
    back: 'Back',
    about: 'Who is here',
    people: (n) => n == 1 ? '1 person' : '$n people',
    keeper: 'keeper',
    agentOf: (name) => name.isEmpty ? 'agent' : '$name\'s agent',
    add: 'Add people',
    remove: (name) => 'Take $name out',
    leave: 'Leave',
    leaveAsk:
        'You will not see this conversation any more, unless somebody '
        'adds you again.',
    stay: 'Stay',
    talk: 'Talk',
    makeGroup: 'Make a group',
    groupName: 'The group\'s name',
    you: 'You',
    everyone: 'everyone',
    unread: (n) => '$n unread',
    draft: 'Not sent: ',
    whoReacted: (names, more) =>
        [...names, if (more > 0) 'and $more more'].join(', '),
    today: 'Today',
    yesterday: 'Yesterday',
    date: (at, {required year}) =>
        '${_months[at.month - 1]} ${at.day}${year ? ', ${at.year}' : ''}',
    troubles: const {
      'not_member':
          'This device isn\'t paired for a person of this home. Ask '
          'whoever keeps the home to pair it for you.',
      'denied': 'This page\'s pairing does not include chat.',
      'too_many_streams':
          'Chat is open in too many places, and this one is '
          'the oldest.',
      'not_found': 'It is not there any more, or you are not in it.',
      'unreachable': 'You cannot be in one conversation with them.',
      'bad_content': 'Chat does not take a message like this one.',
      'recalled': 'It was taken back.',
      'too_many_edits': 'It was changed as often as a message may be.',
      'too_many_reactions': 'It has as many reactions as a message may have.',
      'too_many_members': 'That is too many for one conversation.',
      'not_keeper': 'Only the group\'s keeper takes others out.',
    },
    unreachable: 'Chat can\'t be reached right now.',
    trouble: 'That did not work.',
  );

  static final zh = ChatStrings._(
    chat: '聊天',
    newTalk: '新对话',
    search: '名字',
    nobody: '没有叫这个名字的人。',
    nobodyHere: '这里还没有别人。',
    moreByName: '还有别人没有列出来，多写几个字就能找到。',
    none: '还没有对话',
    noneYet: '找一个人开始吧。',
    choose: '没有打开的对话',
    chooseOne: '选一个对话，或者开始新的。',
    notHere: '不在这里',
    notHereWhy: '没有这个对话，或者你不在里面。',
    noSuchDot: '这里没有它指的这个人。',
    said: '还没有人说话',
    saidWhy: '你写的话，这个对话里的人都会看到。',
    beginning: '对话从这里开始。',
    newBelow: (n) => '$n 条新消息',
    fresh: '新消息',
    toEnd: '到最新一条',
    finding: '正在找那条消息…',
    stop: '不找了',
    messageGone: '那条消息已经不在了。',
    write: (to) => to.isEmpty ? '写点什么' : '写给 $to',
    send: '发送',
    tooLong: '太长了，一条消息放不下。',
    answering: (name) => '回复 $name',
    changing: '修改你说过的话',
    save: '保存',
    cancel: '取消',
    close: '关闭',
    sending: '发送中…',
    notSent: '没有发出去。',
    tryAgain: '再试一次',
    goOn: '在这里继续',
    discard: '丢弃',
    react: (emoji) => '用 $emoji 回应',
    reply: '回复',
    edit: '修改',
    copy: '复制',
    takeBack: '撤回',
    takenBack: '撤回了这条消息。',
    edited: '改过',
    earlier: '更早的一条消息',
    cannotShow: '［这个版本显示不了的内容］',
    more: '更多',
    back: '返回',
    about: '这里有谁',
    people: (n) => '$n 人',
    keeper: '群主',
    agentOf: (name) => name.isEmpty ? '助手' : '$name 的助手',
    add: '加人',
    remove: (name) => '把 $name 移出',
    leave: '离开',
    leaveAsk: '离开以后，你就看不到这个对话了，除非有人再加你进来。',
    stay: '留下',
    talk: '对话',
    makeGroup: '建群',
    groupName: '群的名字',
    you: '你',
    everyone: '所有人',
    unread: (n) => '$n 条未读',
    draft: '未发送：',
    whoReacted: (names, more) =>
        names.join('、') + (more > 0 ? '等 ${names.length + more} 人' : ''),
    today: '今天',
    yesterday: '昨天',
    date: (at, {required year}) =>
        '${year ? '${at.year}年' : ''}${at.month}月${at.day}日',
    troubles: const {
      'not_member': '这台设备还没有配对给家里的某个人。请管家的人为你配对。',
      'denied': '这一页的配对不包括聊天。',
      'too_many_streams': '聊天在太多地方打开了，这里是最早的一处。',
      'not_found': '它已经不在了，或者你不在里面。',
      'unreachable': '你不能和对方在同一个对话里。',
      'bad_content': '聊天不接受这样的消息。',
      'recalled': '它已经撤回了。',
      'too_many_edits': '这条消息不能再改了。',
      'too_many_reactions': '这条消息的回应已经满了。',
      'too_many_members': '一个对话里放不下这么多人。',
      'not_keeper': '只有群主能把别人移出去。',
    },
    unreachable: '现在连不上聊天。',
    trouble: '没有成功。',
  );
}
