// Beside the days: a month to go by, what waits for an answer, and which
// calendars there are.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'calendars.dart';
import 'coming.dart';
import 'day.dart';
import 'month_grid.dart';
import 'parts.dart';
import 'sharing.dart';
import 'strings.dart';

class Side extends StatelessWidget {
  const Side({
    super.key,
    required this.calendars,
    required this.coming,
    required this.who,
    required this.day,
    required this.shown,
    required this.onDay,
    required this.onOpen,
  });

  final Calendars calendars;
  final Coming coming;
  final Who who;
  final Day day;

  /// From which day to which is shown; none where that is the month.
  final (Day, Day)? shown;
  final ValueChanged<Day> onDay;
  final ValueChanged<TimeView> onOpen;

  Future<void> _try(BuildContext context, Future<void> Function() what) async {
    try {
      await what();
    } on BackendError catch (e) {
      if (context.mounted) tellTrouble(context, e);
    }
  }

  Future<void> _make(BuildContext context) async {
    final words = CalendarStrings.of(context);
    final name = await askText(
      context,
      title: words.newCalendar,
      yes: words.add,
    );
    if (name == null || !context.mounted) return;
    await _try(context, () => calendars.make(name, id: newId()));
  }

  Future<void> _lookAt(BuildContext context) async {
    final words = CalendarStrings.of(context);
    final dots = await pickPeople(
      context,
      who: who,
      names: calendars.names,
      title: words.lookAt,
      without: {
        ?calendars.names.me?.id,
        for (final c in calendars.beside) c.owner,
        // Shared with the one here: it is there already.
        for (final c in calendars.mine)
          if (c.isOwn) c.owner,
      },
    );
    for (final dot in dots ?? const <Dot>[]) {
      if (!context.mounted) return;
      if (!calendars.lookAt(dot.id, true)) {
        return tell(context, words.tooManyLooked);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final me = calendars.names.me?.id;
    final mine = [
      for (final c in calendars.mine)
        if (c.owner == me) c,
    ];
    final others = [
      for (final c in calendars.mine)
        if (c.owner != me) c,
    ];
    Widget head(String text, {Widget? action}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 0),
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  text,
                  style: small(context).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
    final asked = coming.unanswered;
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: MonthGrid(
              chosen: day,
              today: calendars.today,
              shown: shown,
              onChosen: onDay,
            ),
          ),
          if (asked.isNotEmpty) ...[
            head('${words.unanswered}  ${asked.length}'),
            for (final time in asked.take(10))
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                title: Text(
                  titleOf(words, time),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${words.when(time, calendars.today)}\n'
                  '${calendars.names.of(time.brief!.organiser)}',
                  style: small(context),
                ),
                onTap: () => onOpen(time),
              ),
          ],
          head(
            words.mine,
            action: IconButton(
              tooltip: words.newCalendar,
              icon: const Icon(Icons.add, size: 18),
              onPressed: () => _make(context),
            ),
          ),
          for (final c in mine) _line(context, words, c),
          if (others.isNotEmpty) ...[
            head(words.others),
            for (final c in others) _line(context, words, c),
          ],
          head(
            words.colleagues,
            action: IconButton(
              tooltip: words.lookAt,
              icon: const Icon(Icons.add, size: 18),
              onPressed: () => _lookAt(context),
            ),
          ),
          for (final c in calendars.beside)
            _line(context, words, c, beside: true),
        ],
      ),
    );
  }

  Widget _line(
    BuildContext context,
    CalendarStrings words,
    CalendarView c, {
    bool beside = false,
  }) {
    final wab = WabColors.of(context);
    final on = calendars.shows(c.id);
    final name = calendars.nameOf(c);
    final hue = hueOf(calendars, c.id);
    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: Semantics(
              checked: on,
              child: InkWell(
                onTap: () => calendars.show(c.id, !on),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 9, 4, 9),
                  child: Row(
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: on ? hue : null,
                          border: Border.all(color: hue, width: 1.5),
                        ),
                        child: on
                            ? Icon(
                                Icons.check,
                                size: 13,
                                color: wab.backgroundColor,
                              )
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        PopupMenuButton<VoidCallback>(
          tooltip: words.optionsOf(name),
          icon: Icon(Icons.more_horiz, size: 18, color: wab.mutedColor),
          onSelected: (what) => what(),
          itemBuilder: (_) => [
            if (c.level == Level.manage) ...[
              if (!c.isOwn)
                PopupMenuItem(
                  value: () => _rename(context, c),
                  child: Text(words.rename),
                ),
              PopupMenuItem(
                value: () => showSharing(
                  context,
                  calendars: calendars,
                  who: who,
                  calendar: c,
                ),
                child: Text(words.share),
              ),
            ],
            PopupMenuItem(
              value: () => _paint(context, c),
              child: Text(words.colour),
            ),
            if (beside)
              PopupMenuItem(
                value: () => calendars.lookAt(c.owner, false),
                child: Text(words.stopLooking),
              ),
            if (!c.isOwn && c.owner == calendars.names.me?.id)
              PopupMenuItem(
                value: () => _delete(context, c),
                child: Text(words.deleteCalendar),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _rename(BuildContext context, CalendarView c) async {
    final words = CalendarStrings.of(context);
    final name = await askText(
      context,
      title: words.rename,
      yes: words.save,
      text: c.name ?? '',
    );
    if (name == null || name == c.name || !context.mounted) return;
    await _try(context, () => calendars.rename(c.id, name, id: newId()));
  }

  Future<void> _delete(BuildContext context, CalendarView c) async {
    final words = CalendarStrings.of(context);
    final sure = await askSure(
      context,
      title: '${words.deleteCalendar}: ${calendars.nameOf(c)}',
      text: words.deleteCalendarAsk,
      no: words.cancel,
      yes: words.deleteCalendar,
    );
    if (!sure || !context.mounted) return;
    await _try(context, () => calendars.delete(c.id, id: newId()));
  }

  Future<void> _paint(BuildContext context, CalendarView c) async {
    final words = CalendarStrings.of(context);
    final colour = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${words.colour}: ${calendars.nameOf(c)}'),
        content: SizedBox(
          width: 280,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (n, hue) in hues.indexed)
                IconButton(
                  tooltip: words.colourName(n),
                  isSelected: n == calendars.colourOf(c.id),
                  onPressed: () => Navigator.pop(context, n),
                  icon: Swatch(hue, size: 28, full: false),
                  selectedIcon: Swatch(hue, size: 28),
                ),
            ],
          ),
        ),
      ),
    );
    if (colour != null) calendars.paint(c.id, colour);
  }
}
