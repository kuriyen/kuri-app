// An app's versions as its owner sees them: the one in use, what waits for a
// decision, and the others. What it was asked for, as the assistant tells it,
// is what a change is called here; its version stands beside it, small.

import 'package:flutter/material.dart';
import 'package:kuri_home/depot.dart' show VersionEntry;
import 'package:kuri_home/format.dart';
import 'package:wabisabi/theme/typography.dart' show kWabMonoFamily;
import 'package:wabisabi/theme/wab_colors.dart';

import 'look.dart';
import 'platform/export.dart';
import 'versions.dart';
import 'words.dart';

class VersionsView extends StatelessWidget {
  const VersionsView({
    super.key,
    required this.versions,
    required this.previewer,
    required this.newTab,
    required this.goTo,
  });

  final Versions versions;
  final Previewer previewer;
  final EmptyTab? Function() newTab;
  final void Function(Uri url) goTo;

  /// Only a web page can be looked at in a browser before it is kept.
  bool get _canLook => versions.kind == 'app';

  /// Shows a candidate running. The tab is opened first, at the click.
  Future<void> _look(BuildContext context, String version) async {
    final tab = newTab();
    final say = ScaffoldMessenger.of(context);
    void told(String text, {SnackBarAction? action}) => say
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), action: action));
    try {
      final (kind, name) = (versions.kind, versions.name);
      final link = await previewer.show(kind, name, version, tab: tab);
      versions.wasLookedAt(version);
      if (link != null) {
        told(
          'The browser opened no new tab for it.',
          action: SnackBarAction(
            label: 'Open it',
            onPressed: () => goTo(link.url),
          ),
        );
      }
    } catch (e) {
      told('It could not be shown. ${inWords(e)}');
    }
  }

  /// Asks before every device of the home gets another version.
  Future<void> _use(BuildContext context, VersionEntry v) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (_) => _Sure(
        versions: versions,
        version: v,
        looked: !_canLook || versions.looked.contains(v.version),
      ),
    );
    if (sure ?? false) await versions.use(v.version);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: versions,
    builder: (context, _) {
      final title = Theme.of(context).textTheme.titleMedium;
      final wab = WabColors.of(context);
      final now = switch (versions.inUse) {
        final v? => versions.entry(v),
        null => null,
      };
      final waiting = versions.waiting, others = versions.others;
      Widget heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Semantics(header: true, child: Text(text, style: title)),
      );
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              if (versions.trouble case final trouble?)
                _Notice(
                  text: 'The versions could not be read. $trouble',
                  isError: true,
                  actions: [('Try again', versions.load)],
                ),
              if (versions.refused case final refused?)
                _Notice(
                  text: refused,
                  isError: true,
                  actions: [('OK', versions.dismiss)],
                ),
              if (versions.moved case final moved?)
                _Notice(
                  text: '${moved.to} is in use at home now.',
                  actions: [
                    (
                      'Go back to ${moved.from}',
                      versions.moving ? null : versions.takeBack,
                    ),
                    ('OK', versions.dismiss),
                  ],
                ),
              if (!versions.loaded && versions.trouble == null)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: LinearProgressIndicator(),
                ),
              if (versions.loaded) ...[
                heading('In use'),
                if (now == null)
                  const Text('No device of the home follows this app yet.')
                else
                  _VersionCard(versions: versions, version: now),
                heading('Waiting for you'),
                if (waiting.isEmpty)
                  Text(
                    'Nothing. A change someone at home asked for waits here '
                    'until an owner keeps it.',
                    style: TextStyle(color: wab.mutedColor),
                  ),
                for (final v in waiting)
                  _VersionCard(
                    versions: versions,
                    version: v,
                    actions: [
                      if (_canLook)
                        OutlinedButton(
                          onPressed: () => _look(context, v.version),
                          child: Semantics(
                            label: 'Look at ${v.version}',
                            excludeSemantics: true,
                            child: const Text('Look at it'),
                          ),
                        ),
                      FilledButton(
                        onPressed: versions.moving
                            ? null
                            : () => _use(context, v),
                        child: Semantics(
                          label: 'Keep ${v.version}',
                          excludeSemantics: true,
                          child: const Text('Keep it'),
                        ),
                      ),
                    ],
                  ),
                if (others.isNotEmpty) ...[
                  heading('Other versions'),
                  for (final v in others)
                    _VersionCard(
                      versions: versions,
                      version: v,
                      actions: [
                        TextButton(
                          onPressed: versions.moving
                              ? null
                              : () => _use(context, v),
                          child: Text(
                            versions.isEarlier(v.version)
                                ? 'Go back to ${v.version}'
                                : 'Use ${v.version}',
                          ),
                        ),
                      ],
                    ),
                ],
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Something just happened here, and what can be done about it.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.text,
    required this.actions,
    this.isError = false,
  });

  final String text;
  final bool isError;
  final List<(String, void Function()?)> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Material(
        color: isError ? scheme.errorContainer : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(liveRegion: true, child: Text(text)),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final (label, act) in actions)
                      TextButton(onPressed: act, child: Text(label)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A version: what it is for, where it came from, and what can be done.
class _VersionCard extends StatelessWidget {
  const _VersionCard({
    required this.versions,
    required this.version,
    this.actions = const [],
  });

  final Versions versions;
  final VersionEntry version;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final wab = WabColors.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: wab.mutedColor);
    final origin = versions.origin(version.version);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (origin != null) WhatFor(origin, person: version.heldFor),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  version.version,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: kWabMonoFamily,
                  ),
                ),
                if (version.heldFor case final person?)
                  Text('made for $person', style: muted),
                Text(when(version.published), style: muted),
              ],
            ),
            if (version.heldFor != null)
              if (_began(origin?.from, versions.inUse) case final began?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(began, style: TextStyle(color: wab.sealColor)),
                ),
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(spacing: 8, runSpacing: 8, children: actions),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// What a change is for: what its person said, as the assistant's record has
/// it, and then what the assistant says it was asked for.
///
/// Neither is shown as the person's own words. Something the assistant read
/// may have talked it into another change, and into other words for it: that
/// shows against the record. A record that was itself forged does not, for
/// what keeps it runs as the same user as the assistant. So the page says
/// whose record it is, and where the home has none, it says that.
class WhatFor extends StatelessWidget {
  const WhatFor(this.origin, {super.key, this.person});

