import 'package:flutter/widgets.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'day.dart';
import 'when.dart';

/// Every word the calendar's pages show, in English and Chinese, side by side:
/// one cannot be there without the other.
final class CalendarStrings {
  const CalendarStrings._(this._zh);

  static const en = CalendarStrings._(false);
  static const zh = CalendarStrings._(true);

  static CalendarStrings of(BuildContext context) =>
      forLocale(Localizations.maybeLocaleOf(context));

  static CalendarStrings forLocale(Locale? locale) =>
      locale?.languageCode == 'zh' ? zh : en;

  final bool _zh;

  String _(String en, String zh) => _zh ? zh : en;

  // The page.

  String get calendar => _('Calendar', '日历');
  String get today => _('Today', '今天');
  String get earlier => _('Earlier', '往前');
  String get later => _('Later', '往后');
  String get byDay => _('Day', '日');
  String get byDays => _('3 days', '三日');
  String get byWeek => _('Week', '周');
  String get byMonth => _('Month', '月');
  String get byList => _('List', '列表');
  String get viewAs => _('Show by', '显示方式');
  String get allDay => _('All day', '全天');
  String get nothing => _('Nothing on', '没有日程');
  String get nothingWhy => _(
    'Nothing is on these days, on the calendars that are shown.',
    '显示的日历里，这些天没有日程。',
  );
  String more(int n) => _('$n more', '还有 $n 个');
  String get tryAgain => _('Try again', '再试一次');
  String get close => _('Close', '关闭');
  String get back => _('Back', '返回');
  String get cancel => _('Cancel', '取消');
  String get save => _('Save', '保存');
  String get calendars => _('Calendars', '日历列表');
  String get goOnAnyway => _('Go on', '继续');

  // Days and times.

  static const _enDays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _enMonths = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static const _zhDays = '一二三四五六日';

  /// 1 for Monday.
  String weekday(int n) => _(_enDays[n - 1], '星期${_zhDays[n - 1]}');
  String weekdayShort(int n) =>
      _(_enDays[n - 1].substring(0, 3), '周${_zhDays[n - 1]}');
  String weekLetter(int n) => _(_enDays[n - 1][0], _zhDays[n - 1]);

  String month(int year, int month) =>
      _('${_enMonths[month - 1]} $year', '$year年$month月');

  /// The year is said where it is not this one.
  String day(Day day, Day today) => day.year == today.year
      ? _(
          '${day.day} ${_enMonths[day.month - 1].substring(0, 3)}',
          '${day.month}月${day.day}日',
        )
      : _(
          '${day.day} ${_enMonths[day.month - 1].substring(0, 3)} ${day.year}',
          '${day.year}年${day.month}月${day.day}日',
        );

  String longDay(Day d, Day today) => _(
    '${weekdayShort(d.weekday)} ${day(d, today)}',
    '${day(d, today)} ${weekdayShort(d.weekday)}',
  );

  String days(Day first, Day last, Day today) => first == last
      ? longDay(first, today)
      : '${day(first, today)} – ${day(last, today)}';

  /// When something is, on the clocks here.
  String when(TimeView time, Day today) {
    if (time.days case (final first, final last)) {
      return first == last
          ? longDay(first, today)
          : '${longDay(first, today)} – ${longDay(last, today)}';
    }
    return whenWalls(Wall.of(time.start), Wall.of(time.end), today);
  }

  String whenWalls(Wall start, Wall end, Day today) => start.day == end.day
      ? '${longDay(start.day, today)}  ${clock(start.minute)} – ${clock(end.minute)}'
      : '${longDay(start.day, today)} ${clock(start.minute)} – '
            '${longDay(end.day, today)} ${clock(end.minute)}';

  /// Of something set in another time zone, as it was set.
  String whenOf(When when, Day today) => switch (when) {
    Timed(:final start, :final end) => whenWalls(start, end, today),
    Whole(:final first, :final last) =>
      first == last
          ? longDay(first, today)
          : '${longDay(first, today)} – ${longDay(last, today)}',
  };

  String inZone(String when, String zone) =>
      _('$when in $zone', '当地时间 $when（$zone）');
  String get zoneGuessed => _(
    'The time zone it was set in is not known here: it is shown as if it were '
        'set where you are.',
    '不认识它原来的时区，这里按你所在的时区显示。',
  );

  String length(int minutes) {
    final (d, h, m) = (
      minutes ~/ minutesOfDay,
      minutes % minutesOfDay ~/ 60,
      minutes % 60,
    );
    return [
      if (d > 0) _(d == 1 ? '1 day' : '$d days', '$d 天'),
      if (h > 0) _(h == 1 ? '1 hour' : '$h hours', '$h 小时'),
      if (m > 0) _('$m min', '$m 分钟'),
    ].join(' ');
  }

  // What is on.

