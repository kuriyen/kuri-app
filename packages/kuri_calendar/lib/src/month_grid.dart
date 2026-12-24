import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kuri_look/parts.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'day.dart';
import 'strings.dart';

/// The days of a month, to choose one of. The arrows go from day to day, Page
/// Up and Page Down from month to month.
class MonthGrid extends StatefulWidget {
  const MonthGrid({
    super.key,
    required this.chosen,
    required this.today,
    required this.onChosen,
    this.shown,
    this.autofocus = false,
  });

  final Day chosen;
  final Day today;
  final ValueChanged<Day> onChosen;

  /// The days that are looked at beside it, the first and the last.
  final (Day, Day)? shown;
  final bool autofocus;

  @override
  State<MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<MonthGrid> {
  /// Where the keys are, which is chosen with Enter.
  late Day _at = widget.chosen;
  late Day _month = Day(_at.year, _at.month, 1);
  final _focus = FocusNode(debugLabel: 'month');

  @override
  void didUpdateWidget(MonthGrid old) {
    super.didUpdateWidget(old);
    if (old.chosen != widget.chosen) _go(widget.chosen);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _go(Day day) {
    _at = day;
    _month = Day(day.year, day.month, 1);
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.enter) {
      if (e is KeyDownEvent) widget.onChosen(_at);
      return KeyEventResult.handled;
    }
    final to = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => _at.plus(-1),
      LogicalKeyboardKey.arrowRight => _at.plus(1),
      LogicalKeyboardKey.arrowUp => _at.plus(-7),
      LogicalKeyboardKey.arrowDown => _at.plus(7),
      LogicalKeyboardKey.pageUp => _at.plusMonths(-1),
      LogicalKeyboardKey.pageDown => _at.plusMonths(1),
      _ => null,
    };
    if (to == null) return KeyEventResult.ignored;
    setState(() => _go(to));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final wab = WabColors.of(context);
    final from = _month.monday;
    final weeks = ((_month.weekday - 1 + _month.monthLength) / 7).ceil();
    Widget turn(String label, IconData icon, int by) => IconButton(
      tooltip: label,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 20),
      onPressed: () => setState(() => _month = _month.plusMonths(by)),
    );

    Widget cell(Day day) {
      if (day.month != _month.month) {
        return const Expanded(child: SizedBox(height: 32));
      }
      final chosen = day == widget.chosen;
      final shown = switch (widget.shown) {
        (final first, final last) => !(day < first) && !(day > last),
        null => false,
      };
      final marked = _focus.hasFocus && day == _at;
      return Expanded(
        child: Semantics(
          button: true,
          selected: chosen,
          label: words.longDay(day, widget.today),
          excludeSemantics: true,
          onTap: () => widget.onChosen(day),
          child: InkWell(
            canRequestFocus: false,
            onTap: () {
              _focus.requestFocus();
              widget.onChosen(day);
            },
            child: Container(
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: shown ? wab.lineColor.withValues(alpha: 0.3) : null,
                border: chosen || marked
                    ? Border.all(color: wab.textColor, width: marked ? 2 : 1)
                    : null,
              ),
              child: Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 13,
                  color: day == widget.today ? wab.sealInkColor : null,
                  fontWeight: day == widget.today ? FontWeight.w700 : null,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Focus(
      focusNode: _focus,
      autofocus: widget.autofocus,
      onKeyEvent: _key,
      onFocusChange: (_) => setState(() {}),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              turn(words.earlier, Icons.chevron_left, -1),
              Expanded(
                child: Text(
                  words.month(_month.year, _month.month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              turn(words.later, Icons.chevron_right, 1),
            ],
          ),
          ExcludeSemantics(
            child: Row(
              children: [
                for (var n = 1; n < 8; n++)
                  Expanded(
                    child: Text(
                      words.weekLetter(n),
                      textAlign: TextAlign.center,
                      style: small(context),
                    ),
                  ),
              ],
            ),
          ),
          for (var w = 0; w < weeks; w++)
            Row(
              children: [
                for (var n = 0; n < 7; n++) cell(from.plus(w * 7 + n)),
              ],
            ),
        ],
      ),
    );
  }
}

/// Asks for a day; null if none after all.
Future<Day?> askDay(
  BuildContext context, {
  required Day chosen,
  required Day today,
}) => showDialog<Day>(
  context: context,
  builder: (context) => Dialog(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 288,
        child: MonthGrid(
          chosen: chosen,
          today: today,
          autofocus: true,
          onChosen: (day) => Navigator.pop(context, day),
        ),
      ),
    ),
  ),
);
