// The books that nobody has rated, and giving each its rating.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show Bar, Empty, NotRead, small;
import 'package:kuri_shell/kuri_shell.dart';

import 'libraries.dart';
import 'libraries_strings.dart';
import 'libraries_view.dart' show Wrong;

class UnratedView extends StatefulWidget {
  const UnratedView({super.key, required this.libraries, required this.onBack});
  final Libraries libraries;
  final VoidCallback onBack;

  @override
  State<UnratedView> createState() => _UnratedViewState();
}

class _UnratedViewState extends State<UnratedView> {
  /// Null until they are known.
  List<Unrated>? _books;
  bool _more = false;
  bool _loading = false;
  BackendError? _trouble;

  /// Those being rated, and why the others were not.
  final _rating = <int>{};
  final _wrong = <int, String>{};

  /// Counts the ratings of each that did not work: what was chosen is asked
  /// anew, of that one alone.
  final _tries = <int, int>{};

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  /// Whether what went wrong was reading them anew: said at the top then.
  bool _again = false;

  Future<void> _read({bool again = false}) async {
    // One that is being rated leaves the list, which the page to ask for goes
    // by.
    if (_loading || _rating.isNotEmpty) return;
    setState(() {
      _loading = true;
      _trouble = null;
      _again = again;
    });
    BackendError? why;
    try {
      final known = again ? const <Unrated>[] : _books ?? const <Unrated>[];
      final (books, more) = await widget.libraries.unrated(
        known,
        doubtful: again ? 0 : _wrong.length,
      );
      _books = books;
      _more = more;
      // What was not known of those before is known now.
      if (again) _wrong.clear();
    } on BackendError catch (e) {
      why = e;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _trouble = why;
    });
  }

  Future<void> _rate(Unrated book, AgeRating to) async {
    final words = LibrariesStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _rating.add(book.id);
      _wrong.remove(book.id);
    });
    BackendError? why;
    try {
      await widget.libraries.rate(book.id, to.rating);
    } on BackendError catch (e) {
      why = e;
    }
    if (!mounted) return;
    setState(() {
      _rating.remove(book.id);
      if (why == null) {
        _books = [
          for (final b in _books!)
            if (b.id != book.id) b,
        ];
      } else {
        _tries.update(book.id, (n) => n + 1, ifAbsent: () => 1);
        _wrong[book.id] = words.why(why);
      }
    });
    if (why != null) return;
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(words.rated(book.name, to.title))));
    if (_books!.isEmpty && _more) unawaited(_read());
  }

  @override
  Widget build(BuildContext context) {
    final words = LibrariesStrings.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: widget.onBack,
          backTo: words.back,
          title: Semantics(
            header: true,
            child: Text(
              words.unrated,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          actions: [
            IconButton(
              tooltip: words.again,
              icon: const Icon(Icons.refresh),
              onPressed: _loading || _rating.isNotEmpty
                  ? null
                  : () => unawaited(_read(again: true)),
            ),
          ],
        ),
        // What is below is from before. It stands still while that is scrolled.
        if (_trouble case final why?
            when _again && (_books?.isNotEmpty ?? false))
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Wrong(words.notRead(why)),
          ),
        Expanded(child: _body(context, words)),
      ],
    );
  }

  Widget _body(BuildContext context, LibrariesStrings words) {
    final books = _books;
    if (books == null || books.isEmpty && (_loading || _trouble != null)) {
      return switch (_trouble) {
        final why? => NotRead(
          words.notRead(why),
          tryAgain: words.tryAgain,
          again: () => unawaited(_read()),
        ),
        null => const Center(child: CircularProgressIndicator()),
      };
    }
    if (books.isEmpty) {
      return Empty(
        icon: Icons.check_circle_outline,
        title: words.noneUnrated,
        body: words.noneUnratedWhy,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: books.length + 2,
      itemBuilder: (context, at) => at == 0
          ? Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Text(words.unratedWhy, style: small(context)),
            )
          : at <= books.length
          ? _book(context, words, books[at - 1])
          : _foot(words),
    );
  }

  Widget _foot(LibrariesStrings words) => Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      children: [
        if (_trouble case final why? when !_again) Wrong(words.notRead(why)),
        if (_loading)
          const CircularProgressIndicator()
        else if (_more)
          TextButton(
            onPressed: _rating.isNotEmpty ? null : () => unawaited(_read()),
            child: Text(words.more),
          ),
      ],
    ),
  );

  Widget _book(BuildContext context, LibrariesStrings words, Unrated book) {
    final now = widget.libraries.now;
    final library = now?.libraries
        .where((l) => l.id == book.library)
        .firstOrNull;
    return Padding(
      key: ValueKey(book.id),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(book.name),
          if (library != null)
            Text(
              '${library.name} · ${words.readers[library.readers]}',
              style: small(context),
            ),
          const SizedBox(height: 8),
          Semantics(
            container: true,
            label: book.name,
            child: DropdownButtonFormField<AgeRating>(
              key: ValueKey(_tries[book.id]),
              isExpanded: true,
              decoration: InputDecoration(labelText: words.rating),
              items: [
                for (final rating in now?.ratings ?? const <AgeRating>[])
                  DropdownMenuItem(value: rating, child: Text(rating.title)),
              ],
              onChanged: _loading || _rating.contains(book.id)
                  ? null
                  : (to) => unawaited(_rate(book, to!)),
            ),
          ),
          if (_rating.contains(book.id))
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: LinearProgressIndicator(),
            ),
          if (_wrong[book.id] case final wrong?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrong(wrong),
            ),
        ],
      ),
    );
  }
}
