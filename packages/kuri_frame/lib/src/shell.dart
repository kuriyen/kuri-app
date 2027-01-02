// The shell: the home's apps as tabs of one page. It starts them for whoever
// is here, shows one at a time, and gives each a Host of its own. What the
// two owe each other is in packages/kuri_shell.

import 'dart:async';
import 'dart:math' show max, min;

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart' show narrowWidth;

import 'device.dart';
import 'trail.dart';
import 'words.dart';

/// The shell's own settings, in addresses and in the row of tabs.
const settingsId = 'settings';

/// Beside what the shell keeps for itself on this device: the app shown last.
const _lastKey = 'kuri.last';

/// Whether [app] is one the shell can start at.
bool _starts(Entry app) => app is KuriApp;

/// The trail of a shell with [apps] on [device]: from the address, or the app
/// this device was in last, or [start]. Without [settings] the shell has none.
Trail trailOf(
  List<Entry> apps,
  Device device, {
  required String start,
  bool settings = true,
}) {
  bool has(String id) =>
      id == settingsId && settings || apps.any((a) => a.id == id && _starts(a));
  final last = device.read(_lastKey);
  return Trail(
    device.history,
    start: last != null && has(last) ? last : start,
    has: has,
  );
}

/// What whoever mounts a [HomeShell] asks of it before the person goes: signs
/// out, takes another account, or loads a new version.
final class ShellExit {
  Map<String, Running> _running = const {};

  /// The apps that would lose something if they were stopped now, by id.
  Set<String> get losing => {
    for (final MapEntry(key: id, value: app) in _running.entries)
      if (app.loses) id,
  };

