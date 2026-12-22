import 'dart:collection';

import 'source.dart';

/// The name of a turn or a question, and the log it is of.
///
/// An assistant's program that begins anew counts from the start again, so a
/// name alone could be another question's by the time an answer arrives, and
/// allow something the person never saw.
typedef Ref = ({String log, String name});

/// How things stand with the assistant.
sealed class Link {
  const Link();
}

/// Being reached.
class Connecting extends Link {
  /// The first time, or again.
  const Connecting();
}

/// The conversation runs.
class Up extends Link {
  /// All is well.
  const Up();
}

/// It does not run, or this device may not have it.
class Down extends Link {
  /// Because of [fault].
  const Down(this.fault);

  /// Why.
  final TinkerFault fault;

  @override
  bool operator ==(Object other) => other is Down && other.fault == fault;

  @override
  int get hashCode => fault.hashCode;
}

/// The link broke, and is being made again.
class Broken extends Link {
  /// For any reason.
  const Broken();
}

/// One thing that was said or done, in the order it happened.
sealed class Entry {
  const Entry(this.at);

  /// When, in milliseconds since 1970-01-01 UTC.
  final int at;
}

/// The person's words, when the assistant began to work on them.
class PersonSaid extends Entry {
  /// They said [text].
  const PersonSaid(super.at, this.text);

  /// The words.
  final String text;
}

/// The assistant's words, on the way or at the end of a turn.
class TinkerSaid extends Entry {
  /// It said [text].
  const TinkerSaid(super.at, this.text, {this.cut = false});

  /// The words.
  final String text;

  /// Only the beginning of them is here.
  final bool cut;
}

/// A tool the assistant used.
class Doing extends Entry {
  /// It used [tool] for [detail].
  const Doing(super.at, this.tool, this.detail, {this.cut = false});

  /// Which.
  final String tool;

  /// What for: a command, a file.
  final String detail;

  /// Only the beginning of [detail] is here.
  final bool cut;
}

/// Something the assistant was not let do, without the person being asked.
class Refused extends Entry {
  /// It wanted [tool] for [detail], and was refused because of [why].
  const Refused(super.at, this.tool, this.detail, this.why, {this.cut = false});

  /// Which tool.
  final String tool;

  /// What for.
  final String detail;

  /// The check or the rule that refused it.
  final String why;

  /// Only the beginning of [detail] is here.
  final bool cut;
}

/// How a question was settled.
enum Settled {
  /// The person allowed it.
  allow,

  /// They did not.
  deny,

  /// It waits no longer, and nobody answered.
  gone,
}

/// Something the assistant asked leave for: it may not do this until the
/// person allows it, and waits.
class Asked extends Entry {
  /// The question [id] of [turn]: may it use [tool] for [detail]?
  Asked(
    super.at,
    this.id,
    this.turn,
    this.tool,
    this.detail, {
    this.cut = false,
  });

  /// Its name, for the answer.
  final Ref id;

  /// The turn that waits for it.
  final Ref turn;

  /// The tool the assistant wants to use.
  final String tool;

  /// What for: a command, a file.
  final String detail;

  /// Only the beginning of [detail] is here. **The person must be told so
  /// before they answer.**
  final bool cut;

  /// How it was settled; `null` while it waits.
  Settled? settled;

  /// The answer that is on its way.
  bool? sent;

  /// The last answer did not arrive, as far as is known. Another does no
  /// harm: the first to arrive counts.
  bool failed = false;
}

/// The turn was stopped.
class Stopped extends Entry {
  /// By the person.
  const Stopped(super.at);
}

/// The turn failed.
class Failed extends Entry {
  /// Because of [why].
  const Failed(super.at, this.why);

  /// The reason, as the assistant's program gives it.
  final String why;
}

/// Something the person should know, from the assistant's program and not
/// from the assistant.
class Notice extends Entry {
  /// It says [text].
  const Notice(super.at, this.text);

  /// The words.
  final String text;
}

/// A message that waits for the running turn to end.
typedef Waiting = ({String message, String text});

/// How far the person's words are.
enum Sending {
  /// On their way.
  now,

  /// The assistant's program has them.
  taken,

  /// The link broke before it answered, so it may have them. They are not
  /// said again by themselves: the assistant would do it twice.
  unsure,

  /// So it was, and the conversation has gone on without them: it shows
  /// something the person said later.
  missing,

  /// It does not have them.
  failed,
}

/// The person's words that the conversation does not show yet.
class Outgoing {
  /// [text], on its way to the conversation [log].
  Outgoing(this.text, this.log);

  /// The words.
  final String text;

  /// The conversation that was on the screen when the person said them; null
  /// where there was none yet. They are for no other: this device may have
  /// become someone else's since.
  final String? log;

  /// How far they are.
  Sending sending = Sending.now;