  String get untitled => _('No title', '无主题');
  String get busy => _('Busy', '忙碌');
  String get private => _('Private', '私密');
  String get waitsForAnswer => _('not answered yet', '还没答复');
  String get declined => _('declined', '已拒绝');
  String get maybeComing => _('maybe', '待定');

  // One event.

  String get gone => _('It is not here', '找不到这个日程');
  String get goneWhy =>
      _('It was called off, or it is not shared with you.', '它已经取消，或者没有共享给你。');
  String get organiser => _('Organiser', '组织者');
  String get organiserLeft => _(
    'Whoever called it has left. It stands, and nobody can change it until '
        'someone takes it over.',
    '组织者已经离开。日程照旧，但在有人接手之前谁也不能改。',
  );
  String get onCalendar => _('Calendar', '日历');
  String get repeats => _('Repeats', '重复');
  String get place => _('Place', '地点');
  String get notes => _('Notes', '描述');
  String guests(int n) => _(n == 1 ? '1 guest' : '$n guests', '$n 位参与者');
  String answers({
    required int yes,
    required int no,
    required int maybe,
    required int none,
  }) => [
    if (yes > 0) _('$yes coming', '$yes 人接受'),
    if (maybe > 0) _('$maybe maybe', '$maybe 人待定'),
    if (no > 0) _('$no not coming', '$no 人拒绝'),
    if (none > 0) _('$none not answered', '$none 人未答复'),
  ].join(_(', ', '，'));
  String get willYou => _('Will you come?', '你参加吗？');
  String reply(Reply r) => switch (r) {
    Reply.yes => _('Yes', '接受'),
    Reply.no => _('No', '拒绝'),
    Reply.maybe => _('Maybe', '待定'),
  };
  String replied(Reply? r) => switch (r) {
    Reply.yes => _('Coming', '已接受'),
    Reply.no => _('Not coming', '已拒绝'),
    Reply.maybe => _('Maybe', '待定'),
    null => _('Not answered', '未答复'),
  };
  String get edit => _('Change', '编辑');
  String get copyOf => _('Make another like it', '复制日程');
  String get delete => _('Call off', '删除日程');
  String deleteAsk(int guests) => guests == 0
      ? _('It goes from the calendar.', '它会从日历里消失。')
      : _(
          'It goes from the calendars of everyone invited.',
          '它也会从所有参与者的日历里消失。',
        );
  String get keep => _('Keep it', '不删');
  String get you => _('you', '你');
  String get apartNote => _('This time was changed on its own.', '这一次单独改过。');

  String get whichTimes => _('It repeats. Which times?', '这是重复日程，改哪些？');
  String get whichDeleted =>
      _('It repeats. Which times are called off?', '这是重复日程，删哪些？');
  String get whichAnswered =>
      _('It repeats. For which times is your answer?', '这是重复日程，答复哪些？');
  String scope(Scope s) => switch (s) {
    Scope.one => _('This time only', '仅此日程'),
    Scope.from => _('This and all later ones', '此日程及后续日程'),
    Scope.all => _('All of them', '所有日程'),
  };

  // Making and changing one.

  String get newEvent => _('New event', '新建日程');
  String get changeEvent => _('Change the event', '编辑日程');
  String get title => _('Title', '主题');
  String get addTitle => _('What is it?', '添加主题');
  String get starts => _('Starts', '开始');
  String get ends => _('Ends', '结束');
  String get time => _('Time', '时间');
  String get date => _('Date', '日期');
  String get zone => _('Time zone', '时区');
  String get zoneHere => _('where you are', '你所在地');
  String get otherZone => _('Another, by its name', '其他时区，填它的名字');
  String get zoneHint => 'Europe/Berlin';
  String get invite => _('Invite', '添加参与者');
  String get inviteHint => _('Search by name', '按名字搜索');
  String uninvite(String name) => _('Do not invite $name', '不邀请 $name');
  String get addPlace => _('Where is it?', '添加地点');
  String get addNotes => _('Anything to know beforehand', '添加描述');
  String get reminder => _('Remind', '提醒');
  String get addReminder => _('Another reminder', '再加一个提醒');
  String get noReminder => _('No reminder', '不提醒');
  String get dropReminder => _('Take this reminder away', '去掉这个提醒');
  String before(int minutes) => minutes == 0
      ? _('When it begins', '开始时')
      : _('${length(minutes)} before', '提前 ${length(minutes)}');

  /// Of whole days, which begin at midnight.
  String beforeDay(int minutes) {
    final days = (minutes / minutesOfDay).ceil();
    final at = clock(days * minutesOfDay - minutes);
    return switch (days) {
      0 => _('On the day at 00:00', '当天 00:00'),
      1 => _('The day before at $at', '前一天 $at'),
      _ => _('$days days before at $at', '提前 $days 天 $at'),
    };
  }