  final Origin origin;

  /// Whom it was made for, while it waits for a decision.
  final String? person;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: WabColors.of(context).mutedColor);
    final told = origin.told;
    final asked = origin.asked;
    // Said once if both say the same.
    final same =
        told != null &&
        !told.isCut &&
        asked.length == 1 &&
        asked.single.trim() == told.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (person case final person?) ...[
          if (told == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'What $person said for this is not known here.',
                style: muted,
              ),
            )
          else ...[
            Text(
              'What $person said, as the assistant’s record has it:',
              style: muted,
            ),
            _Words(told.text),
            if (told.isCut)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('The record has more than this.', style: muted),
              ),
          ],
        ],
        if (asked.isNotEmpty && !same) ...[
          Text('The assistant says it was asked for this:', style: muted),
          for (final what in asked) _Words(what),
        ],
      ],
    );
  }
}

/// Words someone or something else wrote, whole once they are asked for: what
/// was said to an assistant can be pages long.
class _Words extends StatefulWidget {
  const _Words(this.text);

  final String text;

  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  bool _whole = false;

  /// The first lines, or null where that is all there is.
  static String? _begin(String text) {
    final lines = text.split('\n');
    final few = lines.take(6).join('\n').characters.take(400).toString();
    return few.length < text.length ? '${few.trimRight()}…' : null;
  }

  @override
  Widget build(BuildContext context) {
    final begin = _begin(widget.text);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _whole ? widget.text : begin ?? widget.text,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (begin != null)
            TextButton(
              onPressed: () => setState(() => _whole = !_whole),
              child: Text(_whole ? 'Show less' : 'Show all of it'),
            ),
        ],
      ),
    );
  }
}

/// What to know of a change that did not begin with the version in use:
/// keeping it changes more than was asked for.
String? _began(Beginning? from, String? inUse) => switch (from) {
  null || Beginning(inUse: true) => null,
  Beginning(version: null) =>
    'It began with a version that is gone, not with the one in use. What '
        'differs between the two changes as well if you keep it.',
  Beginning(:final version) =>
    'It began with $version, and ${inUse ?? 'none'} is in use. What differs '
        'between the two changes as well if you keep it.',
};

/// The last question before every device of the home changes.
class _Sure extends StatelessWidget {
  const _Sure({
    required this.versions,
    required this.version,
    required this.looked,
  });

  final Versions versions;
  final VersionEntry version;
  final bool looked;

  @override
  Widget build(BuildContext context) {
    final origin = versions.origin(version.version);
    final candidate = version.heldFor != null;
    final warned = TextStyle(color: WabColors.of(context).sealColor);
    return AlertDialog(
      // The question itself too: large text may fill a small screen.
      scrollable: true,
      title: Text('Use ${version.version} at home?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (origin != null) WhatFor(origin, person: version.heldFor),
            Text(
              'Every device of the home gets this version of '
              '${versions.name}. '
              '${versions.inUse == null ? '' : 'You can go back to ${versions.inUse} here.'}',
            ),
            if (candidate) ...[
              if (_began(origin?.from, versions.inUse) case final began?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(began, style: warned),
                ),
              if (!looked)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'You have not looked at it here yet.',
                    style: warned,
                  ),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text('Use ${version.version}'),
        ),
      ],
    );
  }
}
