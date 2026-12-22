import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:wabisabi/theme/typography.dart';
import 'package:wabisabi/theme/wab_theme.dart';

import 'conversation.dart';
import 'linking.dart';
import 'markup.dart';
import 'plain.dart';
import 'source.dart';
import 'talk.dart';

/// The widest the conversation grows to.
const _width = 760.0;

/// The face of commands and files. Each character is drawn as itself: no
/// two look the same, and none are joined into one.
const _code = TextStyle(
  fontFamily: kWabMonoFamily,
  fontFamilyFallback: kWabHansMonoFallback,
  fontFeatures: [FontFeature.disable('calt'), FontFeature.disable('liga')],
);

/// The conversation with a home's assistant: what it says and does, what it
/// may not do without being allowed, and a field to speak to it. To be put
/// where there is a [Material], such as in a [Scaffold].
class TinkerView extends StatefulWidget {
  /// Shows the conversation that [source] reaches.
  const TinkerView({super.key, required this.source, this.onOpen});

  /// Where the conversation comes from.
  final TinkerSource source;

  /// Opens a page of another app. Without it, no way there is shown.
  final void Function(Uri address)? onOpen;

  @override
  State<TinkerView> createState() => _TinkerViewState();
}

class _TinkerViewState extends State<TinkerView> {
  late Talk _talk;
  late final AppLifecycleListener _life;
  final _words = TextEditingController();
  final _field = FocusNode();
  final _scroll = ScrollController();
  final _news = GlobalKey();

  /// Which reading of the conversation is on the screen, and the number of
  /// the first entry that came after it was. What came before grows upwards
  /// from there, and what comes grows downwards, so that nothing moves what
  /// the person reads further up.
  int _shown = 0;
  int _split = 0;

  Conversation get _c => _talk.conversation;

  @override
  void initState() {
    super.initState();
    _follow();
    // The stream of a device that slept can be broken without knowing it.
    _life = AppLifecycleListener(onResume: () => _talk.again());
  }

  void _follow() {
    _shown = 0;
    _talk = Talk(widget.source)..addListener(_changed);
  }

  @override
  void didUpdateWidget(TinkerView old) {
    super.didUpdateWidget(old);
    if (old.source == widget.source) return;
    _talk.dispose();
    _follow();
  }

