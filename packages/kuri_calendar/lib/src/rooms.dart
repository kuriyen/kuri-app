// What a shell may add to who is invited, and to finding a time for them.

import 'package:flutter/widgets.dart';

import 'api.dart' show Reply;

/// An event that is written, as `calendar/1` has it: [when] it is, and how it
/// repeats, if it does. [event] names it if it is there already.
typedef Meeting = ({
  Map<String, Object?> when,
  Map<String, Object?>? repeat,
  ({String calendar, String event})? event,
});

/// What the rooms of an event answered, whose [event] is looked at on [on].
/// Null is said of one that has not answered yet.
typedef RoomsOf = ({
  String calendar,
  String event,
  String? on,
  Map<String, Reply?> answers,
});

/// An event whose rooms are asked anew: about [on] alone, if only that time of
/// it was moved.
typedef AskedRooms = ({String calendar, String event, String? on});

/// What is invited to an event as people are and is no person: rooms to meet
/// in. The service has them among the guests, and somebody there answers for
/// them. Which there are only the shell knows, so it shows them as well: apart
/// from the people, and of none of them is it asked who they are.
abstract interface class Rooms {
  /// Whether [dot] is one, by its look alone: no person's id may ever look like
  /// that, and of one id the answer is always the same. A person who was taken
  /// for a room would be on no page, though still invited: not among the
  /// people, nor counted, nor looked at for whether they have time.
  bool has(String dot);

  /// Where an event is written: those that are [chosen], and choosing others.
  /// [meeting] is null while there is no such time, and changes as it is
  /// written. No more than [most] can be chosen.
  Widget choosing(
    BuildContext context, {
    required Meeting? meeting,
    required List<String> chosen,
    required int most,
    required ValueChanged<List<String>> onChosen,
  });

  /// With an event that has any: which, and what they answered.
  Widget withEvent(BuildContext context, RoomsOf rooms);

  /// The person has made an event that has any, or moved it, or invited one
  /// more: so its rooms are asked now, or were. The page is there as before,
  /// and does not wait. Where a room was taken off and nothing else changed there
  /// is nothing to ask, and this is not called.
  void asked(BuildContext context, AskedRooms event);
}

/// Has the person choose when [dots], rooms among them, have time for what is
/// [minutes] long, from [from] on: when that begins, or null if they chose
/// none. [event] is what it is about, if that is there already. The page looks
/// no further at what comes back, not even whether it is over: it is written in
/// the form, and the person sees it there before they save.
typedef FindTime =
    Future<DateTime?> Function(
      BuildContext context, {
      required List<String> dots,
      required DateTime from,
      required int minutes,
      required ({String calendar, String event})? event,
    });