  /// What the assistant's program calls them, once it has them.
  String? message;

  /// Why they did not arrive, when they [Sending.failed].
  TinkerFault? fault;

  /// The conversation was read again since it became [Sending.unsure] whether
  /// they arrived, and does not show them. Before that, saying them again
  /// could have them done twice.
  bool looked = false;
  bool _looking = false;
}

/// The conversation, put together from the events of `docs/tinker.md` and
/// from what this view sent.
class Conversation {
  /// The most entries kept. The oldest go first.
  static const maxEntries = 2000;

  /// The refusal of someone who has no Tinker here, or no longer.
  static const _notLinked = 'not_linked';

  /// How many of the newest messages' names are remembered, to know a message
  /// whose reply comes after the event about it.
  static const _maxSeen = 64;

  /// How things stand.
  Link link = const Connecting();

  String? _log;
  int _newest = 0;
  int _history = 0;
  TinkerFault? _down;

  /// The name of the account whose Tinker this is, if the other side says it.
  String? get account => _account;
  String? _account;
  final _entries = ListQueue<Entry>();
  final _seen = ListQueue<String>();
  final List<Waiting> _waiting = [];
  final List<Asked> _questions = [];
  final List<Outgoing> _outgoing = [];

  /// How often everything was forgotten, to be read anew.
  int get reading => _reading;
  int _reading = 0;

  /// What was said and done, the oldest first. The number of the first is
  /// [first], and an entry keeps its number.
  Iterable<Entry> get entries => _entries;

  /// How many entries went, the oldest first, to keep [maxEntries].
  int get first => _first;
  int _first = 0;

  /// Whether there was more before the first of [entries].
  bool get letGo => _letGo || _first > 0;
  bool _letGo = false;

  /// The turn the assistant works on now.
  Ref? get running => _running;
  Ref? _running;

  /// The person asked for that turn to end, and it has not yet.
  bool stopping = false;

  /// The last such wish did not arrive, as far as is known.
  bool stopFailed = false;

  /// The messages that wait for that turn to end, in order.
  List<Waiting> get waiting => UnmodifiableListView(_waiting);

  /// The questions nobody answered yet, the oldest first.
  List<Asked> get questions => UnmodifiableListView(_questions);

  /// The person's words that the conversation does not show yet.
  List<Outgoing> get outgoing => UnmodifiableListView(_outgoing);

  /// Whether events from before the stream was opened are still coming in.
  bool get catchingUp => _newest < _history;

  /// Where to go on from: the log, and the newest event of it.
  ({String? log, int? since}) get place =>
      (log: _log, since: _log == null ? null : _newest);

  /// The first item of a stream that was opened from [place].
  void welcome(Map<Object?, Object?> welcome) {
    final log = _text(welcome['log']);
    final missed = _number(welcome['missed']);
    if (log != _log || missed != 0) _forget();
    _log = log;
    _account = switch (welcome['account']) {
      final String account when account.isNotEmpty => account,
      _ => null,
    };
    _letGo |= missed != 0;
    _history = _number(welcome['last']);
    // Whoever is welcomed has a Tinker: one taken back was given again.
    if (_down?.name == _notLinked) _down = null;
    // A `down` this stream had already does not come again.
    link = switch (_down) {
      null => const Up(),
      final fault => Down(fault),
    };
    for (final o in _outgoing) {
      o._looking = o.sending == Sending.unsure;
    }
    _look();
  }

  /// Once the conversation is read to its end, what it does not show is not
  /// in it.
  void _look() {
    if (catchingUp) return;
    for (final o in _outgoing.where((o) => o._looking)) {
      o.looked = o.sending == Sending.unsure;
      o._looking = false;
    }
  }

  /// Forgets what the other side said. The person's words that it does not
  /// show stay, and a name it gave them means nothing any more.
  void _forget() {
    for (final o in _outgoing) {
      if (o.sending == Sending.taken) o.sending = Sending.unsure;
      o.message = null;
    }
    _reading++;
    _log = _down = null;
    _newest = _history = 0;
    _entries.clear();
    _first = 0;
    _letGo = false;
    _runs(null);
    _waiting.clear();
    _questions.clear();
    _seen.clear();
  }

  Ref _ref(Object? name) => (log: _log ?? '', name: _text(name));

  void _runs(Ref? turn) {
    _running = turn;
    stopping = stopFailed = false;
  }

