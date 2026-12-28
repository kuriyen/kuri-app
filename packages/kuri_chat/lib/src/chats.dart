// The conversations of the one here, kept as they change: the list, what is
// not read, and what to tell them of while they look elsewhere.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'api.dart';
import 'blocks.dart';
import 'names.dart';
import 'talk.dart';

/// Whether the same may work if it is asked again.
bool mayPass(BackendError e) =>
    e.offline ||
    const {
      'storage',
      'unavailable',
      'rate_limited',
      'timeout',
    }.contains(e.code);

/// How long to wait before the [n]th try again, from 1.
Duration waitOf(int n) =>
    Duration(seconds: (1 << (n - 1).clamp(0, 5)).clamp(1, 30));

/// What was being written, and not sent.
final class Draft {
  const Draft(this.text, [this.called = const []]);

  static const none = Draft('');

  /// None where [kept] is not one.
  factory Draft.read(String? kept) {
    try {
      if (jsonDecode(kept ?? '') case {
        'text': final String text,
        'called': final List<Object?> called,
      }) {
        return Draft(text, [
          for (final c in called)
            if (c case {'name': final String name})
              (
                name: name,
                dot: switch (c['dot']) {
                  final String dot => dot,
                  _ => null,
                },
              ),
        ]);
      }
    } on FormatException {
      // Another version's, or cut short.
    }
    return none;
  }

  final String text;
  final List<Called> called;

  bool get isEmpty => text.trim().isEmpty;

  String get kept => jsonEncode({
    'text': text,
    'called': [
      for (final c in called) {'name': c.name, 'dot': c.dot},
    ],
  });
}

class Chats extends ChangeNotifier {
  Chats(
    Shell shell, {
    this.patience = const Duration(seconds: 4),
    this.rest = const Duration(milliseconds: 500),
    this.now = DateTime.now,
  }) : client = ChatClient(shell.backend),
       host = shell.host,
       names = Names(shell.who);

  final ChatClient client;
  final Host host;
  final Names names;

  /// How long chat may take to say that it listens before the list is asked
  /// for all the same: that says what is wrong.
  final Duration patience;

  /// The time, which a test sets.
  final DateTime Function() now;

  /// How long what is written has to rest before it is kept.
  final Duration rest;

  final _all = <String, Conversation>{};
  final _talks = <String, Talk>{};
  StreamSubscription<ChatEvent>? _following;
  Timer? _late;
  Timer? _again;
  int _tries = 0;
  bool _done = false;

  /// Whether the list was read.
  bool get loaded => _loaded;
  bool _loaded = false;

  /// Why the list could not be read, or is not kept up any more.
  BackendError? get trouble => _stopped ?? _trouble;
  BackendError? _trouble;

  /// Why following ended, once it did for good.
  BackendError? _stopped;

  /// Where the list goes on.
  String? _next;
  bool get hasMore => _next != null;
  bool _loadingMore = false;
  bool get loadingMore => _loadingMore;

  /// The last active first.
  List<Conversation> get conversations =>
      _sorted ??= [..._all.values]
        ..sort((a, b) {
          final later = b.active.compareTo(a.active);
          return later != 0 ? later : a.id.compareTo(b.id);
        });
  List<Conversation>? _sorted;

  Conversation? operator [](String id) => _all[id];

  /// The direct conversation with [dot], if it is among those read so far.
  Conversation? withDot(String dot) {
    for (final c in _all.values) {
      if (c.isGroup) continue;
      if (otherOf(c) == dot) return c;
    }
    return null;
  }

  /// Whom a direct conversation is with; oneself, for one's notes.
  String otherOf(Conversation c) =>
      c.members.where((m) => !names.isMe(m)).firstOrNull ??
      c.members.firstOrNull ??
      '';

  String titleOf(Conversation c) => c.isGroup ? c.name : names.of(otherOf(c));

  int get unread => _all.values.fold(0, (n, c) => n + c.unread);

