# kuri_calendar

The calendars of a home's people and their agents: what is on by the day, the
week, the month or as a list, events that repeat, who is invited and whether
they come, when others are busy, and calendars that are shared.

It is an app of whatever shell lists it (`calendarApp`), and calls one
contract, `calendar/1`, which [kuri-dot](https://github.com/kuriyen/kuri-dot)
keeps. Who the people are, and whom one may reach, it asks of the shell and not
of the service; so too the time zone the device is in.

It follows what happens from when the shell starts it, before its page is
shown: the service reminds nobody, and whoever shows a calendar does.

- `lib/src/day.dart`, `lib/src/when.dart`: dates, what a clock shows, and how
  things repeat, by the service's rules.
- `lib/src/api.dart`: the contract's calls and answers.
- `lib/src/calendars.dart`: which calendars there are, which are shown, and
  what is on them on the days that are looked at, as it changes; and what an
  event becomes when one, some or all of its times are changed.
- `lib/src/coming.dart`: what to remind the person of, and what they are
  invited to and have not answered.
- `lib/src/layout.dart`: where things go, side by side or one over the other.
- `lib/src/calendar_page.dart`, with `hours.dart`, `weeks.dart`, `side.dart`,
  `event_panel.dart`, `event_form.dart`, `repeat_form.dart`, `free.dart` and
  `sharing.dart`: the screens.
- `lib/src/rooms.dart`: what a shell may add: rooms that are invited as people
  are, and another way to find a time for everyone.
- `lib/src/strings.dart`: every word on them, in English and Chinese.

Some rules of the screens:

- A place names some days (`week/2026-12-24`) or an event, at one of its times
  or at none (`e/CALENDAR/EVENT/2026-12-24`). It only shows: nothing is made,
  answered or changed because of a place.
- When something is comes from the service. The page knows what the clocks here
  show, and of an event that was set in another zone it shows both.
- What the person changes is only what they changed. If someone else changed
  the event meanwhile they are told so, and saving again puts theirs on top.
- Who comes, and how it repeats, is not said of one time alone: then only later
  ones or all are offered.
- An event is drawn elsewhere with a mouse or a pen. A finger scrolls.
- Of someone whose calendar is not shared with the person the service says
  nothing when it changes. Those are read again when the person comes back to
  the page, and every five minutes while they are on it.
- The calendars that are shown, their colours, and whose are looked at are kept
  on the device, under the person's name. Where the shell has not said yet who
  they are, that is read once it has, and what they changed meanwhile goes on
  top.

`test/fake_calendar.dart` is a home's calendars made up for the tests, with the
service's rules that the page leans on, for any number of people.