  /// Has every app save what it can, and answers whether nothing would be
  /// lost then. On a no, ask the person.
  Future<bool> settle() async {
    final settled = await Future.wait([
      for (final app in _running.values) app.settle(),
    ]);
    return settled.every((nothingLost) => nothingLost);
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.apps,
    required this.who,
    required this.backend,
    required this.device,
    required this.trail,
    this.settings,
    this.beside = const [],
    this.addresses = const {},
    this.unlisted = const {},
    this.exit,
  });

  final List<Entry> apps;

  /// Where the home says the apps are that run elsewhere.
  final Map<String, Uri> addresses;

  /// The apps of [apps] that have a tab only while the person is in them: an
  /// address leads there, and nothing here says so.
  final Set<String> unlisted;

  final ShellExit? exit;

  final Who who;

  /// The services as an account reaches them, asked for once when it comes:
  /// what its apps still send after another came goes out as theirs.
  final Backend Function(Dot me) backend;
  final Device device;
  final Trail trail;

  /// The shell's own part of the settings; each app's follows it. With
  /// neither there is no tab for them.
  final WidgetBuilder? settings;

  /// What stands under the tabs where they are in a column.
  final List<Widget> beside;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _hosts = <String, _AppHost>{};
  final _running = <String, Running>{};
  final _badges = <String, int>{};
  final _notices = <(String, String), Notice>{};

  /// The one of them that Flutter has.
  ((String, String), ScaffoldFeatureController<SnackBar, SnackBarClosedReason>)?
  _inFront;

  /// Whose row it stands in.
  ScaffoldMessengerState? _messenger;

  /// Whether [_inFront] is there to be read. What an app says by itself may be
  /// before it.
  bool _seen = false;

  /// Whether [_inFront] goes as soon as it can be sent away.
  bool _over = false;

  /// Runs while the page is in sight and [_inFront] is there to be read.
  Timer? _reads;
  Dot? _me;

  /// Counts the accounts there were: the apps of another are other apps.
  int _account = 0;
  late final StreamSubscription<Dot?> _changes;
  late final StreamSubscription<List<PickedFile>> _dropped;

  /// The apps shown so far, which are kept as they were left; the others are
  /// not built until they are.
  final _shown = <String>{};

  /// So that an app keeps its state when the shell changes shape around it,
  /// from tabs beside it to tabs under it.
  final _body = GlobalKey();

  Device get _device => widget.device;
  Spot get _at => widget.trail.at;

  @override
  void initState() {
    super.initState();
    _changes = widget.who.changes.listen(_here);
    // Whoever is here now is not waited for: the page is drawn with them.
    _here(widget.who.me);
    widget.trail.addListener(_moved);
    _device.visible
      ..addListener(_tell)
      ..addListener(_read);
    _device.dragged.addListener(_tell);
    _dropped = _device.dropped.listen((files) => _hosts[_at.app]?.drop(files));
    _device
      ..takes = (() => _hosts[_at.app]?.takesDrops ?? false)
      ..pastes = ((files) => _hosts[_at.app]?.paste(files) ?? false)
      ..loses = () => _running.values.any((app) => app.loses);
    widget.exit?._running = _running;
  }

  @override
  void dispose() {
    _device
      ..takes = null
      ..pastes = null
      ..loses = null;
    unawaited(_dropped.cancel());
    unawaited(_changes.cancel());
    widget.trail.removeListener(_moved);
    _device.visible
      ..removeListener(_tell)
      ..removeListener(_read);
    _reads?.cancel();
    _device.dragged.removeListener(_tell);
    _end();
    super.dispose();
  }

  void _here(Dot? dot) {
    final before = _me;
    _me = dot;
    if (dot?.id == before?.id) return;
    if (dot != null && before != null && before.standsIn) {
      // The same person, whom the home has named now: what they have open
      // stays as it is, and what is kept from here on is under their name.
      for (final host in _hosts.values) {
        host.account = dot.id;
      }
      if (mounted) setState(() {});
      return;
    }
    final another = before != null;
    // Not asked to settle: the home takes what this device says as the next
    // one's already, and would write the place of the one before as theirs.
    _end();
    _account++;
    // What the one before looked at is not the next one's to see.
    if (another) widget.trail.go((app: _at.app, place: ''), replace: true);
    if (dot != null) {
      final backend = widget.backend(dot);
      for (final app in widget.apps.whereType<KuriApp>()) {
        final host = _hosts[app.id] = _AppHost(this, app, dot.id);
        _running[app.id] = app.start(
          Shell(
            who: widget.who,
            backend: _Declared(backend, app.contracts),
            host: host,
          ),
        );
      }
      _tell();
    }
    if (another && mounted) setState(() {});
  }

  void _end() {
    // Not at once: the tree may be going away just now.
    if (_closeMore case final close?) scheduleMicrotask(close);
    _notices.clear();
    _reads?.cancel();
    if (_inFront != null) {
      // The next one sees none of it, not even one that waits its turn.
      _inFront = null;
      _messenger!.clearSnackBars();
    }
    for (final app in _running.values) {
      app.stop();
    }
    for (final host in _hosts.values) {
      host.end();
    }
    _running.clear();
    _hosts.clear();
    _badges.clear();
    _shown.clear();
  }

  void _moved() {
    _device.write(_lastKey, _at.app);
    _tell();
    setState(() {});
  }

  /// Tells each app what it may see of where the person is.
  void _tell() {
    final (:app, :place) = _at;
    _hosts[app]?.place.value = place;
    for (final host in _hosts.values) {
      host.seen.value = host.app.id == app && _device.visible.value;
      host.dragged.value = host.seen.value && _device.dragged.value;
      if (host.seen.value) _withdraw((key) => key.$1 == host.app.id);
    }
  }

  /// The apps there are: one elsewhere only where the home has it.
  List<Entry> get _apps => [
    for (final app in widget.apps)
      if (app is KuriApp || widget.addresses.containsKey(app.id)) app,
  ];

  /// Those of them that have a tab now.
  List<Entry> get _listed => [
    for (final app in _apps)
      if (app.id == _at.app || !widget.unlisted.contains(app.id)) app,
  ];

  bool get _hasSettings =>
      widget.settings != null ||
      widget.apps.any((app) => app is KuriApp && app.settings);

  /// Opens the app [id], at [place] or, without one, where it was left.
  bool _open(String id, [String? place]) {
    if (widget.addresses[id] case final page?
        when widget.apps.any((a) => a.id == id && a is Elsewhere)) {
      // Behind a `/`, as the shell's own places are: what follows the `#`
      // without one is a pairing ticket to a page of the home, and an app
      // here must not be able to hand it one.
      _device.openLink(
        page.replace(fragment: (place ?? '').isEmpty ? null : '/$place'),
      );
      return true;
    }
    final host = _hosts[id];
    if (host == null && !(id == settingsId && _hasSettings)) return false;
    widget.trail.go((app: id, place: place ?? host?.place.value ?? ''));
    return true;
  }

  void _notify(KuriApp app, Notice notice) {
    if (!mounted) return;
    final key = (app.id, notice.id);
    if (_inFront?.$1 == key) {
      // What is new of it comes in its place.
      final others = {..._notices}..remove(key);
      _notices
        ..clear()
        ..[key] = notice
        ..addAll(others);
      return _sendAway();
    }
    _notices[key] = notice;
    _next();
  }

  /// Shows the first that waits, if none is shown. Flutter is given one at a
  /// time: of several it can send away the one in front alone.
  void _next() {
    if (!mounted || _inFront != null || _notices.isEmpty) return;
    final MapEntry(:key, value: notice) = _notices.entries.first;
    final shown = (_messenger = ScaffoldMessenger.of(context)).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 400,
        // Its time is [_read]'s.
        persist: true,
        onVisible: () {
          _seen = true;
          _over ? _sendAway() : _read();
        },
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(notice.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (notice.body.isNotEmpty)
              Text(notice.body, maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
        ),
        action: SnackBarAction(
          label: ShellWords.of(context).open,
          onPressed: () => _open(key.$1, notice.place),
        ),
      ),
    );
    _inFront = (key, shown);
    _seen = _over = false;
    shown.closed.whenComplete(() {
      if (_inFront?.$2 != shown) return;
      // Another may have come in its place.
      if (_notices[key] == notice) _notices.remove(key);
      _inFront = null;
      _reads?.cancel();
      _next();
    });
  }

  /// A notice goes after 8 seconds, and the next is seen; but not while the page
  /// is out of sight, where nobody has read it. Who hears the page takes longer
  /// to come to it, and sends it away by hand.
  void _read() {
    _reads?.cancel();
    if (_inFront == null || !_seen || !_device.visible.value) return;
    _reads = Timer(const Duration(seconds: 8), () {
      if (!MediaQuery.accessibleNavigationOf(context)) _sendAway();
    });
  }

  /// Not before it is seen: Flutter would send away what is before it.
  void _sendAway() => _seen ? _inFront?.$2.close() : _over = true;

  void _withdraw(bool Function((String, String) key) which) {
    _notices.removeWhere((key, _) => which(key));
    if (_inFront case (final front, _) when which(front)) _sendAway();
  }

  void _badge(String app, int count) => setState(() => _badges[app] = count);

  static String _name(BuildContext context, Entry app) =>
      app.names[Localizations.localeOf(context).languageCode] ??
      app.names['en']!;

  Widget _icon(Entry app) {
    final count = _badges[app.id] ?? 0;
    return Badge.count(
      count: count,
      isLabelVisible: count > 0,
      child: Icon(app.icon),
    );
  }

  Widget _page(String id) => id == settingsId
      ? _Settings(
          own: widget.settings,
          apps: {
            for (final app in widget.apps.whereType<KuriApp>())
              if (app.settings && _running.containsKey(app.id))
                _name(context, app): _running[app.id]!.settings,
          },
        )
      : Builder(builder: _running[id]!.page);

  /// Closes the sheet of [_more], while there is one: it is not part of the
  /// page and would be there without it, and for whoever comes next.
  VoidCallback? _closeMore;

  /// Those there is no room for under the page: chosen from a sheet.
  Future<void> _more(List<Entry> rest) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        _closeMore = () {
          if (!context.mounted) return;
          final sheet = ModalRoute.of(context)!;
          if (sheet.isActive) Navigator.of(context).removeRoute(sheet);
        };
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final app in rest)
                ListTile(
                  leading: _icon(app),
                  title: Text(_name(context, app)),
                  selected: app.id == _at.app,
                  onTap: () => Navigator.pop(context, app.id),
                ),
              if (_hasSettings)
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: Text(ShellWords.of(context).settings),
                  selected: _at.app == settingsId,
                  onTap: () => Navigator.pop(context, settingsId),
                ),
            ],
          ),
        );
      },
    );
    _closeMore = null;
    if (chosen != null && mounted) _open(chosen);
  }

  /// The tabs under the page, no more of them than there is room for.
  Widget _under(
    BuildContext context,
    double width,
    List<Entry> listed,
    int selected,
    ValueChanged<int> select,
  ) {
    final all = listed.length + (_hasSettings ? 1 : 0);
    final room = max(2, width ~/ _tabWidth);
    final shown = all > room ? room - 1 : all;
    final rest = listed.skip(shown).toList();
    final waiting = rest.fold(0, (n, app) => n + (_badges[app.id] ?? 0));
    return NavigationBar(
      selectedIndex: min(selected, shown == all ? all - 1 : shown),
      onDestinationSelected: (i) =>
          i < shown ? select(i) : unawaited(_more(rest)),
      destinations: [
        for (final app in listed.take(shown))
          NavigationDestination(icon: _icon(app), label: _name(context, app)),
        if (shown < all)
          NavigationDestination(
            icon: Badge.count(
              count: waiting,
              isLabelVisible: waiting > 0,
              child: const Icon(Icons.more_horiz),
            ),
            label: ShellWords.of(context).more,
          )
        else if (_hasSettings)
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            label: ShellWords.of(context).settings,
          ),
      ],
    );
  }

  /// What a tab under the page needs for its name to be read.
  static const _tabWidth = 64;

  @override
  Widget build(BuildContext context) {
    if (_me == null) return const SizedBox.shrink();
    final listed = _listed;
    final at = _at.app;
    _shown.add(at);
    // Read out as one, so that nothing beside the app moves what is in it.
    final body = Semantics(
      container: true,
      explicitChildNodes: true,
      child: Stack(
        key: _body,
        children: [
          for (final id in [
            for (final app in widget.apps)
              if (app is KuriApp) app.id,
            settingsId,
          ])
            Offstage(
              // Another account's apps are other apps.
              key: ValueKey((_account, id)),
              offstage: id != at,
              child: TickerMode(
                enabled: id == at,
                child: _shown.contains(id)
                    ? _page(id)
                    : const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    );
    final selected = at == settingsId
        ? listed.length
        : listed.indexWhere((a) => a.id == at);
    void select(int i) => _open(i == listed.length ? settingsId : listed[i].id);

    // One alone needs no tabs.
    if (listed.length + (_hasSettings ? 1 : 0) < 2) {
      return SafeArea(child: body);
    }
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < narrowWidth) {
          return Column(
            children: [
              Expanded(child: SafeArea(bottom: false, child: body)),
              _under(context, box.maxWidth, listed, selected, select),
            ],
          );
        }
        return SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: selected,
                labelType: NavigationRailLabelType.all,
                scrollable: true,
                onDestinationSelected: select,
                trailing: Column(children: widget.beside),
                destinations: [
                  for (final app in listed)
                    NavigationRailDestination(
                      icon: _icon(app),
                      label: Text(_name(context, app)),
                    ),
                  if (_hasSettings)
                    NavigationRailDestination(
                      icon: const Icon(Icons.settings_outlined),
                      label: Text(ShellWords.of(context).settings),
                    ),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          ),
        );
      },
    );
  }
}