  /// Begins to follow, or begins again after it ended.
  void start() {
    if (_done) return;
    unawaited(_following?.cancel());
    _anew?.cancel();
    _stopped = null;
    _following = client.follow().listen(_heard, onError: _ended);
    _late?.cancel();
    _late = Timer(patience, () {
      if (!_loaded) unawaited(refresh());
    });
    notifyListeners();
  }

  /// The person looks here again.
  void look() {
    if (_stopped != null) start();
  }

  void _heard(ChatEvent event) {
    if (event is! Ready) _over = 0;
    switch (event) {
      case Ready():
        _late?.cancel();
        unawaited(refresh());
      case Changed(:final conversation):
        for (final touched in _reading) {
          touched.add(conversation.id);
        }
        _tell(_all[conversation.id], conversation);
        _put(conversation);
      case Left(:final conversation):
        for (final touched in _reading) {
          touched.add(conversation);
        }
        drop(conversation);
    }
  }

  /// How often in a row it ended with no more heard than that it began.
  int _over = 0;
  Timer? _anew;

  void _ended(Object e) {
    if (e is! BackendError) throw e;
    unawaited(_following?.cancel());
    _following = null;
    if (e.code == 'resume_expired') {
      // What is here may never have been.
      _all.clear();
      _told.clear();
      _sorted = null;
      _loaded = false;
      _next = null;
      for (final talk in _talks.values) {
        talk.forget();
      }
      // At once, but not round and round.
      if (_over++ == 0) return start();
      _anew = Timer(waitOf(_over - 1), start);
      return;
    }
    _stopped = e;
    notifyListeners();
  }

  /// For each answer on its way, the conversations told of since it was asked
  /// for: what was told is as new as the answer, or newer.
  final _reading = <Set<String>>{};
  int _asked = 0;

  Future<({List<Conversation> conversations, String? next})?> _read(
    String? after,
  ) async {
    final touched = <String>{};
    _reading.add(touched);
    try {
      final page = await client.list(after: after);
      if (_done) return null;
      return (
        conversations: [
          for (final c in page.conversations)
            if (!touched.contains(c.id)) c,
        ],
        next: page.next,
      );
    } finally {
      _reading.remove(touched);
    }
  }

  /// Reads the list from its start.
  Future<void> refresh() async {
    final mine = ++_asked;
    _again?.cancel();
    try {
      final page = await _read(null);
      if (page == null || mine != _asked) return;
      _loaded = true;
      _trouble = null;
      _tries = 0;
      _next = page.next;
      // Someone may be called something else by now.
      names.again();
      page.conversations.forEach(_put);
      notifyListeners();
    } on BackendError catch (e) {
      if (_done || mine != _asked) return;
      _trouble = e;
      if (mayPass(e)) _again = Timer(e.retryAfter ?? waitOf(++_tries), refresh);
      notifyListeners();
    }
  }

  /// Reads the next of the list.
  Future<void> more() async {
    final after = _next;
    if (after == null || _loadingMore) return;
    final mine = _asked;
    _loadingMore = true;
    notifyListeners();
    try {
      final page = await _read(after);
      if (page == null || mine != _asked) return;
      _next = page.next;
      page.conversations.forEach(_put);
    } on BackendError {
      // Asked for again when the end of the list is next in sight.
    } finally {
      _loadingMore = false;
      if (!_done) notifyListeners();
    }
  }

  /// Takes [c] for how the conversation is now.
  void _put(Conversation c) {
    if (_done) return;
    _all[c.id] = c;
    _sorted = null;
    if (c.unread == 0) host.withdraw(c.id);
    host.badge(unread);
    _talks[c.id]?.moved(c);
    notifyListeners();
  }

