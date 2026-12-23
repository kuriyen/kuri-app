// The home's setup page. An owner asks here for changes to an app, looks at
// what was made, and decides which version every device of the home uses;
// tends the home's mods and lists; says who lives in the home, with which
// devices, and which services it runs; which of its folders are shared, and with
// whom; and which are libraries, and who reads them. It is a page of its own because it speaks for an owner: the
// page a change changes must not (docs/setup.md, "The setup page").

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_drive/owners.dart';
import 'package:kuri_home/page.dart';
import 'package:kuri_home/paired_page.dart';
import 'package:kuri_household/kuri_household.dart';
import 'package:kuri_library/owners.dart';
import 'package:kuri_link/kuri_link.dart' show KuriLinkLib;
import 'package:pub_shelf/browser.dart';
import 'package:pub_shelf/shelf.dart' show PickedArchive;
import 'package:pub_shelf/shelf_view.dart';
import 'package:tinker_view/tinker_view.dart';
import 'package:kuri_look/kai.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'item_versions.dart';
import 'platform/export.dart';
import 'setup.dart';
import 'versions_view.dart';
import 'words.dart';

Future<void> main() async {
  final ticket = takeTicket();
  final setup = Setup(asked: askedFor());
  runApp(SetupPage(setup: setup));
  unawaited(loadFullKai());
  try {
    await KuriLinkLib.init(externalLibrary: await loadLibrary());
    await setup.open(ticket);
  } catch (e) {
    setup.failed(e);
  }
  // What was made while the person was elsewhere is there when they return.
  onReturn(() {
    if (setup.phase == Phase.ready) unawaited(setup.refresh());
  });
}

/// The parts of the page, in the order of their tabs.
enum Part {
  apps('Apps'),
  mods('Mods'),
  people('People'),
  services('Services'),
  folders('Folders'),
  library('Library');

  const Part(this.label);
  final String label;

  /// Those that show the household.
  bool get ofHousehold => this != apps && this != mods;
}

class SetupPage extends StatefulWidget {
  const SetupPage({
    super.key,
    required this.setup,
    this.newTab = openEmptyTab,
    this.goTo = openLink,
    this.pick = pickArchive,
  });

  final Setup setup;

  /// The browser's, or a test's stand-ins.
  final EmptyTab? Function() newTab;
  final void Function(Uri url) goTo;
  final Future<PickedArchive?> Function() pick;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage>
    with SingleTickerProviderStateMixin {
  late final TabController _parts;
  Part get _part => Part.values[_parts.index];

  /// Those that were looked at: not before, they are read.
  final _seen = <Part>{};

  /// Null follows the system's theme until the switch is pressed.
  bool? _dark = readDarkMode();

  Setup get setup => widget.setup;

  @override
  void initState() {
    super.initState();
    _parts = TabController(
      length: Part.values.length,
      initialIndex: (setup.askedOnShelf == null ? Part.apps : Part.mods).index,
      vsync: this,
    )..addListener(_moved);
    setup.addListener(_connected);
  }

  /// Once connected: a home that has no depot yet is being set up, and that
  /// begins with who lives in it.
  void _connected() {
    if (setup.phase != Phase.ready || !setup.wasRead) return;
    setup.removeListener(_connected);
    if (!setup.hasDepot && setup.asked == null) {
      _parts.index = Part.people.index;
    }
  }

  void _moved() {
    // It goes on being read only while it is looked at.
    setup.household.shown = _ready && _part.ofHousehold;
    setState(() {});
  }

  @override
  void dispose() {
    setup.removeListener(_connected);
    setup.household.shown = false;
    _parts.dispose();
    super.dispose();
  }

  void _toggleDark(bool darkNow) {
    setState(() => _dark = !darkNow);
    writeDarkMode(!darkNow);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Setup',
    theme: wabLight,
    darkTheme: wabDark,
    themeMode: switch (_dark) {
      true => ThemeMode.dark,
      false => ThemeMode.light,
      null => ThemeMode.system,
    },
    home: ListenableBuilder(
      listenable: setup,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: _onApps && setup.apps.isNotEmpty
              ? AppPicker(setup: setup)
              : const Text('Setup'),
          bottom: _ready
              ? TabBar(
                  controller: _parts,
                  // They would not fit a phone beside each other.
                  isScrollable: _narrow(context),
                  tabAlignment: _narrow(context) ? TabAlignment.start : null,
                  tabs: [for (final part in Part.values) Tab(text: part.label)],
                )
              : null,
          actions: [
            // The others have their own.
            if (setup.phase == Phase.ready && (setup.notAnOwner || _onApps))
              IconButton(
                tooltip: 'Look again',
                icon: const Icon(Icons.refresh),
                onPressed: setup.refresh,
              ),
            Builder(
              builder: (context) {
                final darkNow = Theme.of(context).brightness == Brightness.dark;
                return IconButton(
                  tooltip: darkNow ? 'Light mode' : 'Dark mode',
                  icon: Icon(darkNow ? Icons.light_mode : Icons.dark_mode),
                  onPressed: () => _toggleDark(darkNow),
                );
              },
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (setup.pairedWith case final home?) PairedWith(home),
            Expanded(child: _body()),
          ],
        ),
      ),
    ),
  );