/// The shell's settings, then each app's own under its name.
class _Settings extends StatelessWidget {
  const _Settings({required this.own, required this.apps});

  final WidgetBuilder? own;
  final Map<String, WidgetBuilder> apps;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          ?own?.call(context),
          for (final MapEntry(key: name, value: settings) in apps.entries) ...[
            const SizedBox(height: 32),
            Text(name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            settings(context),
          ],
        ],
      ),
    ),
  );
}

/// A backend that answers only for the contracts an app said it calls.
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
  Stream<Event> open(
    String contract,
    String method, {
    Object? args,
    String? from,
  }) => _for(contract).open(contract, method, args: args, from: from);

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

/// Has what an app keeps by [host] kept as [me]'s from now on. The shell does
/// so by itself for whom its own `who` names; this is for an app that is told
/// by another who is here.
void keepAs(Host host, Dot me) {
  if (host is _AppHost) host.account = me.id;
}

final class _AppHost implements Host {
  _AppHost(this._shell, this.app, this.account);

  final _HomeShellState _shell;
  final KuriApp app;

  /// Whose app it is, for what it keeps.
  String account;

  /// The shell stopped the app: what it still asks for comes to nothing.
  bool _ended = false;

  void end() {
    _ended = true;
    unawaited(_drops.close());
    unawaited(_pastes.close());
  }

