// The owners' page of the library: making one of a folder, who reads each, and
// what is kept from a minor.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show Empty, NotRead, small;
import 'package:kuri_shell/kuri_shell.dart';

import 'libraries.dart';
import 'libraries_strings.dart';
import 'library_form.dart';
import 'unrated_view.dart';

export 'library_form.dart' show FolderChoice;

enum _At { list, making, unrated }

class LibrariesView extends StatefulWidget {
  const LibrariesView({super.key, required this.backend, this.folders});

  /// The way to the home's library, and to its setup.
  final Backend backend;

  /// Where a folder is chosen from those of the home's machine. Null where
  /// they cannot be shown: its path is typed then.
  final FolderChoice? folders;

  @override
  State<LibrariesView> createState() => _LibrariesViewState();
}

class _LibrariesViewState extends State<LibrariesView> {
  late final _libraries = Libraries(widget.backend);
  var _at = _At.list;

  /// What the form begins with: one that was not made, to change it.
  Making? _was;

  /// What was changed last, and is on its way or did not work: a library by its
  /// [Shelving.name], or one of what a minor reads.
  ({String? library, bool? unrated})? _what;
  bool _busy = false;
  String? _wrong;

  static const _limit = (library: null, unrated: false);
  static const _unratedToo = (library: null, unrated: true);