  Widget _body() => switch (setup.phase) {
    Phase.ready => _home(),
    Phase.unpaired || Phase.damagedTicket || Phase.staleTicket => Told(
      title: 'Pair this browser',
      text:
          'This page is opened with a link the home makes for an owner. '
          'A link pairs one browser, once, within 10 minutes.',
      trouble:
          setup.notice ??
          (setup.phase == Phase.damagedTicket ? setup.status : null),
    ),
    Phase.otherHome => _otherHome(setup.other!),
    Phase.failed => Told(
      title: 'This page is not connected',
      trouble: inWords(setup.failure!),
      action: ('Try again', () => setup.open(null).catchError((_) {})),
    ),
    _ => Told(title: setup.status, text: setup.notice),
  };

  Widget _otherHome(OtherHome other) => Builder(
    builder: (context) => Told(
      title: 'This link is for another home',
      text:
          'This page is paired with the home ${other.mine}. The link is for '
          'the home ${other.theirs}, and nothing was sent there. If you did '
          'not ask for it, stay.\n\n'
          'To use this page for the other home, unpair it here and then open '
          'the link again.',
      action: (
        'Stay with ${other.mine}',
        () => setup.stay().catchError((_) {}),
      ),
      also: ('Unpair this page', () => unawaited(_unpair(context, other))),
    ),
  );

  Future<void> _unpair(BuildContext context, OtherHome other) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Unpair this page from ${other.mine}?'),
        content: const Text(
          'To come back, you need a new link from that home.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unpair'),
          ),
        ],
      ),
    );
    if (sure ?? false) await setup.unpair();
  }

  /// Whether there is something here for the person of this page.
  bool get _ready => setup.phase == Phase.ready && !setup.notAnOwner;

  bool get _onApps => _ready && _part == Part.apps;

  static bool _narrow(BuildContext context) =>
      MediaQuery.sizeOf(context).width <
      MediaQuery.textScalerOf(context).scale(600);

  Widget _home() {
    if (setup.notAnOwner && setup.lettingIn) {
      return const Told(
        title: 'One moment',
        text: 'This browser is paired. The home is about to let it in.',
      );
    }
    if (setup.notAnOwner) {
      return const Told(
        title: 'This page is for the owners of the home',
        text:
            'This browser is paired for someone who is not one. An owner can '
            'change that, or make a link for themselves.',
      );
    }
    _seen.add(_part);
    // The one not shown goes on as it was left.
    return IndexedStack(
      index: _parts.index,
      sizing: StackFit.expand,
      children: [
        for (final part in Part.values)
          _seen.contains(part) ? _show(part) : const SizedBox(),
      ],
    );
  }

  Widget _show(Part part) => switch (part) {
    Part.apps => _apps(),
    Part.mods => _mods(),
    Part.people => PeopleView(
      household: setup.household,
      device: setup.connection.device,
    ),
    Part.services => ServicesView(
      household: setup.household,
      next: {
        'drive': () => _parts.index = Part.folders.index,
        'library': () => _parts.index = Part.library.index,
      },
    ),
    Part.library => ListenableBuilder(
      listenable: setup.household,
      builder: (context, _) => _library(),
    ),
    Part.folders => ListenableBuilder(
      listenable: setup.household,
      builder: (context, _) => RulesView(
        backend: setup.backend,
        persons: switch (setup.household.now) {
          final now? => {for (final p in now.persons) p.name: p.called},
          null => null,
        },
      ),
    ),
  };

  Widget _library() {
    final now = setup.household.now;
    if (now != null && !(now.service('library')?.added ?? false)) {
      return Told(
        title: 'The home has no library yet',
        text: 'It is one of the services: add it there first.',
        action: ('To the services', () => _parts.index = Part.services.index),
      );
    }
    // The drive shows the machine's folders. Without one, a path is typed.
    final drive = now == null || (now.service('drive')?.runs ?? false);
    return LibrariesView(
      backend: setup.backend,
      folders: drive
          ? ({required onPicked, required onBack}) => FolderPicker(
              backend: setup.backend,
              onPicked: onPicked,
              onBack: onBack,
            )
          : null,
    );
  }

  Widget _mods() => ShelfView(
    shelf: setup.shelf,
    hooks: ShelfHooks(openLink: widget.goTo, pickArchive: widget.pick),
    opened: setup.askedOnShelf,
    more: (item) => ItemVersions(shelf: setup.shelf, item: item),
  );

  Widget _apps() {
    final shown = setup.shown;
    if (shown == null) {
      return switch (setup.trouble) {
        final trouble? => Told(
          title: 'The home\'s apps could not be read',
          trouble: trouble,
          action: ('Try again', setup.refresh),
        ),
        _ => const Told(
          title: 'No apps yet',
          text: 'An app the home keeps shows up here.',
        ),
      };
    }
    return SideBySide(
      waiting: shown.waiting.length,
      askFirst: setup.asked != null,
      changes: VersionsView(
        key: ValueKey('${shown.kind}/${shown.name}'),
        versions: shown,
        previewer: setup.previewer,
        newTab: widget.newTab,
        goTo: widget.goTo,
      ),
      conversation: TinkerView(source: setup.tinker, onOpen: widget.goTo),
    );
  }
}