  @override
  final ValueNotifier<String> place = ValueNotifier('');
  @override
  final ValueNotifier<bool> seen = ValueNotifier(false);

  @override
  void go(String place, {bool replace = false}) {
    if (!_ended) _shell.widget.trail.go(_in(place), replace: replace);
  }

  Spot _in(String place) => (app: app.id, place: place);

  @override
  void back() {
    if (!_ended) _shell.widget.trail.back();
  }

  @override
  bool has(String id) => _shell._apps.any((a) => a.id == id);
  @override
  Future<bool> open(String id, [String place = '']) async =>
      !_ended && _shell._open(id, place);

  /// No other form yet than the whole tab.
  @override
  final ValueNotifier<WindowForm> form = ValueNotifier(WindowForm.normal);
  @override
  Future<bool> ask(WindowForm form) async => form == WindowForm.normal;

  @override
  void notify(Notice notice) {
    if (!_ended && !seen.value) _shell._notify(app, notice);
  }

  @override
  void withdraw(String id) => _shell._withdraw((key) => key == (app.id, id));
  @override
  void badge(int count) {
    if (!_ended) _shell._badge(app.id, count);
  }

  @override
  String get zone => _shell._device.zone;

  String _key(String key) =>
      ['kuri', account, app.id, key].map(Uri.encodeComponent).join('/');
  @override
  Future<String?> kept(String key) async => _shell._device.read(_key(key));
  @override
  Future<void> keep(String key, String? value) async =>
      _shell._device.write(_key(key), value);

