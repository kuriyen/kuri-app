/// The calendars of a home's people and agents, as an app of whatever shell it
/// is listed in.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'src/api.dart' show calendarContract;
import 'src/calendar_page.dart';
import 'src/calendars.dart';
import 'src/coming.dart';
import 'src/event_panel.dart' show WithEvent;
import 'src/strings.dart';

export 'src/event_panel.dart' show Meant, WithEvent;

/// Its places: `day/2026-12-24`, `week/…`, `month/…` and `list/…`, which are
/// the days about that date, and `e/CALENDAR/EVENT`, an event, or
/// `e/CALENDAR/EVENT/2026-12-24`, the time of it that was to begin on that
/// date. Both ids are written as in an address.
const calendarApp = KuriApp(
  id: 'calendar',
  names: {'en': 'Calendar', 'zh': '日历'},
  icon: Icons.calendar_month_outlined,
  contracts: {calendarContract},
  start: _Calendar.new,
);

/// [calendarApp], where the shell has something of its own to offer with an
/// event, such as a place to meet: [withEvent] stands with what the event is.
/// What it calls, if it calls anything, is in [contracts].
KuriApp calendarWith({
  required WithEvent Function(Shell shell) withEvent,
  Set<String> contracts = const {},
}) => KuriApp(
  id: calendarApp.id,
  names: calendarApp.names,
  icon: calendarApp.icon,
  contracts: {...calendarApp.contracts, ...contracts},
  start: (shell) => _Calendar(shell, withEvent(shell)),
);

class _Calendar extends Running {
  _Calendar(this._shell, [this._withEvent]) {
    // From the start, and not once it is shown: the person is reminded of what
    // begins meanwhile, in the language of the device until there is a page
    // that has one.
    _coming;
    _calendars.start();
  }

  final Shell _shell;
  final WithEvent? _withEvent;
  late final _calendars = Calendars(_shell);
  late final _coming = Coming(
    _calendars,
    telling: tellingOf(
      CalendarStrings.forLocale(PlatformDispatcher.instance.locale),
      _calendars,
    ),
  );

  @override
  Widget page(BuildContext context) => CalendarPage(
    calendars: _calendars,
    coming: _coming,
    who: _shell.who,
    withEvent: _withEvent,
  );

  @override
  bool get loses => _calendars.writing;

  @override
  void stop() {
    _coming.stop();
    _calendars.stop();
  }
}