  @override
  void dispose() {
    _life.dispose();
    _talk.dispose();
    _words.dispose();
    _field.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _atEnd {
    if (!_scroll.hasClients || !_scroll.position.hasContentDimensions) {
      return true;
    }
    return _scroll.position.pixels >= _scroll.position.maxScrollExtent - 24;
  }

  void _changed() {
    if (_atEnd) _toEnd();
    setState(() {
      if (_shown != _c.reading && !_c.catchingUp) {
        _shown = _c.reading;
        _split = _c.first + _c.entries.length;
      }
    });
  }

  /// Goes to the end, whose place is known only once it was laid out.
  void _toEnd([int tries = 5]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (position.pixels >= position.maxScrollExtent) return;
      position.jumpTo(position.maxScrollExtent);
      if (tries > 0) _toEnd(tries - 1);
    });
  }

  void _send() {
    if (_talk.say(_words.text)) {
      _words.clear();
      _toEnd();
    }
    _backToField();
  }

  /// Lets the person write on, except with a screen reader. In a browser its
  /// focus stays on what was pressed, and what is typed into a field that
  /// was given Flutter's focus alone is lost (Flutter 3.47).
  void _backToField() {
    if (!SemanticsBinding.instance.semanticsEnabled) _field.requestFocus();
  }

  void _takeBack(Outgoing words) {
    final typed = _words.text;
    final back = _talk.takeBack(words);
    _words.text = typed.trim().isEmpty ? back : '$back\n$typed';
    _backToField();
  }

  /// Enter sends and Shift+Enter begins a new line, where there are keys.
  KeyEventResult _key(FocusNode _, KeyEvent event) {
    final phone = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      _ => false,
    };
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    // While an input method puts a word together, Enter is its own.
    final composing = _words.value.composing;
    if (phone ||
        !enter ||
        event is KeyUpEvent ||
        HardwareKeyboard.instance.isShiftPressed ||
        (composing.isValid && !composing.isCollapsed)) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _send();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final remark = switch (_talk.remark) {
      null => null,
      Remark.tooLong => 'That is too long to send at once.',
      Remark.over =>
        'That question was over already. Your answer changed nothing.',
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _width),
        child: Column(
          children: [
            Expanded(child: _conversation()),
            if (remark != null) _Line(remark, bad: true),
            if (_link() case final link?)
              link
            else ...[
              _state(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Focus(
                        canRequestFocus: false,
                        skipTraversal: true,
                        onKeyEvent: _key,
                        child: TextField(
                          controller: _words,
                          focusNode: _field,
                          minLines: 1,
                          maxLines: 6,
                          textInputAction: TextInputAction.newline,
                          decoration: const InputDecoration(
                            hintText: 'Say something to Tinker',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: _send, child: const Text('Send')),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// How the person gets a Tinker, while they have none and can ask for it.
  /// It is in place of the field: there is no one to speak to yet.
  Widget? _link() => switch (_c.notLinked ? _talk.linking : const Unknown()) {
    Unknown() || NotOffered() || Agreed() => null,
    Waits(:final until, :final place, :final open) => _Card(
      title: place.isEmpty
          ? 'Answer in the app of your account.'
          : 'Answer in $place.',
      text:
          'Say yes there, and Tinker is here. '
          'The question lapses at ${_when(until)}.'
          '${open == null || widget.onOpen == null ? '' : ' The button opens ${_site(open)}.'}',
      actions: [
        OutlinedButton(
          onPressed: _talk.linkingSent ? null : _talk.stopLinking,
          child: const Text('Cancel'),
        ),
        if ((open, widget.onOpen) case (final address?, final onOpen?))
          FilledButton(
            onPressed: () => onOpen(address),
            child: Text(place.isEmpty ? 'Open' : 'Open $place'),
          ),
      ],
    ),
    final Offered last => _Card(
      title: 'Connect your Tinker',
      warning: _whyNotLinked(last),
      text:
          'Tinker works with your own account. You are asked in the app of '
          'that account whether it may work here.',
      actions: [
        FilledButton(
          onPressed: _talk.linkingSent ? null : _talk.link,
          child: const Text('Connect Tinker'),
        ),
      ],
    ),
  };

  /// Where [address] leads, as its person sees it before they go: the site
  /// itself, and none of what an address can put before or after it.
  static String _site(Uri address) =>
      address.hasPort ? '${address.host}:${address.port}' : address.host;

  /// How things stand, and what can be done about it. It is always there, so
  /// that the conversation does not move when a turn begins or ends.
  Widget _state() {
    final asks = _c.questions.isNotEmpty;
    final (text, bad) = switch (_c.link) {
      Connecting() => ('Connecting…', false),
      Broken() => ('The connection broke. Trying again…', true),
      Down() when _c.notLinked && _talk.linking is Agreed => (
        'Connecting…',
        false,
      ),
      Down(:final fault) => (_whyDown(fault), true),
      Up() when _c.stopping => ('Stopping…', false),
      Up() when _c.stopFailed => (
        'It is not certain that this arrived. Stop again?',
        true,
      ),
      Up() when asks => ('Tinker waits for your answer.', false),
      Up() when _c.running != null => ('Tinker is at work…', false),
      Up() => (
        switch (_c.account) {
          // Whose it is, for who said yes with another account than they meant.
          final account? => 'Tinker is ready, with the account $account.',
          null => 'Tinker is ready.',
        },
        false,
      ),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(child: _Line(text, bad: bad)),
          if (asks)
            ListenableBuilder(
              listenable: _scroll,
              builder: (_, _) => _atEnd
                  ? const SizedBox()
                  : TextButton(onPressed: _toEnd, child: const Text('Show')),
            ),
          if (_c.running != null)
            TextButton(
              onPressed: _c.stopping ? null : _talk.stop,
              child: const Text('Stop'),
            ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  Widget _conversation() {
    if (_shown != _c.reading || _shown == 0) {
      final waits = _c.link is Connecting || _c.link is Up;
      return waits
          ? const Center(child: CircularProgressIndicator())
          : const SizedBox();
    }
    final entries = _c.entries;
    final split = max(_split, _c.first);
    final tail = [
      for (final waiting in _c.waiting)
        _Mine(waiting.text, note: 'Waits its turn.'),
      for (final words in _c.outgoing) _outgoing(words),
    ];
    final news = _c.first + entries.length - split;
    if (entries.isEmpty && tail.isEmpty) {
      return const Center(
        child: _Line('Say what you want done. Tinker shows here what it does.'),
      );
    }
    return SelectionArea(
      child: CustomScrollView(
        key: ValueKey(_shown),
        controller: _scroll,
        center: _news,
        anchor: 1,
        slivers: [
          SliverList.builder(
            itemCount: split - _c.first + (_c.letGo ? 1 : 0),
            itemBuilder: (_, i) => i == split - _c.first
                ? const _Line('What was before is not kept.')
                : _entry(entries.elementAt(split - 1 - i - _c.first)),
          ),
          SliverList.builder(
            key: _news,
            itemCount: news + tail.length,
            itemBuilder: (_, i) => i < news
                ? _entry(entries.elementAt(split + i - _c.first))
                : tail[i - news],
          ),
        ],
      ),
    );
  }

  Widget _entry(Entry entry) => switch (entry) {
    PersonSaid(:final text) => _Mine(text, note: _when(entry.at)),
    TinkerSaid(:final text, :final cut) => _Theirs(text, cut: cut),
    Doing(:final tool, :final detail, :final cut) => _Fold(
      tool,
      detail,
      cut: cut,
    ),
    Refused(:final tool, :final detail, :final why, :final cut) => _Fold(
      'Not allowed, and you were not asked: $tool',
      detail,
      why: why,
      cut: cut,
    ),
    Asked(settled: null) => _Question(
      entry,
      key: ObjectKey(entry),
      onAnswer: (allow) => _talk.answer(entry, allow: allow),
    ),
    Asked(:final settled, :final tool, :final detail, :final cut) => _Fold(
      switch (settled!) {
        Settled.allow => 'Allowed: $tool',
        Settled.deny => 'Not allowed: $tool',
        Settled.gone => 'Asked, and over without an answer: $tool',
      },
      detail,
      cut: cut,
    ),
    Stopped() => const _Line('Stopped.'),
    Failed(:final why) => _Line(
      why.isEmpty ? 'This failed.' : 'This failed: $why',
      bad: true,
    ),
    Notice(:final text) => _Line(
      '${_when(entry.at)} · From Tinker’s program: $text',
      bad: true,
    ),
  };

  Widget _outgoing(Outgoing words) {
    final (note, again) = switch (words.sending) {
      Sending.now || Sending.taken => ('Sending…', false),
      Sending.unsure when !words.looked => (
        'It is not certain that this arrived. Looking…',
        false,
      ),
      Sending.unsure => (
        'This may not have arrived: the conversation does not show it.',
        true,
      ),
      Sending.missing => ('This did not arrive.', true),
      Sending.failed => (_whyNotSent(words.fault!), true),
    };
    return _Mine(
      words.text,
      note: note,
      bad: again,
      actions: [
        if (again) ...[
          TextButton(
            onPressed: () => _takeBack(words),
            child: const Text('Take back'),
          ),
          TextButton(
            onPressed: () => _talk.sayAgain(words),
            child: const Text('Send again'),
          ),
        ],
      ],
    );
  }

  String _when(int at) {
    final words = MaterialLocalizations.of(context);
    final time = DateTime.fromMillisecondsSinceEpoch(at);
    final hour = words.formatTimeOfDay(
      TimeOfDay.fromDateTime(time),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return DateUtils.isSameDay(time, DateTime.now())
        ? hour
        : '${words.formatShortMonthDay(time)}, $hour';
  }
}

String _whyDown(TinkerFault fault) => switch (fault.name) {
  'no_person' => 'This device belongs to nobody of this home.',
  'read_only' =>
    'Only an owner can talk with Tinker, and this page is not paired for one.',
  'not_linked' => 'You have no Tinker here yet.',
  'busy' => 'Too many devices show this conversation already.',
  'no_conversation' => 'Tinker does not run now. It may come back by itself.',
  _ => 'Tinker does not run now: ${_reason(fault)}',
};

/// Why the last question came to nothing.
String? _whyNotLinked(Offered last) => switch (last) {
  Offered(:final fault?) => switch (fault.name) {
    'unreachable' => 'You were not asked: there is no connection.',
    'no_conversation' => 'You were not asked: Tinker does not run now.',
    _ => 'You were not asked: ${_reason(fault)}',
  },
  Offered(ended: null) => null,
  Offered(ended: 'refused') => 'The answer was no.',
  Offered(ended: 'expired') => 'Nobody answered in time.',
  Offered(ended: 'taken') =>
    'Another link is in the way: that account’s Tinker is with someone else '
        'here, or yours is another account’s. Take the old one away first, '
        'where you just answered.',
  Offered(ended: 'no_assistant') => 'That account has no Tinker.',
  Offered(ended: 'unreachable') =>
    'You were not asked: the accounts cannot be reached now.',
  Offered(:final why) when why.isNotEmpty => 'That did not work: $why',
  _ => 'That did not work.',
};

String _whyNotSent(TinkerFault fault) => switch (fault.name) {
  'unreachable' => 'Not sent: there is no connection.',
  'busy' => 'Not sent: too many messages wait already.',
  'no_conversation' => 'Not sent: Tinker does not run now.',
  'not_found' => 'Not sent: this is another conversation by now.',
  _ => 'Not sent: ${_reason(fault)}',
};

String _reason(TinkerFault fault) => fault.why.isEmpty ? fault.name : fault.why;

extension on BuildContext {
  ThemeData get theme => Theme.of(this);

  /// For what is beside the point.
  TextStyle get faint => theme.textTheme.bodySmall!.copyWith(
    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
  );

  /// For what the person should not miss.
  TextStyle get warning =>
      theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.error);
}

const _around = EdgeInsets.symmetric(horizontal: 12, vertical: 6);

/// A line that nobody said.
class _Line extends StatelessWidget {
  const _Line(this.text, {this.bad = false});

  final String text;
  final bool bad;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _around,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      heightFactor: 1,
      child: Text(text, style: bad ? context.warning : context.faint),
    ),
  );
}

/// Something the person is to do before anything else.
class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.text,
    required this.actions,
    this.warning,
  });

  final String title;
  final String? warning;
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              if (warning case final warning?)
                Text(warning, style: context.warning),
              Text(text),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The person's words.
class _Mine extends StatelessWidget {
  const _Mine(
    this.text, {
    required this.note,
    this.bad = false,
    this.actions = const [],
  });

  final String text;
  final String note;
  final bool bad;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _around.copyWith(left: 48),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(text),
          ),
        ),
        const SizedBox(height: 2),
        Text(note, style: bad ? context.warning : context.faint),
        if (actions.isNotEmpty) Wrap(children: actions),
      ],
    ),
  );
}