  String get takesTime => _('Shows you as busy', '显示为忙碌');
  String get takesTimeWhy => _(
    'Off for what takes up nobody’s time, such as a birthday.',
    '不占时间的事可以关掉，例如生日。',
  );
  String get isPrivate => _('Private', '私密日程');
  String get isPrivateWhy => _(
    'Who may only read this calendar sees that you are busy, and not with '
        'what. Those invited see it all.',
    '只能查看这个日历的人看到你在忙，看不到内容。参与者看得到全部。',
  );
  String get endsBefore => _('It ends before it begins.', '结束时间早于开始时间。');
  String get noTime => _('That is no time: 18:30', '时间写成 18:30 这样');
  String get noZone => _('No such time zone.', '没有这个时区。');
  String get changedSince => _(
    'Someone changed it while you did. What you changed is kept: save again '
        'to put it on top of theirs.',
    '你编辑的时候别人也改了它。你改的还在，再保存一次就会合到新的上面。',
  );
  String get loseIt => _('Leave without saving?', '不保存就离开？');
  String get loseItWhy => _('What you wrote here is lost.', '这里写的都会丢掉。');
  String get leave => _('Leave', '离开');
  String get stay => _('Stay', '留下');

  // How it repeats.

  String get never => _('Does not repeat', '不重复');
  String get custom => _('In another way…', '自定义…');
  String get every => _('Every', '每');
  String unit(Every e, int n) => switch (e) {
    Every.day => _(n == 1 ? 'day' : 'days', '天'),
    Every.week => _(n == 1 ? 'week' : 'weeks', '周'),
    Every.month => _(n == 1 ? 'month' : 'months', '个月'),
    Every.year => _(n == 1 ? 'year' : 'years', '年'),
  };
  String monthOn(MonthOn on, Day first) => switch (on) {
    MonthOn.date => _('On day ${first.day}', '在 ${first.day} 日'),
    MonthOn.lastDay => _('On the last day', '在最后一天'),
    MonthOn.weekday => _(
      'On the ${_nth(first)} ${weekday(first.weekday)}',
      '在第 ${(first.day - 1) ~/ 7 + 1} 个${weekday(first.weekday)}',
    ),
    MonthOn.lastWeekday => _(
      'On the last ${weekday(first.weekday)}',
      '在最后一个${weekday(first.weekday)}',
    ),
  };
  static String _nth(Day day) =>
      const ['first', 'second', 'third', 'fourth', 'fifth'][(day.day - 1) ~/ 7];
  String get goesOn => _('Until', '结束于');
  String get forEver => _('It goes on', '一直重复');
  String get untilDate => _('A date', '某一天');
  String get untilCount => _('So many times', '重复次数');
  String get times => _('times', '次');
  String get workdays => _('Every weekday', '每个工作日');

  /// How it repeats, in a sentence.
  String repeat(Repeat r, Day first, Day today) {
    final n = r.interval;
    final all = listOfWorkdays(r) && n == 1;
    final how = switch (r.every) {
      _ when all => workdays,
      Every.day => _(
        n == 1 ? 'Every day' : 'Every $n days',
        n == 1 ? '每天' : '每 $n 天',
      ),
      Every.week => _(
        '${n == 1 ? 'Every week' : 'Every $n weeks'} on '
            '${[for (final d in r.weekdays) weekdayShort(d)].join(', ')}',
        '${n == 1 ? '每周' : '每 $n 周的周'}'
            '${[for (final d in r.weekdays) weekLetter(d)].join('、')}',
      ),
      Every.month => _(
        '${n == 1 ? 'Every month' : 'Every $n months'}, '
            '${monthOn(r.monthOn, first).toLowerCase().replaceFirst(weekday(first.weekday).toLowerCase(), weekday(first.weekday))}',
        '${n == 1 ? '每月' : '每 $n 个月'}'
            '${monthOn(r.monthOn, first).replaceFirst('在', n == 1 ? '' : '的')}',
      ),
      Every.year => _(
        '${n == 1 ? 'Every year' : 'Every $n years'} on ${first.day} ${_enMonths[first.month - 1]}',
        '${n == 1 ? '每年' : '每 $n 年的 '}${first.month}月${first.day}日',
      ),
    };
    final until = switch (r) {
      Repeat(:final count?) => _(', $count times', '，共 $count 次'),
      Repeat(:final last?) => _(
        ', until ${day(last, today)}',
        '，到 ${day(last, today)}为止',
      ),
      _ => '',
    };
    return '$how$until';
  }

  static bool listOfWorkdays(Repeat r) =>
      r.every == Every.week && r.weekdays.join() == '12345';

  // When everyone can.

