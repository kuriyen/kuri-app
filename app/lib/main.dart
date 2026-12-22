// The home's page: pairs this browser with the home, then shows the home's
// apps in one shell.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/page.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_link/kuri_link.dart' show KuriLinkLib;
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/kai.dart';

import 'apps.dart';
import 'front.dart';
import 'home_library.dart';
import 'library.dart';
import 'library_client.dart';
import 'nexus.dart';
import 'patch.dart';
import 'platform/export.dart';
import 'sample_library.dart';
import 'shelf.dart';
import 'shell/device.dart';
import 'shell/device_plain.dart'
    if (dart.library.js_interop) 'shell/device_web.dart';
import 'shell/settings.dart';
import 'shell/shell.dart';
import 'shell/trail.dart';

Future<void> main() async {
  final ticket = takeTicket();
  final front = Front()..downloads.save = saveFile;
  runApp(
    KuriPub(
      front: front,
      libraryFor: (_) => homeLibrary(front),
      device: thisDevice(),
    ),
  );
  unawaited(loadFullKai());
  final ready = () async {
    await KuriLinkLib.init(externalLibrary: await loadLibrary());
    await front.open(ticket, app: await readThisApp());
  }();
  exposeHooks(front, ready, ticket);
  await ready.catchError(front.failed); // shown on the screen
}

/// The home's library, as the person this page is paired for reads it; the
/// sample where it cannot be reached, with why.
Library homeLibrary(Front front) {
  final client = LibraryClient.reaching(
    () => front.connection.reach(libraryApp),
  );
  return Library(
    HomeLibrary(client),
    PersonProgress(client),
    fallback: (SampleLibrary(), sampleProgress()),
  );
}

class KuriPub extends StatefulWidget {
  const KuriPub({
    super.key,
    required this.front,
    this.shelfFor = _shelfFor,
    this.hooks = const PatchHooks(openLink: openLink, pickArchive: pickArchive),
    this.libraryFor,
    this.device,
  });

  final Front front;

  /// The patch app's model, on the depot once it is open; a test gives its
  /// own.
  final Shelf Function(Depot depot) shelfFor;
  final PatchHooks hooks;

  /// The library's model, on the depot once it is open; with none, there is
  /// no library.
  final Library Function(Depot depot)? libraryFor;

  /// What the page runs on; with none, memory.
  final Device? device;

  static Shelf _shelfFor(Depot depot) =>
      Shelf(depot, fetch: fetchText, openKeys: NexusKey.open);

  @override
  State<KuriPub> createState() => _KuriPubState();
}

class _KuriPubState extends State<KuriPub> {
  Front get front => widget.front;

  late final Device _device = widget.device ?? MemoryDevice();

  late final List<Entry> _apps = homeApps(
    front,
    library: switch (widget.libraryFor) {
      final libraryFor? => () => libraryFor(front.depot),
      null => null,
    },
    shelf: () => widget.shelfFor(front.depot),
    hooks: widget.hooks,
  );

  /// The library, where there is one, is what a home opens on.
  late final Trail _trail = trailOf(
    _apps,
    _device,
    start: widget.libraryFor == null ? 'depot' : 'library',
  );

  /// Null follows the system's.
  late bool? _dark = readDarkMode();

  @override
  void dispose() {
    _trail.dispose();
    super.dispose();
  }

  void _setDark(bool? dark) {
    setState(() => _dark = dark);
    writeDarkMode(dark);
  }

  /// Opens the home's setup page for this app; null where the server names
  /// none.
  VoidCallback? get _askForAChange => switch (front.app?.askForAChange) {
    final setup? => () => widget.hooks.openLink(setup),
    null => null,
  };

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Kuri',
    theme: wabLight,
    darkTheme: wabDark,
    themeMode: switch (_dark) {
      true => ThemeMode.dark,
      false => ThemeMode.light,
      null => ThemeMode.system,
    },
    navigatorKey: _trail.navigator,
    navigatorObservers: [_trail.observer],
    home: Scaffold(
      body: ListenableBuilder(
        listenable: front,
        builder: (context, _) => switch (front) {
          Front(phase: Phase.ready, who: final who?, :final backend?) =>
            HomeShell(
              apps: _apps,
              who: who,
              backend: backend,
              device: _device,
              trail: _trail,
              beside: [
                if (_askForAChange case final ask?)
                  IconButton(
                    tooltip: 'Ask for a change',
                    icon: const Icon(Icons.edit_note),
                    onPressed: ask,
                  ),
              ],
              settings: (_) => HomeSettings(
                here: who.me.name,
                dark: _dark,
                onDark: _setDark,
                askForAChange: _askForAChange,
              ),
            ),
          _ => SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                  child: Text(
                    front.status,
                    style: TextStyle(
                      color: front.statusIsError
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
                switch (front.phase) {
                  Phase.unpaired ||
                  Phase.damagedTicket ||
                  Phase.staleTicket => Unpaired(notice: front.notice),
                  Phase.pairing => Pairing(notice: front.notice),
                  _ => const SizedBox.shrink(),
                },
              ],
            ),
          ),
        },
      ),
    ),
  );
}

/// While a link pairs: after a while without an answer, what that may
/// mean.
class Pairing extends StatelessWidget {
  const Pairing({super.key, this.notice});

  final String? notice;

  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.all(24), child: Text(notice ?? ''));
}

class Unpaired extends StatelessWidget {
  const Unpaired({super.key, this.notice});

  /// Why the link this page was opened with did not pair, if it did not.
  final String? notice;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (notice case final notice?) ...[
          Text(
            notice,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 16),
        ],
        const Text('Pair this browser', style: TextStyle(fontSize: 20)),
        const SizedBox(height: 8),
        const Text(
          'Open this page with a browser ticket after the #, from '
          '`kuri-link-gateway pair browser`. The page reads it and removes it '
          'from the address bar and the history.',
        ),
      ],
    ),
  );
}