/// The assistant's words.
class _Theirs extends StatelessWidget {
  const _Theirs(this.text, {required this.cut});

  final String text;
  final bool cut;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _around,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          markup(
            text,
            strong: const TextStyle(fontWeight: FontWeight.bold),
            code: _code,
          ),
        ),
        if (cut) Text('The rest is not shown.', style: context.warning),
      ],
    ),
  );
}

/// Something the assistant did or wanted to: a few lines of it, and all of
/// them once pressed.
class _Fold extends StatefulWidget {
  const _Fold(this.what, this.detail, {this.why, required this.cut});

  final String what;
  final String detail;
  final String? why;
  final bool cut;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    var detail = undisguised(widget.detail);
    final lines = detail.split('\n');
    // The ellipsis tells only of a line that is too long.
    if (!_open && lines.length > 2) detail = '${lines[0]}\n${lines[1]} …';
    return Padding(
      padding: _around,
      child: InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(undisguised(widget.what), style: context.faint),
            if (detail.isNotEmpty)
              Text(
                detail,
                maxLines: _open ? null : 2,
                overflow: _open ? null : TextOverflow.ellipsis,
                style: context.faint.merge(_code),
              ),
            if (_open && widget.cut)
              Text('The rest is not shown.', style: context.warning),
            if (widget.why case final why? when why.isNotEmpty)
              Text('Because: $why', style: context.faint),
          ],
        ),
      ),
    );
  }
}