  /// As the answer to something asked here, which may be older by now than
  /// what was told since it was asked.
  Future<Conversation> asked(Future<Conversation> Function() ask) async {
    final touched = <String>{};
    _reading.add(touched);
    try {
      final c = await ask();
      if (!touched.contains(c.id)) _put(c);
      return _all[c.id] ?? c;
    } finally {
      _reading.remove(touched);
    }
  }

  void drop(String id) {
    if (_all.remove(id) == null) return;
    _sorted = null;
    host
      ..withdraw(id)
      ..badge(unread);
    _talks.remove(id)?.left();
    notifyListeners();
  }

  /// What a message says, in one line. The page sets it in its language.
  String Function(Conversation c, Message m) preview = (c, m) => '';

  /// The last message the person is told of in each.
  final _told = <String, String>{};

  void _tell(Conversation? before, Conversation now) {
    final last = now.last;
    if (last == null ||
        last.recalled ||
        now.unread == 0 ||
        now.unread <= (before?.unread ?? 0) ||
        names.isMe(last.by)) {
      return;
    }
    _told[now.id] = last.id;
    unawaited(_notify(now, last));
  }

  Future<void> _notify(Conversation c, Message m) async {
    await names.all([m.by, otherOf(c)]);
    // Read meanwhile, here or elsewhere, or more was said.
    if (_done || (_all[c.id]?.unread ?? 0) == 0 || _told[c.id] != m.id) return;
    host.notify(
      Notice(
        id: c.id,
        title: titleOf(c),
        body: preview(c, m),
        place: 'c/${c.id}',
      ),
    );
  }

  /// The conversation at work. It goes on sending what was written in it
  /// after the person has gone to another.
  Talk talk(Conversation c) => _talks[c.id] ??= Talk(this, c);

  Future<Conversation> begin(String dot) => asked(() => client.direct(dot));

  Future<Conversation> beginGroup(String name, List<String> members) {
    final id = newId();
    return asked(() => client.group(id: id, name: name, members: members));
  }

  // What was being written, by conversation.

  final _drafts = <String, Draft>{};
  final _resting = <String, Timer>{};

  Future<Draft> draft(String key) async =>
      _drafts[key] ??= Draft.read(await host.kept('draft/$key'));

  /// Whether [key] has something written and not sent, of those read here.
  bool hasDraft(String key) => !(_drafts[key]?.isEmpty ?? true);

  /// What is written there, in one line.
  String draftOf(String key) => _drafts[key]?.text.trim() ?? '';

  void setDraft(String key, Draft draft) {
    if (_done) return;
    final had = hasDraft(key);
    _drafts[key] = draft;
    _resting[key]?.cancel();
    _resting[key] = Timer(rest, () => unawaited(_keep(key)));
    if (had != hasDraft(key)) notifyListeners();
  }

  Future<void> _keep(String key) async {
    _resting.remove(key)?.cancel();
    final draft = _drafts[key] ?? Draft.none;
    await host.keep('draft/$key', draft.isEmpty ? null : draft.kept);
  }

  /// Whether something written has not reached the home.
  bool get sending => _talks.values.any((t) => t.unsent.isNotEmpty);

  /// Keeps what was being written, and waits a while for what is being sent.
  Future<bool> settle({Duration patience = const Duration(seconds: 5)}) async {
    await Future.wait([
      for (final key in [..._resting.keys]) _keep(key),
    ]);
    const step = Duration(milliseconds: 50);
    for (
      var left = patience;
      left > Duration.zero &&
          _talks.values.any((t) => t.unsent.any((u) => u.failed == null));
      left -= step
    ) {
      await Future<void>.delayed(step);
    }
    return !sending;
  }

  void stop() {
    if (_done) return;
    for (final key in [..._resting.keys]) {
      unawaited(_keep(key));
    }
    _done = true;
    _late?.cancel();
    _again?.cancel();
    _anew?.cancel();
    unawaited(_following?.cancel());
    for (final talk in _talks.values) {
      talk.stop();
    }
    names.dispose();
    dispose();
  }

  bool get done => _done;
}
