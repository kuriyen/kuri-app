// What more than one of the calendar's pages is drawn with.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';
import 'package:wabisabi/tokens/palette.dart';

import 'api.dart';
import 'calendars.dart';
import 'names.dart';
import 'strings.dart';

/// The colours a calendar may have, in the order of
/// [CalendarStrings.colourName].
const hues = [
  WabiSabiColors.indigoDye,
  WabiSabiColors.moss,
  WabiSabiColors.clay,
  WabiSabiColors.maple,
  WabiSabiColors.bamboo,
  WabiSabiColors.rust,
  WabiSabiColors.tea,
  WabiSabiColors.stone,
];

/// How something that is on is drawn: what one said no to is faint and struck
/// through, what waits for an answer has a frame and no ground, and where one
/// sees only that something is, it is paler.
final class Tint {
  Tint._(this.ground, this.edge, this.text, {this.struck = false});

  factory Tint.of(BuildContext context, Color hue, TimeView time) {
    final wab = WabColors.of(context);
    Color on(double a) =>
        Color.alphaBlend(hue.withValues(alpha: a), wab.backgroundColor);
    final what = time.brief;
    if (what == null) return Tint._(on(0.12), on(0.45), wab.mutedColor);
    if (what.answer == Reply.no) {
      return Tint._(wab.backgroundColor, on(0.4), wab.mutedColor, struck: true);
    }
    if (what.invited && what.answer == null) {
      return Tint._(wab.backgroundColor, hue, wab.textColor);
    }
    return Tint._(
      on(
        wab.isDark
            ? 0.42
            : what.answer == Reply.maybe
            ? 0.14
            : 0.26,
      ),
      hue,
      wab.textColor,
    );
  }

  final Color ground;
  final Color edge;
  final Color text;
  final bool struck;

  TextStyle style({double size = 12, bool strong = false}) => TextStyle(
    fontSize: size,
    height: 1.25,
    color: text,
    fontWeight: strong ? FontWeight.w600 : null,
    decoration: struck ? TextDecoration.lineThrough : null,
  );

  /// The box it is in, with [child]; one that is [chosen] has the ink of the
  /// text about it.
  Widget box(
    BuildContext context, {
    required Widget child,
    bool chosen = false,
  }) => ColoredBox(
    color: chosen ? WabColors.of(context).textColor : edge,
    child: Padding(
      padding: chosen
          ? const EdgeInsets.all(1.5)
          : const EdgeInsets.fromLTRB(3, 1, 1, 1),
      child: ColoredBox(color: ground, child: child),
    ),
  );
}

/// What something that is on is called, in one line.
String titleOf(CalendarStrings words, TimeView time) => switch (time.brief) {
  null => words.busy,
  Brief(title: '') => words.untitled,
  Brief(:final title) => title,
};

/// All of it that is drawn, said to whoever does not see it.
String spokenOf(CalendarStrings words, TimeView time, String when) => [
  titleOf(words, time),
  when,
  if (time.brief case final what?) ...[
    if (what.place.isNotEmpty) what.place,
    if (what.private) words.private,
    if (what.invited)
      switch (what.answer) {
        null => words.waitsForAnswer,
        Reply.no => words.declined,
        Reply.maybe => words.maybeComing,
        Reply.yes => null,
      },
  ],
].nonNulls.join(', ');

/// Someone's sign: the first letter of their name; an agent's is a robot, so
/// that nobody takes one for a person.
class Sign extends StatelessWidget {
  const Sign({super.key, this.dot, this.size = 28});

  final Dot? dot;
  final double size;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final name = dot?.name ?? '';
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: wab.lineColor.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: dot?.kind == DotKind.agent
            ? Icon(
                Icons.smart_toy_outlined,
                size: size * 0.55,
                color: wab.textColor,
              )
            : Text(
                name.isEmpty ? '' : name.characters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: size * 0.45, color: wab.textColor),
              ),
      ),
    );
  }
}

void tellTrouble(BuildContext context, BackendError e) =>
    tell(context, CalendarStrings.of(context).why(e));

void tell(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));

/// Which of the times of an event that repeats; null if none after all.
Future<Scope?> askScope(
  BuildContext context,
  String question, {
  List<Scope> among = Scope.values,
}) => showDialog<Scope>(
  context: context,
  builder: (context) {
    final words = CalendarStrings.of(context);
    return AlertDialog(
      title: Text(question),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final scope in among)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(words.scope(scope)),
              onTap: () => Navigator.pop(context, scope),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(words.cancel),
        ),
      ],
    );
  },
);

/// Asks for one line; null if none after all.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String yes,
  String text = '',
  int most = maxName,
}) => showDialog<String>(
  context: context,
  builder: (_) => _AskText(title: title, yes: yes, text: text, most: most),
);

class _AskText extends StatefulWidget {
  const _AskText({
    required this.title,
    required this.yes,
    required this.text,
    required this.most,
  });

  final String title;
  final String yes;
  final String text;
  final int most;

  @override
  State<_AskText> createState() => _AskTextState();
}

class _AskTextState extends State<_AskText> {
  late final _text = TextEditingController(text: widget.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final text = _text.text.trim();
    if (text.isNotEmpty) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 360,
      child: TextField(
        controller: _text,
        autofocus: true,
        maxLength: widget.most,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _done(),
        decoration: InputDecoration(
          labelText: CalendarStrings.of(context).calendarName,
          counterText: '',
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(CalendarStrings.of(context).cancel),
      ),
      FilledButton(
        onPressed: _text.text.trim().isEmpty ? null : _done,
        child: Text(widget.yes),
      ),
    ],
  );
}

