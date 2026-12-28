// How an event repeats, chosen.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuri_look/parts.dart';

import 'day.dart';
import 'month_grid.dart';
import 'strings.dart';
import 'when.dart';

/// Asks how something that is first on [first] repeats; null if it stays as it
/// was.
Future<Repeat?> askRepeat(
  BuildContext context, {
  required Repeat? from,
  required Day first,
  required Day today,
}) => showDialog<Repeat>(
  context: context,
  builder: (_) => _RepeatForm(from: from, first: first, today: today),
);

enum _Until { never, date, count }

class _RepeatForm extends StatefulWidget {
  const _RepeatForm({
    required this.from,
    required this.first,
    required this.today,
  });

  final Repeat? from;
  final Day first;
  final Day today;

  @override
  State<_RepeatForm> createState() => _RepeatFormState();
}

class _RepeatFormState extends State<_RepeatForm> {
  late final Repeat _from =
      widget.from ?? Repeat(Every.week, weekdays: [widget.first.weekday]);
  late Every _every = _from.every;
  late final _interval = TextEditingController(text: '${_from.interval}');
  late final _count = TextEditingController(text: '${_from.count ?? 10}');
  late final _weekdays = {..._from.weekdays, widget.first.weekday};
  late MonthOn _monthOn = _from.monthOn.fits(widget.first)
      ? _from.monthOn
      : MonthOn.date;
  late _Until _until = _from.count != null
      ? _Until.count
      : _from.last != null
      ? _Until.date
      : _Until.never;
  late Day _last = switch (_from.last) {
    null => widget.first.plusMonths(3),
    // One time alone may have been put behind the last.
    final last => last < widget.first ? widget.first : last,
  };

  @override
  void dispose() {
    _interval.dispose();
    _count.dispose();
    super.dispose();
  }

  static int? _within(String text, int most) => switch (int.tryParse(text)) {
    final n? when n >= 1 && n <= most => n,
    _ => null,
  };

  Repeat? get _repeat {
    final interval = _within(_interval.text, maxInterval);
    final count = _within(_count.text, maxCount);
    if (interval == null || _until == _Until.count && count == null) {
      return null;
    }
    return Repeat(
      _every,
      interval: interval,
      weekdays: _every == Every.week ? ([..._weekdays]..sort()) : const [],
      monthOn: _every == Every.month ? _monthOn : MonthOn.date,
      count: _until == _Until.count ? count : null,
      last: _until == _Until.date ? _last : null,
    );
  }

  Widget _number(TextEditingController text, String label) => SizedBox(
    width: 72,
    child: Semantics(
      label: label,
      child: TextField(
        controller: text,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(isDense: true),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final repeat = _repeat;
    final n = _within(_interval.text, maxInterval) ?? 2;
    return AlertDialog(
      title: Text(words.repeats),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(words.every),
                  _number(_interval, words.every),
                  DropdownButton<Every>(
                    value: _every,
                    onChanged: (every) => setState(() => _every = every!),
                    items: [
                      for (final every in Every.values)
                        DropdownMenuItem(
                          value: every,
                          child: Text(words.unit(every, n)),
                        ),
                    ],
                  ),
                ],
              ),
              if (_every == Every.week) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (var day = 1; day < 8; day++)
                      FilterChip(
                        backgroundColor: Colors.transparent,
                        label: Text(words.weekdayShort(day)),
                        showCheckmark: false,
                        selected: _weekdays.contains(day),
                        // The day it is first on is one of them.
                        onSelected: day == widget.first.weekday
                            ? null
                            : (on) => setState(
                                () => on
                                    ? _weekdays.add(day)
                                    : _weekdays.remove(day),
                              ),
                      ),
                  ],
                ),
              ],
              if (_every == Every.month) ...[
                const SizedBox(height: 8),
                DropdownButton<MonthOn>(
                  value: _monthOn,
                  onChanged: (on) => setState(() => _monthOn = on!),
                  items: [
                    for (final on in MonthOn.values)
                      if (on.fits(widget.first))
                        DropdownMenuItem(
                          value: on,
                          child: Text(words.monthOn(on, widget.first)),
                        ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(words.goesOn),
                  DropdownButton<_Until>(
                    value: _until,
                    onChanged: (until) => setState(() => _until = until!),
                    items: [
                      for (final (until, text) in [
                        (_Until.never, words.forEver),
                        (_Until.date, words.untilDate),
                        (_Until.count, words.untilCount),
                      ])
                        DropdownMenuItem(value: until, child: Text(text)),
                    ],
                  ),
                  if (_until == _Until.date)
                    OutlinedButton(
                      onPressed: () async {
                        final day = await askDay(
                          context,
                          chosen: _last,
                          today: widget.today,
                        );
                        if (day == null || !mounted) return;
                        setState(
                          () => _last = day < widget.first ? widget.first : day,
                        );
                      },
                      child: Text(words.longDay(_last, widget.today)),
                    ),
                  if (_until == _Until.count) ...[
                    _number(_count, words.untilCount),
                    Text(words.times),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              if (repeat != null)
                Text(
                  words.repeat(repeat, widget.first, widget.today),
                  style: small(context),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(words.cancel),
        ),
        FilledButton(
          onPressed: repeat == null
              ? null
              : () => Navigator.pop(context, repeat),
          child: Text(words.save),
        ),
      ],
    );
  }
}