  @override
  Future<List<PickedFile>> pickFiles({
    bool many = true,
    List<String> kinds = const [],
  }) => _shell._device.pickFiles(many: many, kinds: kinds);

  @override
  final ValueNotifier<bool> dragged = ValueNotifier(false);
  final _drops = StreamController<List<PickedFile>>.broadcast();
  @override
  Stream<List<PickedFile>> get dropped => _drops.stream;
  bool get takesDrops => _drops.hasListener;
  void drop(List<PickedFile> files) => _drops.add(files);

  final _pastes = StreamController<List<PickedFile>>.broadcast();
  @override
  Stream<List<PickedFile>> get pasted => _pastes.stream;
  bool paste(List<PickedFile> files) {
    if (!_pastes.hasListener) return false;
    _pastes.add(files);
    return true;
  }

  @override
  Future<bool> saveFile(
    String name,
    String type,
    Stream<List<int>> bytes, {
    int? length,
  }) => _shell._device.saveFile(name, type, bytes, length: length);
  @override
  void openLink(Uri link) => _shell._device.openLink(link);

  @override
  Future<Fetched> fetch(
    Uri url, {
    Map<String, String> headers = const {},
  }) async => app.outside.contains(url.origin)
      ? _shell._device.fetch(url, headers)
      : throw BackendError('undeclared', message: url.origin);
}