  /// Something happened in the conversation. What is not known is passed
  /// over.
  void happened(Map<Object?, Object?> event) {
    final n = _number(event['n']);
    if (n <= _newest) return;
    _newest = n;
    final at = _number(event['at']);
    final text = _text(event['text']);
    final cut = event['cut'] == true;
    switch (event['kind']) {
      case 'queued':
        final message = _text(event['message']);
        _arrived(message, text);
        _waiting.add((message: message, text: text));
      case 'turn':
        if (event['message'] case final String message) {
          _arrived(message, text);
          _waiting.removeWhere((w) => w.message == message);
          _push(PersonSaid(at, text));
        }
        _runs(_ref(event['turn']));
      case 'remark':
        _push(TinkerSaid(at, text, cut: cut));
      case 'doing':
        _push(
          Doing(at, _text(event['tool']), _text(event['detail']), cut: cut),
        );
      case 'refused':
        final why = _text(event['why']);
        final detail = _text(event['detail']);
        _push(Refused(at, _text(event['tool']), detail, why, cut: cut));
      case 'question':
        final asked = Asked(
          at,
          _ref(event['question']),
          _ref(event['turn']),
          _text(event['tool']),
          _text(event['detail']),
          cut: cut,
        );
        _questions.add(asked);
        _push(asked);
      case 'answered':
        settle(_ref(event['question']), switch (event['answer']) {
          'allow' => Settled.allow,
          'deny' => Settled.deny,
          _ => Settled.gone,
        });
      case 'ended':
        final turn = _ref(event['turn']);
        // `gone` is said of a question whose turn ended; one it was not said
        // of would keep a card on the screen for good.
        for (final q in _questions.where((q) => q.turn == turn).toList()) {
          settle(q.id, Settled.gone);
        }
        if (text.isNotEmpty) _push(TinkerSaid(at, text, cut: cut));
        if (event['how'] == 'stopped') _push(Stopped(at));
        if (event['how'] == 'failed') _push(Failed(at, _text(event['why'])));
        if (_running == turn) _runs(null);
      case 'down':
        final fault = TinkerFault(_text(event['error']), _text(event['why']));
        if (fault.name == _notLinked) _takenAway();
        // Taken back before this stream was opened, and given again.
        final past = fault.name == _notLinked && n <= _history;
        _down = past ? null : fault;
        link = past ? const Up() : Down(fault);
      case 'up':
        _down = null;
        link = const Up();
      case 'notice':
        _push(Notice(at, text));
    }
    _look();
  }

  /// Whether the person has no Tinker here, or no longer.
  bool get notLinked => switch (link) {
    Down(fault: TinkerFault(name: _notLinked)) => true,
    _ => false,
  };

  /// The person's Tinker was taken back. Nothing that waited for it will
  /// come of it, not even when they link it again.
  void _takenAway() {
    for (final question in _questions.toList()) {
      settle(question.id, Settled.gone);
    }
    _waiting.clear();
    _runs(null);
  }

  /// A stream was refused, or ended, because of [fault].
  void refused(TinkerFault fault) {
    link = Down(fault);
    if (notLinked) _takenAway();
  }

  /// [question] waits no longer.
  void settle(Ref question, Settled how) {
    _questions.removeWhere((q) => q.id == question);
    for (final entry in _entries.whereType<Asked>()) {
      if (entry.id == question) entry.settled = how;
    }
  }

  void _push(Entry entry) {
    _entries.add(entry);
    if (_entries.length > maxEntries) {
      _entries.removeFirst();
      _first++;
    }
  }

  /// The conversation shows [message], so it is no longer on its way.
  void _arrived(String message, String text) {
    if (_seen.contains(message)) return;
    var mine = _outgoing.indexWhere((o) => o.message == message);
    // The event can be here before the reply is, and after a break the reply
    // never comes.
    if (mine < 0) {
      mine = _outgoing.indexWhere(
        (o) =>
            o.text == text &&
            (o.sending == Sending.now || o.sending == Sending.unsure),
      );
    }
    if (mine >= 0) {
      _outgoing.removeAt(mine);
      // Messages are shown in the order they were taken, so one said before
      // this comes no more.
      for (final o in _outgoing.take(mine)) {
        if (o.sending == Sending.unsure) o.sending = Sending.missing;
      }
    }
    _seen.add(message);
    if (_seen.length > _maxSeen) _seen.removeFirst();
  }

  /// The person said [text], and it is on its way.
  Outgoing saying(String text) {
    final words = Outgoing(text, _log);
    _outgoing.add(words);
    return words;
  }

  /// The other side has [words], and calls them [message].
  void taken(Outgoing words, String message) {
    if (_seen.contains(message)) return dismiss(words);
    words
      ..sending = Sending.taken
      ..message = message;
  }

  /// [words] did not arrive because of [fault], or, without one, perhaps did.
  void lost(Outgoing words, [TinkerFault? fault]) => words
    ..sending = fault == null ? Sending.unsure : Sending.failed
    ..fault = fault;

  /// Takes [words] away, such as when they go back into the field they were
  /// typed in.
  void dismiss(Outgoing words) => _outgoing.remove(words);
}

String _text(Object? value) => value is String ? value : '';

int _number(Object? value) => value is int ? value : 0;
