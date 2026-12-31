// The home's page: pairs this browser with the home, then shows the home's
// apps in one shell.

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:kuri_calendar/kuri_calendar.dart';
import 'package:kuri_chat/kuri_chat.dart';
import 'package:kuri_drive/kuri_drive.dart';
import 'package:kuri_frame/kuri_frame.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/home_who.dart';
import 'package:kuri_home/page.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_library/kuri_library.dart';
import 'package:kuri_link/kuri_link.dart' show KuriLinkLib;
import 'package:kuri_look/kai.dart';
import 'package:kuri_notes/kuri_notes.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'apps.dart';
import 'front.dart';
import 'nexus.dart';
import 'patch.dart';
import 'platform/export.dart';
import 'settings.dart';
import 'shelf.dart';
import 'words.dart';

/// Each asks who is here of the shell, which has it from the chat, but for the
/// calendar: one may have that and no chat.
final homePackages = [
  libraryApp,
  chatApp,
  namedBy(calendarApp, 'calendar/1', 'calendar.people', known: keepAs),
  notesApp,
  driveApp,
];

Future<void> main() async {
  final ticket = takeTicket();
  final front = Front()..downloads.save = saveFile;
  runApp(KuriPub(front: front, packages: homePackages, device: thisDevice()));
  loadKai();
  final ready = () async {
    await KuriLinkLib.init(externalLibrary: await loadLibrary());
    await front.open(ticket, app: await readThisApp());
  }();
  exposeHooks(front, ready, ticket);
  await ready.catchError(front.failed); // shown on the screen
}

class KuriPub extends StatefulWidget {
  const KuriPub({
    super.key,
    required this.front,
    this.shelfFor = _shelfFor,
    this.hooks = const PatchHooks(openLink: openLink, pickArchive: pickArchive),
    this.packages = const [],
    this.device,
  });

  final Front front;

  /// The patch app's model, on the depot once it is open; a test gives its
  /// own.
  final Shelf Function(Depot depot) shelfFor;
  final PatchHooks hooks;

  /// The apps that come as packages; the first of them is what a home opens
  /// on.
  final List<Entry> packages;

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
    packages: widget.packages,
    shelf: () => widget.shelfFor(front.depot),
    hooks: widget.hooks,
  );

  late final Trail _trail = trailOf(
    _apps,
    _device,
    start: widget.packages.firstOrNull?.id ?? 'depot',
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
    // An app that has no words of its own in one of these shows English.
    supportedLocales: const [Locale('en'), Locale('zh')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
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
              backend: (_) => backend,
              device: _device,
              trail: _trail,
              beside: [
                if (_askForAChange case final ask?)
                  Builder(
                    builder: (context) => IconButton(
                      tooltip: HomeWords.of(context).askForAChange,
                      icon: const Icon(Icons.edit_note),
                      onPressed: ask,
                    ),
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
                  Phase.otherHome => AnotherHome(
                    other: front.other!,
                    stay: () => front.stay().catchError((_) {}),
                    move: () => front.move().catchError((_) {}),
                  ),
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

/// A page that is paired was opened with a link for another home.
class AnotherHome extends StatelessWidget {
  const AnotherHome({
    super.key,
    required this.other,
    required this.stay,
    required this.move,
  });

  final OtherHome other;
  final VoidCallback stay, move;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'This page shows the home ${other.mine}. The link is for the home '
          '${other.theirs}, and nothing was sent there. If you did not ask '
          'for it, stay.',
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: stay,
              child: Text('Stay with ${other.mine}'),
            ),
            TextButton(
              onPressed: move,
              child: Text('Change to ${other.theirs}'),
            ),
          ],
        ),
      ],
    ),
  );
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