/// What the assistant may not do until the person allows it.
class _Question extends StatefulWidget {
  const _Question(this.asked, {super.key, required this.onAnswer});

  final Asked asked;
  final void Function(bool allow) onAnswer;

  @override
  State<_Question> createState() => _QuestionState();
}

class _QuestionState extends State<_Question> {
  /// The buttons, and whether they have been in sight for long enough: a press
  /// that was meant for what was there a moment ago is no answer. It counts
  /// from when they are in sight, as a list builds a question before it is
  /// scrolled to, and again each time they come back.
  final _buttons = GlobalKey();
  Timer? _look;
  bool _inSight = false;
  bool _seen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_watch);
  }

  /// After each frame there is, and it asks for none itself.
  void _watch(Duration _) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback(_watch);
    final now = _buttonsInSight();
    if (now == _inSight) return;
    _inSight = now;
    _look?.cancel();
    if (_seen) setState(() => _seen = false);
    if (!now) return;
    _look = Timer(
      const Duration(milliseconds: 800),
      () => setState(() => _seen = true),
    );
  }

  bool _buttonsInSight() {
    final buttons = _buttons.currentContext?.findRenderObject();
    if (buttons is! RenderBox || !buttons.hasSize) return false;
    final RenderObject? list = RenderAbstractViewport.maybeOf(buttons);
    if (list is! RenderBox) return true;
    final middle = list.globalToLocal(
      buttons.localToGlobal(buttons.size.center(Offset.zero)),
    );
    return list.size.contains(middle);
  }

  @override
  void dispose() {
    _look?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asked = widget.asked;
    final detail = undisguised(asked.detail);
    final lines = '\n'.allMatches(detail).length + 1;
    VoidCallback? answer(bool allow) =>
        _seen ? () => widget.onAnswer(allow) : null;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: _around,
        child: Card(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: context.theme.colorScheme.primary),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Text(
                  'May Tinker use ${undisguised(asked.tool)}?',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                if (detail.isNotEmpty) Text(detail, style: _code),
                // Said beside the buttons, so that nobody answers without it.
                if (asked.cut)
                  Text(
                    'You do not see all of it: this is only the beginning.',
                    style: context.warning,
                  )
                else if (lines > 12 || detail.length > 800)
                  Text(
                    'This is long. Read it from its beginning, further up.',
                    style: context.warning,
                  ),
                if (asked.failed)
                  Text(
                    'It is not certain that your answer arrived. Answer again.',
                    style: context.warning,
                  ),
                if (asked.sent case final allow?)
                  Text(
                    allow ? 'Allowing it…' : 'Not allowing it…',
                    style: context.faint,
                  )
                else
                  // Alike, so that neither is the one to press unread.
                  Wrap(
                    key: _buttons,
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: answer(false),
                        child: const Text('Do not allow'),
                      ),
                      OutlinedButton(
                        onPressed: answer(true),
                        child: const Text('Allow'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