/// The versions and the conversation: beside each other where there is room,
/// and else one at a time. The one not shown goes on: the conversation keeps
/// what the person typed, and what is said meanwhile.
class SideBySide extends StatefulWidget {
  const SideBySide({
    super.key,
    required this.waiting,
    required this.askFirst,
    required this.changes,
    required this.conversation,
  });

  /// How many changes wait for a decision.
  final int waiting;

  /// Whether the conversation is shown first where only one is: the person
  /// came from an app, to ask for something.
  final bool askFirst;
  final Widget changes;
  final Widget conversation;

  @override
  State<SideBySide> createState() => _SideBySideState();
}

class _SideBySideState extends State<SideBySide> {
  late int _at = widget.askFirst ? 1 : 0;

  // They keep their state when the window grows or shrinks past the width.
  final _changes = GlobalKey();
  final _conversation = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final changes = KeyedSubtree(key: _changes, child: widget.changes);
    final conversation = KeyedSubtree(
      key: _conversation,
      child: widget.conversation,
    );
    if (MediaQuery.sizeOf(context).width >= 960) {
      return Row(
        children: [
          Expanded(flex: 3, child: changes),
          VerticalDivider(width: 1, color: WabColors.of(context).lineColor),
          Expanded(flex: 2, child: conversation),
        ],
      );
    }
    return Column(
      children: [
        Expanded(
          child: IndexedStack(index: _at, children: [changes, conversation]),
        ),
        NavigationBar(
          selectedIndex: _at,
          onDestinationSelected: (at) => setState(() => _at = at),
          destinations: [
            NavigationDestination(
              icon: Badge(
                isLabelVisible: widget.waiting > 0,
                label: Text('${widget.waiting}'),
                child: const Icon(Icons.layers_outlined),
              ),
              label: 'Versions',
            ),
            const NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              label: 'Ask for a change',
            ),
          ],
        ),
      ],
    );
  }
}

/// The app shown, and the choice of another where there is one. An app that
/// something waits in says so.
class AppPicker extends StatelessWidget {
  const AppPicker({super.key, required this.setup});

  final Setup setup;

  @override
  Widget build(BuildContext context) {
    if (setup.apps.length == 1) return Text(setup.apps.single.name);
    return DropdownButtonHideUnderline(
      child: DropdownButton(
        isExpanded: true,
        value: setup.shown,
        onChanged: (app) => setup.show(app!),
        items: [
          for (final app in setup.apps)
            DropdownMenuItem(
              value: app,
              child: Row(
                children: [
                  Flexible(
                    child: Text(app.name, overflow: TextOverflow.ellipsis),
                  ),
                  if (app.waiting.length case final n when n > 0)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Badge(
                        label: Text('$n'),
                        backgroundColor: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Which home this page decides for. A page that is paired with none takes the
/// first link it is given, whoever made it, so whose home that was stands
/// above whatever is decided.
class PairedWith extends StatelessWidget {
  const PairedWith(this.home, {super.key});

  final String home;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
    child: Text(
      'Paired with the home $home',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}

/// The whole page, when there is one thing to say.
class Told extends StatelessWidget {
  const Told({
    super.key,
    required this.title,
    this.text,
    this.trouble,
    this.action,
    this.also,
  });

  final String title;
  final String? text;
  final String? trouble;

  /// What the person can do about it, and what they can do instead.
  final (String, void Function())? action, also;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              if (trouble case final trouble?) ...[
                const SizedBox(height: 12),
                Text(trouble, style: TextStyle(color: theme.colorScheme.error)),
              ],
              if (text case final text?) ...[
                const SizedBox(height: 12),
                Text(text),
              ],
              if (action case (final label, final act)) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(onPressed: act, child: Text(label)),
                    if (also case (final label, final act))
                      TextButton(onPressed: act, child: Text(label)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
