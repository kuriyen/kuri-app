// With whom a calendar is shared.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'calendars.dart';
import 'parts.dart';
import 'strings.dart';

Future<void> showSharing(
  BuildContext context, {
  required Calendars calendars,
  required Who who,
  required CalendarView calendar,
}) => showDialog<void>(
  context: context,
  builder: (_) => _Sharing(calendars: calendars, who: who, calendar: calendar),
);

class _Sharing extends StatefulWidget {
  const _Sharing({
    required this.calendars,
    required this.who,
    required this.calendar,
  });

  final Calendars calendars;
  final Who who;
  final CalendarView calendar;

  @override
  State<_Sharing> createState() => _SharingState();
}

class _SharingState extends State<_Sharing> {
  Calendars get _calendars => widget.calendars;
  CalendarView? _now;
  BackendError? _trouble;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    setState(() => _trouble = null);
    try {
      final now = await _calendars.client.look(widget.calendar.id);
      if (mounted) setState(() => _now = now);
    } on BackendError catch (e) {
      if (mounted) setState(() => _trouble = e);
    }
  }

  Future<void> _share(String? dot, Level? level) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final now = await _calendars.client.share(
        widget.calendar.id,
        id: newId(),
        dot: dot,
        level: level,
      );
      if (mounted) setState(() => _now = now);
    } on BackendError catch (e) {
      if (mounted) tellTrouble(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final dots = await pickPeople(
      context,
      who: widget.who,
      names: _calendars.names,
      title: CalendarStrings.of(context).addSomeone,
      without: {widget.calendar.owner, ...?_now?.sharing?.dots.keys},
    );
    for (final dot in dots ?? const <Dot>[]) {
      if (!mounted) return;
      await _share(dot.id, Level.read);
    }
  }

  Widget _level(
    CalendarStrings words,
    Level? level,
    ValueChanged<Level?> onLevel, {
    bool everyone = false,
  }) => PopupMenuButton<int>(
    enabled: !_busy,
    tooltip: words.share,
    onSelected: (n) => onLevel(n < 0 ? null : Level.values[n]),
    itemBuilder: (_) => [
      PopupMenuItem(value: -1, child: Text(words.level(null))),
      for (final level in Level.values)
        // Not everyone can manage one.
        if (!everyone || level != Level.manage)
          PopupMenuItem(value: level.index, child: Text(words.level(level))),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(words.level(level), style: small(context)),
          const Icon(Icons.arrow_drop_down, size: 20),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _calendars.names,
    builder: (context, _) {
      final words = CalendarStrings.of(context);
      final names = _calendars.names;
      final now = _now;
      return AlertDialog(
        title: Text(
          '${words.share}: ${_calendars.nameOf(now ?? widget.calendar)}',
        ),
        contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
        content: SizedBox(
          width: 440,
          child: switch ((_trouble, now)) {
            (final trouble?, _) => SizedBox(
              height: 160,
              child: NotRead(
                words.why(trouble),
                tryAgain: words.tryAgain,
                again: _read,
              ),
            ),
            (_, null) => const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            ),
            (_, final now?) => Material(
              type: MaterialType.transparency,
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: const Icon(Icons.groups_outlined),
                    title: Text(words.everyone),
                    trailing: _level(
                      words,
                      now.sharing?.everyone,
                      (level) => _share(null, level),
                      everyone: true,
                    ),
                  ),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: Sign(dot: names[now.owner]),
                    title: Text(names.of(now.owner)),
                    trailing: Text(words.isOwner, style: small(context)),
                  ),
                  for (final MapEntry(key: dot, value: level)
                      in (now.sharing?.dots ?? const {}).entries)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      leading: Sign(dot: names[dot]),
                      title: Text(names.of(dot)),
                      trailing: _level(
                        words,
                        level,
                        (level) => _share(dot, level),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextButton.icon(
                        onPressed: _busy ? null : _add,
                        icon: const Icon(Icons.person_add_alt, size: 18),
                        label: Text(words.addSomeone),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(words.close),
          ),
        ],
      );
    },
  );
}