  String get whenFree => _('When they are free', '参与者忙闲');
  String get isFree => _('free', '有空');
  String get isBusy => _('busy then', '那时在忙');
  String get mayBeBusy => _('may be busy then', '那时可能在忙');
  String get notShown => _('does not show their calendar', '看不到忙闲');
  String get findFree => _('Next time everyone is free', '找下一个都有空的时间');
  String get noneFree => _(
    'No such time from 9 to 18 on the weekdays of the next two weeks.',
    '两周内的工作日 9 点到 18 点，没有大家都有空的时间。',
  );

  // The calendars.

  String get mine => _('Yours', '我的日历');
  String get others => _('Shared with you', '共享给我的');
  String get colleagues => _('Others', '看别人的');
  String get newCalendar => _('New calendar', '新建日历');
  String get lookAt => _('Look at someone’s calendar', '看某人的日历');
  String get stopLooking => _('No longer show here', '不再显示');
  String get calendarName => _('Name', '名字');
  String get rename => _('Name', '改名');
  String get colour => _('Colour', '颜色');
  String colourName(int n) => _(
    const [
      'Indigo',
      'Moss',
      'Clay',
      'Maple',
      'Bamboo',
      'Rust',
      'Tea',
      'Stone',
    ][n],
    const ['靛', '苔', '赭', '枫', '竹', '锈', '茶', '石'][n],
  );
  String get share => _('Share', '共享设置');
  String optionsOf(String name) => _('Options for $name', '$name 的选项');
  String get everyone => _('Everyone', '所有人');
  String get addSomeone => _('Share with someone', '共享给某人');
  String level(Level? l) => switch (l) {
    null => _('Nothing', '不可见'),
    Level.busy => _('Sees when it is busy', '只看忙闲'),
    Level.read => _('Sees what is on it', '查看内容'),
    Level.write => _('Changes what is on it', '编辑日程'),
    Level.manage => _('Manages it', '管理日历'),
  };
  String get isOwner => _('Its owner', '所有者');
  String get deleteCalendar => _('Delete the calendar', '删除日历');
  String get deleteCalendarAsk => _(
    'All that is on it goes with it, for everyone it is shared with and '
        'everyone invited. This cannot be undone.',
    '上面的日程会一起删掉，共享的人和参与者也都看不到了。无法撤回。',
  );
  String get tooManyLooked =>
      _('You look at as many as can be shown.', '已经看到上限了，先去掉几个。');

  // Telling.

  String get unanswered => _('Waiting for your answer', '等你答复');
  String get nothingToAnswer =>
      _('Nothing waits for your answer.', '没有等你答复的邀请。');
  String invites(String by) => _('$by invites you', '$by 邀请你参加');
  String get dismiss => _('All right', '知道了');
  String get open => _('Open', '查看');

  /// How long until it begins.
  String startsIn(TimeView time, DateTime now, Day today) {
    final left = (time.start.difference(now).inSeconds / 60).ceil();
    final at = time.days == null
        ? clock(Wall.of(time.start).minute)
        : longDay(time.days!.$1, today);
    if (left <= 0) return _('Now, $at', '现在开始，$at');
    if (time.days != null || left > 12 * 60) return when(time, today);
    return _('In ${length(left)}, at $at', '${length(left)}后，$at');
  }

  // Choosing people.

  String get search => _('Search by name', '按名字搜索');
  String get nobody => _('Nobody by that name.', '没有叫这个名字的人。');
  String get nobodyHere => _('There is nobody else.', '这里还没有别人。');
  String get moreByName => _('There are more: search by name.', '人很多，按名字搜索。');
  String get add => _('Add', '添加');

  // What went wrong.

  String why(BackendError e) {
    if (e.offline) return _('The calendars cannot be reached now.', '现在连不上日历。');
    return switch (e.code) {
      'not_member' => _(
        'This device is not paired with anyone here yet.',
        '这台设备还没有配对给这里的某个人。',
      ),
      'denied' => _(
        'This page is not allowed to use calendars.',
        '这一页没有使用日历的权限。',
      ),
      'too_many_streams' => _(
        'The calendars are open in too many places, and this is the earliest.',
        '日历在太多地方打开了，这里是最早的一处。',
      ),
      'not_found' => _('It is not there any more.', '它已经不在了。'),
      'not_allowed' => _('You may not do that here.', '你没有这样做的权限。'),
      'unreachable' => _(
        'Someone among them cannot be invited by you.',
        '里面有你不能邀请的人。',
      ),
      'too_many_guests' => _('Too many are invited.', '邀请的人太多了。'),
      'bad_time' => _('That time does not go.', '这个时间不行。'),
      'bad_content' => _('The calendars do not take that.', '日历不接受这样的内容。'),
      'changed' => _(
        'It was changed meanwhile. Look at it again.',
        '它刚被改过，请再看一眼。',
      ),
      _ => _('That did not work.', '没有成功。'),
    };
  }
}