  /// Counts the changes: a list that was chosen from is drawn anew after each,
  /// as it is and not as it was chosen.
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_libraries.read());
  }

  @override
  void dispose() {
    _libraries.dispose();
    super.dispose();
  }

  void _go(_At to) => setState(() => _at = to);

  /// Does one thing at a time; what went wrong is said where it was pressed.
  Future<void> _do(
    ({String? library, bool? unrated}) what,
    Future<void> Function() change,
  ) async {
    if (_busy) return;
    final words = LibrariesStrings.of(context);
    setState(() {
      _what = what;
      _busy = true;
      _wrong = null;
    });
    String? said;
    try {
      await change();
    } on BackendError catch (e) {
      said = words.why(e);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _tries++;
      _wrong = said;
    });
  }

  Future<void> _make(String name, String folder) async {
    final words = LibrariesStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    _was = null;
    _go(_At.list);
    if (await _libraries.make(name, folder) && mounted) {
      messenger?.showSnackBar(SnackBar(content: Text(words.made(name))));
    }
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: switch (_at) {
        _At.list => ListenableBuilder(
          listenable: _libraries,
          builder: (context, _) => _list(context),
        ),
        _At.making => LibraryForm(
          was: _was,
          folders: widget.folders,
          onBack: () => _go(_At.list),
          onMake: (name, folder) => unawaited(_make(name, folder)),
        ),
        _At.unrated => UnratedView(
          libraries: _libraries,
          onBack: () => _go(_At.list),
        ),
      },
    ),
  );

  Widget _list(BuildContext context) {
    final words = LibrariesStrings.of(context);
    final now = _libraries.now;
    if (now == null) {
      return switch (_libraries.trouble) {
        null => const Center(child: CircularProgressIndicator()),
        BackendError(code: 'read_only') => Empty(
          icon: Icons.lock_outline,
          title: words.title,
          body: words.notOwner,
        ),
        final why => NotRead(
          words.notRead(why),
          tryAgain: words.tryAgain,
          again: () => unawaited(_libraries.read()),
        ),
      };
    }
    const side = EdgeInsets.symmetric(horizontal: 20);
    final text = Theme.of(context).textTheme;
    final making = _libraries.making;
    final none = now.libraries.isEmpty;
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(words.title, style: text.titleLarge),
                  ),
                ),
                IconButton(
                  tooltip: words.again,
                  icon: const Icon(Icons.refresh),
                  onPressed: _libraries.reading
                      ? null
                      : () => unawaited(_libraries.read()),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text(words.about, style: small(context)),
          ),
          // What is below is from before.
          if (_libraries.trouble case final why?)
            Padding(padding: side, child: Wrong(words.notRead(why))),
          if (none && making == null)
            Empty(
              icon: Icons.local_library_outlined,
              title: words.none,
              body: words.noneWhy,
            ),
          // Before the libraries: after many it would not be found.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Align(
              alignment: none && making == null
                  ? Alignment.center
                  : AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text(words.add),
                onPressed: making == null
                    ? () {
                        _was = null;
                        _go(_At.making);
                      }
                    : null,
              ),
            ),
          ),
          if (making != null) _onItsWay(context, words, making),
          for (final library in now.libraries)
            Padding(
              key: ValueKey(library.name),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: _library(context, words, library),
            ),
          const SizedBox(height: 12),
          Padding(
            padding: side,
            child: Semantics(
              header: true,
              child: Text(words.minors, style: text.titleMedium),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: Text(words.minorsWhy, style: small(context)),
          ),
          Padding(padding: side, child: _rating(words, now)),
          SwitchListTile(
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            title: Text(words.unratedToo),
            subtitle: Text(words.unratedTooWhy, style: small(context)),
            value: now.minorUnrated,
            onChanged: _busy
                ? null
                : (shown) => unawaited(
                    _do(_unratedToo, () => _libraries.showUnrated(shown)),
                  ),
          ),
          Padding(padding: side, child: _after(_unratedToo)),
          if (!none)
            ListTile(
              contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              title: Text(words.rateThem),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _go(_At.unrated),
            ),
        ],
      ),
    );
  }

  /// How the change of [what] goes, under it.
  Widget _after(({String? library, bool? unrated}) what) => switch (_wrong) {
    final wrong? when what == _what => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrong(wrong),
    ),
    _ when what == _what && _busy => const Padding(
      padding: EdgeInsets.only(top: 6),
      child: LinearProgressIndicator(),
    ),
    _ => const SizedBox(),
  };

  Widget _library(
    BuildContext context,
    LibrariesStrings words,
    Shelving library,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Icon(library.gone ? Icons.error_outline : Icons.menu_book_outlined),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              library.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
      if (library.gone)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(words.gone),
        ),
      const SizedBox(height: 12),
      Semantics(
        container: true,
        label: library.name,
        child: DropdownButtonFormField<Readers>(
          // What it shows is how it is, also after a choice that failed.
          key: ValueKey((library.readers, _tries)),
          initialValue: library.readers,
          isExpanded: true,
          decoration: InputDecoration(labelText: words.reads),
          items: [
            for (final readers in {
              Readers.nobody,
              Readers.adults,
              Readers.everyone,
              library.readers,
            })
              DropdownMenuItem(
                value: readers,
                enabled: readers != Readers.other,
                child: Text(words.readers[readers]!),
              ),
          ],
          onChanged: _busy
              ? null
              : (to) {
                  if (to == null || to == library.readers) return;
                  unawaited(
                    _do((
                      library: library.name,
                      unrated: null,
                    ), () => _libraries.open(library.name, to)),
                  );
                },
        ),
      ),
      _after((library: library.name, unrated: null)),
    ],
  );

  Widget _rating(LibrariesStrings words, ReadingRules now) {
    final known = now.ratings.any((r) => r.rating == now.minorRating);
    final none =
        now.ratings.isEmpty || now.minorRating < now.ratings.first.rating;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<int>(
          key: ValueKey((now.minorRating, _tries)),
          initialValue: now.minorRating,
          isExpanded: true,
          decoration: InputDecoration(labelText: words.upTo),
          items: [
            if (!known)
              DropdownMenuItem(
                value: now.minorRating,
                enabled: false,
                child: Text(
                  none
                      ? words.nothingRated
                      : words.otherRating(now.minorRating),
                ),
              ),
            for (final (:rating, :title) in now.ratings)
              DropdownMenuItem(value: rating, child: Text(title)),
          ],
          onChanged: _busy
              ? null
              : (to) {
                  if (to == null || to == now.minorRating) return;
                  unawaited(_do(_limit, () => _libraries.limit(to)));
                },
        ),
        _after(_limit),
      ],
    );
  }

  Widget _onItsWay(
    BuildContext context,
    LibrariesStrings words,
    Making making,
  ) {
    final why = making.trouble;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          if (why == null) ...[
            Semantics(liveRegion: true, child: Text(words.making(making.name))),
            const LinearProgressIndicator(),
          ] else ...[
            Text(
              words.notMade(making.name),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(making.folder, style: small(context)),
            Wrong(words.why(why, made: true)),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: () => _make(making.name, making.folder),
                  child: Text(words.tryAgain),
                ),
                TextButton(
                  onPressed: () {
                    _was = making;
                    _go(_At.making);
                  },
                  child: Text(words.change),
                ),
                TextButton(
                  onPressed: _libraries.forgetMaking,
                  child: Text(words.leave),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// What did not work, where the person looks after pressing.
class Wrong extends StatelessWidget {
  const Wrong(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}
