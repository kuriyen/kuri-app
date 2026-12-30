import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

/// Every word the notes' pages show, in English and Chinese, side by side:
/// one cannot be there without the other.
final class NoteStrings {
  const NoteStrings._(this._zh);

  static const en = NoteStrings._(false);
  static const zh = NoteStrings._(true);

  static NoteStrings of(BuildContext context) =>
      forLocale(Localizations.maybeLocaleOf(context));

  static NoteStrings forLocale(Locale? locale) =>
      locale?.languageCode == 'zh' ? zh : en;

  final bool _zh;

  String _(String en, String zh) => _zh ? zh : en;

  // The list of them.

  String get notes => _('Notes', '笔记');
  String get newNote => _('New note', '新笔记');
  String get newList => _('New list', '新清单');
  String get nothing => _('No notes yet', '还没有笔记');
  String get nothingWhy => _(
    'Write something down, or make a list of things to do. Only you see it '
        'until you share it with someone at home.',
    '记点什么，或者列一张待办清单。共享给家里人之前，只有你看得到。',
  );
  String get choose => _('Choose a note', '选一篇笔记');
  String get chooseWhy => _('What it says is shown here.', '它的内容会显示在这里。');
  String get untitled => _('Untitled', '无标题');
  String doneOf(int done, int items) =>
      _('$done of $items done', '完成 $done/$items');
  String get allDone => _('All done', '都做完了');
  String get empty => _('Empty', '空的');

  /// Between things that are told one after another.
  String get comma => _(', ', '、');
  String get more => _('More notes', '更多笔记');
  String get tryAgain => _('Try again', '再试一次');
  String get close => _('Close', '关闭');
  String get cancel => _('Cancel', '取消');
  String get options => _('More', '更多');