/// Asks for some of those one may reach, or for [one], who are not among
/// [without].
Future<List<Dot>?> pickPeople(
  BuildContext context, {
  required Who who,
  required Names names,
  required String title,
  bool one = false,
  Set<String> without = const {},
}) => showDialog<List<Dot>>(
  context: context,
  builder: (_) => _PickPeople(
    who: who,
    names: names,
    title: title,
    one: one,
    without: without,
  ),
);

class _PickPeople extends StatefulWidget {
  const _PickPeople({
    required this.who,
    required this.names,
    required this.title,
    required this.one,
    required this.without,
  });

  final Who who;
  final Names names;
  final String title;
  final bool one;
  final Set<String> without;

  @override
  State<_PickPeople> createState() => _PickPeopleState();
}

class _PickPeopleState extends State<_PickPeople> {
  final _query = TextEditingController();
  final _picked = <String, Dot>{};
  List<Dot>? _found;
  String? _next;
  bool _more = false;
  BackendError? _trouble;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _find({String? cursor}) async {
    final mine = ++_asked;
    try {
      final page = await widget.who.reachable(_query.text, cursor: cursor);
      if (!mounted || mine != _asked) return;
      widget.names.note(page.dots);
      setState(() {
        _trouble = null;
        _found = [
          if (cursor != null) ...?_found,
          for (final dot in page.dots)
            if (!widget.without.contains(dot.id)) dot,
        ];
        _next = page.next;
        _more = page.more;
      });
    } on BackendError catch (e) {
      if (mounted && mine == _asked) setState(() => _trouble = e);
    }
  }

  Widget _note(String text, {Widget? action}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          ?action,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final words = CalendarStrings.of(context);
    final found = _found;
    return AlertDialog(
      title: Text(widget.title),
      contentPadding: const EdgeInsets.fromLTRB(0, 16, 0, 0),
      content: SizedBox(
        width: 400,
        height: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                controller: _query,
                autofocus: true,
                onChanged: (_) => _find(),
                decoration: InputDecoration(
                  hintText: words.search,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: switch ((_trouble, found)) {
                (final trouble?, _) => _note(
                  words.why(trouble),
                  action: TextButton(
                    onPressed: _find,
                    child: Text(words.tryAgain),
                  ),
                ),
                (_, null) => const Center(child: CircularProgressIndicator()),
                (_, []) when _next == null => _note(
                  _more
                      ? words.moreByName
                      : _query.text.trim().isEmpty
                      ? words.nobodyHere
                      : words.nobody,
                ),
                (_, final found?) => Material(
                  type: MaterialType.transparency,
                  child: ListView(
                    children: [
                      for (final dot in found)
                        if (widget.one)
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 24,
                            ),
                            leading: Sign(dot: dot, size: 32),
                            title: Text(dot.name),
                            onTap: () => Navigator.pop(context, [dot]),
                          )
                        else
                          CheckboxListTile(
                            value: _picked.containsKey(dot.id),
                            onChanged: (on) => setState(
                              () => on ?? false
                                  ? _picked[dot.id] = dot
                                  : _picked.remove(dot.id),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 24,
                            ),
                            secondary: Sign(dot: dot, size: 32),
                            title: Text(dot.name),
                          ),
                      if (_next case final next?)
                        TextButton(
                          onPressed: () => _find(cursor: next),
                          child: Text(words.later),
                        )
                      else if (_more)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 12,
                          ),
                          child: Text(words.moreByName, style: small(context)),
                        ),
                    ],
                  ),
                ),
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(words.cancel),
        ),
        if (!widget.one)
          FilledButton(
            onPressed: _picked.isEmpty
                ? null
                : () => Navigator.pop(context, [..._picked.values]),
            child: Text(words.add),
          ),
      ],
    );
  }
}

final _link = RegExp(r'https?://[^\s<>"，。；、）】」]+[^\s<>"，。；、）】」.,;:!?)\]]');

/// [text] whose web addresses can be opened, and all of which can be marked.
class LinkedText extends StatefulWidget {
  const LinkedText(this.text, {super.key, required this.open});

  final String text;
  final void Function(Uri link) open;

  @override
  State<LinkedText> createState() => _LinkedTextState();
}

class _LinkedTextState extends State<LinkedText> {
  final _taps = <String, TapGestureRecognizer>{};

  @override
  void dispose() {
    for (final tap in _taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    widget.text.splitMapJoin(
      _link,
      onMatch: (m) {
        final url = m[0]!;
        final uri = Uri.tryParse(url);
        spans.add(
          uri == null || uri.host.isEmpty
              ? TextSpan(text: url)
              : TextSpan(
                  text: url,
                  style: const TextStyle(decoration: TextDecoration.underline),
                  recognizer: _taps[url] ??= TapGestureRecognizer()
                    ..onTap = () => widget.open(uri),
                ),
        );
        return '';
      },
      onNonMatch: (text) {
        spans.add(TextSpan(text: text));
        return '';
      },
    );
    return SelectionArea(child: Text.rich(TextSpan(children: spans)));
  }
}

/// The colour of a calendar.
Color hueOf(Calendars calendars, String id) => hues[calendars.colourOf(id)];

/// A square of the calendar's colour.
class Swatch extends StatelessWidget {
  const Swatch(this.hue, {super.key, this.size = 12, this.full = true});

  final Color hue;
  final double size;
  final bool full;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: full ? hue : null,
      border: Border.all(color: hue, width: 1.5),
    ),
  );
}
