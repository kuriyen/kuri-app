import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';

/// The least shell there is, to hold the interfaces to their word.
class LeastShell extends StatefulWidget {
  const LeastShell({
    super.key,
    required this.apps,
    required this.who,
    required this.backend,
    this.addresses = const {},
    this.openPage,
  });

  final List<Entry> apps;

  /// Where the home says the apps that run elsewhere are.
  final Map<String, Uri> addresses;
  final void Function(Uri page)? openPage;
  final Who who;
  final Backend backend;

  @override
  State<LeastShell> createState() => LeastShellState();
}

class LeastShellState extends State<LeastShell> {
  final _hosts = <String, _AppHost>{};
  final _running = <String, Running>{};
  final kept = <(String, String, String), String>{};
  final notices = <(String, String), Notice>{};
  final badges = <String, int>{};
  var _trail = <(String, String)>[];
  String? smallApp;
  String? _me;
  late final StreamSubscription<Dot?> _changes;

  @override
  void initState() {
    super.initState();
    _changes = widget.who.changes.listen((dot) {
      if (dot?.id == _me) return;
      _end();
      _me = dot?.id;
      if (_me != null) _begin();
      setState(() {});
    });
  }

  void _begin() {
    final here = widget.apps.whereType<KuriApp>();
    _trail = [(here.first.id, '')];
    for (final app in here) {
      final host = _hosts[app.id] = _AppHost(this, app, _me!);
      _running[app.id] = app.start(
        Shell(
          who: widget.who,
          backend: _Declared(widget.backend, app.contracts),
          host: host,
        ),
      );
    }
    _tell();
  }

  void _end() {
    for (final r in _running.values) {
      r.stop();
    }
    _running.clear();
    _hosts.clear();
    notices.clear();
    badges.clear();
    smallApp = null;
  }

  @override
  void dispose() {
    _changes.cancel();
    _end();
    super.dispose();
  }

  (String, String) get at => _trail.last;

  void to(String app, String place, {bool replace = false}) => setState(() {
    if (replace) _trail.removeLast();
    _trail.add((app, place));
    _tell();
  });

  void back() => setState(() {
    if (_trail.length > 1) _trail.removeLast();
    _tell();
  });

  void _tell() {
    final (app, place) = at;
    _hosts[app]!.place.value = place;
    for (final h in _hosts.values) {
      h.seen.value = h.app.id == app || h.app.id == smallApp;
    }
  }

  Iterable<Entry> get listed => widget.apps.where(
    (a) => switch (a) {
      KuriApp() => true,
      Elsewhere() => widget.addresses.containsKey(a.id),
    },
  );

  bool openEntry(String id, [String? place]) {
    if (widget.addresses[id] case final page?) {
      widget.openPage!(page.replace(fragment: place));
      return true;
    }
    if (!_hosts.containsKey(id)) return false;
    to(id, place ?? _hosts[id]!.place.value);
    return true;
  }

  void press(Notice n, String app) => to(app, n.place);

  bool get loses => _running.values.any((r) => r.loses);

  Future<bool> settle() async => (await Future.wait([
    for (final r in _running.values) r.settle(),
  ])).every((ok) => ok);

  bool _form(_AppHost host, WindowForm form) {
    final small = form == WindowForm.small;
    if (small && (!host.app.small || MediaQuery.sizeOf(context).width < 600)) {
      return false;
    }
    setState(() {
      host.form.value = form;
      smallApp = small ? host.app.id : null;
      if (small && at.$1 == host.app.id) back();
      _tell();
    });
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (_me == null) return const Text('nobody here');
    final lang = Localizations.localeOf(context).toLanguageTag();
    return Column(
      children: [
        for (final app in listed)
          TextButton(
            onPressed: () => openEntry(app.id),
            child: Text(app.names[lang] ?? app.names['en']!),
          ),
        Expanded(
          child: Builder(key: ValueKey(at.$1), builder: _running[at.$1]!.page),
        ),
        if (smallApp case final id?)
          SizedBox(height: 100, child: Builder(builder: _running[id]!.small)),
      ],
    );
  }
}

/// A backend that answers only for the contracts an app said it uses.
final class _Declared implements Backend {
  _Declared(this._all, this._contracts);

  final Backend _all;
  final Set<String> _contracts;

  Backend _for(String contract) => _contracts.contains(contract)
      ? _all
      : throw BackendError('undeclared', message: contract);

  @override
  Future<Object?> call(String contract, String method, [Object? args]) async =>
      _for(contract).call(contract, method, args);

  @override
  Stream<Event> open(String c, String m, {Object? args, String? from}) =>
      _for(c).open(c, m, args: args, from: from);

  @override
  Transfer upload(
    String contract,
    String method,
    Stream<List<int>> bytes, {
    required String name,
    required String type,
    required int length,
    Object? args,
  }) => _for(contract).upload(
    contract,
    method,
    bytes,
    name: name,
    type: type,
    length: length,
    args: args,
  );

  @override
  Future<Download> download(
    String contract,
    String method, [
    Object? args,
  ]) async => _for(contract).download(contract, method, args);
}

final class _AppHost implements Host {
  _AppHost(this._shell, this.app, this._account);

  final LeastShellState _shell;
  final KuriApp app;
  final String _account;

  @override
  final ValueNotifier<String> place = ValueNotifier('');
  @override
  final ValueNotifier<bool> seen = ValueNotifier(false);
  @override
  final ValueNotifier<WindowForm> form = ValueNotifier(WindowForm.normal);

  @override
  void go(String place, {bool replace = false}) =>
      _shell.to(app.id, place, replace: replace);
  @override
  void back() => _shell.back();
  @override
  bool has(String id) => _shell.listed.any((a) => a.id == id);
  @override
  Future<bool> open(String id, [String place = '']) async =>
      _shell.openEntry(id, place);

  @override
  Future<bool> ask(WindowForm form) async => _shell._form(this, form);
  @override
  void notify(Notice notice) {
    if (!seen.value) _shell.notices[(app.id, notice.id)] = notice;
  }

  @override
  void withdraw(String id) => _shell.notices.remove((app.id, id));
  @override
  void badge(int count) => _shell.badges[app.id] = count;
  @override
  String get zone => 'UTC';
  @override
  Future<String?> kept(String key) async =>
      _shell.kept[(app.id, _account, key)];
  @override
  Future<void> keep(String key, String? value) async => value == null
      ? _shell.kept.remove((app.id, _account, key))
      : _shell.kept[(app.id, _account, key)] = value;
  @override
  Future<List<PickedFile>> pickFiles({
    bool many = true,
    List<String> kinds = const [],
  }) async => const [];
  @override
  final ValueNotifier<bool> dragged = ValueNotifier(false);
  @override
  Stream<List<PickedFile>> get dropped => const Stream.empty();
  @override
  Stream<List<PickedFile>> get pasted => const Stream.empty();
  @override
  Future<bool> saveFile(
    String n,
    String t,
    Stream<List<int>> bytes, {
    int? length,
  }) async {
    await bytes.drain<void>();
    return true;
  }

  @override
  void openLink(Uri link) {}
  @override
  Future<Fetched> fetch(Uri url, {Map<String, String> headers = const {}}) {
    if (!app.outside.contains(url.origin)) {
      throw BackendError('undeclared', message: url.origin);
    }
    return Future.value(const Fetched(200, ''));
  }
}