  static const _enMonths = [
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

  /// When something was, seen from [now]: the time today, else the date.
  String when(DateTime at, DateTime now) {
    String two(int n) => '$n'.padLeft(2, '0');
    if ((at.year, at.month, at.day) == (now.year, now.month, now.day)) {
      return '${two(at.hour)}:${two(at.minute)}';
    }
    final day = _(
      '${at.day} ${_enMonths[at.month - 1]}',
      '${at.month}月${at.day}日',
    );
    if (at.year == now.year) return day;
    return _('$day ${at.year}', '${at.year}年$day');
  }

  // One note.

  String get title => _('Title', '标题');
  String get text => _('Write here', '写点什么');
  String get saving => _('Saving…', '正在保存…');
  String get notSaved => _('Not saved', '还没有保存');
  String changedBy(String who, String when) =>
      _('Changed by $who, $when', '$who 改于 $when');
  String changedByMe(String when) => _('Changed by you, $when', '你改于 $when');
  String get onlyMine => _('Only you see it', '只有你看得到');
  String sharedWith(List<String> names) =>
      _('Shared with ${names.join(comma)}', '共享给${names.join(comma)}');
  String sharedBy(String owner) => _('$owner’s', '$owner 的笔记');
  String get ownerLeft => _(
    'Whoever made it is not of this home any more. It stays with those who '
        'have it, and nobody can share or delete it.',
    '写它的人已经不在这个家里了。有它的人可以接着用，但没有人能再共享或删除它。',
  );
  String get gone => _('This note is not there any more', '这篇笔记已经不在了');
  String get goneWhy =>
      _('It was deleted, or is not shared with you.', '它被删掉了，或者没有共享给你。');
  String get goneWords => _(
    'What you wrote in it is not saved anywhere else:',
    '你写在里面的这些，别处都没有保存：',
  );
  String get makeNote => _('Make a note of it', '存成新笔记');
  String get letGo => _('Let it go', '不要了');
  String get other => _(
    'This page is too old for this note. Load it again.',
    '这一页太旧，看不了这篇笔记。请重新载入。',
  );
  String openAt(String where) => _('Open $where', '打开 $where');

  // Two who write at once.

  String get parted => _(
    'This was changed elsewhere while you were writing. Which is to stay?',
    '你写的时候，它在别处被改了。留哪一个？',
  );
  String get nowSays => _('Now it says', '现在写的是');
  String get nowEmpty => _('Now it is empty', '现在是空的');
  String get keepMine => _('Keep mine', '留我写的');
  String get takeTheirs => _('Take theirs', '用别处改的');
  String get orphan => _(
    'Someone took this off the list while you were writing in it.',
    '你写的时候，有人把这一项删掉了。',
  );
  String get putBack => _('Put it back', '放回去');

  // Things to do.

  String get addItem => _('Add something to do', '加一项');
  String get item => _('Something to do', '待办事项');
  String get tickOff => _('Done', '完成');
  String get done => _('Done', '已完成');
  String doneBy(String who, String when) => '$who, $when';
  String get you => _('You', '你');
  String get moveUp => _('Move up', '上移');
  String get moveDown => _('Move down', '下移');
  String get drag => _('Drag to move', '拖动排序');
  String get remove => _('Remove', '删除');
  String optionsOf(String item) =>
      item.isEmpty ? options : _('Options for $item', '$item 的选项');
  String get removeDone => _('Remove what is done', '删除已完成的');
  String get removeDoneAsk => _('Remove what is done?', '删除已完成的？');
  String removeDoneWhy(int n) => _(
    n == 1
        ? 'It goes from the list for everyone who has it.'
        : '$n items go from the list for everyone who has it.',
    '有这张清单的人都看不到这 $n 项了。',
  );
  String get removed => _('Removed', '已删除');
  String get undo => _('Undo', '撤销');

  // Who has it.

  String get share => _('Share', '共享');
  String get whoHasIt => _('Who has it', '谁有它');
  String get shareWhy => _(
    'Whoever has it can read and change it. Only you can share or delete it.',
    '有它的人都能看、能改。只有你能共享和删除它。',
  );
  String get owner => _('Made it', '写它的人');
  String get isAgent => _('Agent', '智能体');
  String agentOf(String who) =>
      who.isEmpty ? isAgent : _('$who’s agent', '$who 的智能体');
  String get nobodyHere => _('There is nobody to share it with.', '没有可以共享的人。');
  String notWith(String who) =>
      _('This note cannot be shared with $who.', '这篇笔记不能共享给 $who。');
  String get leave => _('Leave this note', '退出这篇笔记');
  String get leaveAsk => _('Leave this note?', '退出这篇笔记？');
  String get leaveWhy => _(
    'You will not see it any more, until its owner shares it with you again.',
    '你将看不到它，除非写它的人再共享给你。',
  );
  String get leaveYes => _('Leave', '退出');
  String get delete => _('Delete', '删除');
  String get deleteAsk => _('Delete this note?', '删除这篇笔记？');
  String get deleteWhy => _('This cannot be undone.', '无法撤回。');
  String get deleteSharedWhy => _(
    'It goes for everyone it is shared with, too. This cannot be undone.',
    '共享的人也都看不到了。无法撤回。',
  );

  // What went wrong.

  String get kept => _(
    'The notes cannot be reached now. What you changed is sent once they can.',
    '现在连不上笔记。你改的内容会在连上后送出。',
  );

  String why(BackendError e) {
    if (e.offline) return _('The notes cannot be reached now.', '现在连不上笔记。');
    return switch (e.code) {
      'not_member' => _(
        'This device is not paired with anyone here yet.',
        '这台设备还没有配对给这里的某个人。',
      ),
      'denied' => _('This page is not allowed to use notes.', '这一页没有使用笔记的权限。'),
      'too_many_streams' => _(
        'The notes are open in too many places, and this is the earliest.',
        '笔记在太多地方打开了，这里是最早的一处。',
      ),
      'not_found' => _('It is not there any more.', '它已经不在了。'),
      'not_allowed' => _('You may not do that here.', '你没有这样做的权限。'),
      'unreachable' => _(
        'This note cannot be shared with them.',
        '这篇笔记不能共享给对方。',
      ),
      'too_much' => _('That is more than there may be.', '太多了，放不下。'),
      'bad_content' => _('Notes do not take that.', '笔记不接受这样的内容。'),
      'changed' => _(
        'It was changed meanwhile. Look at it again.',
        '它刚被改过，请再看一眼。',
      ),
      _ => _('That did not work.', '没有成功。'),
    };
  }
}
