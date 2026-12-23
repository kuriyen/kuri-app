// Changes, as a page makes them: one at a time, and what is said when one did
// not work.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show small;
import 'package:kuri_shell/kuri_shell.dart';

import 'household.dart';
import 'strings.dart';

mixin Doing<W extends StatefulWidget> on State<W> {
  /// Whether something is on its way: until then nothing else is begun.
  bool busy = false;

  /// What did not work, for the person.
  String? wrong;

  Household get household;

  /// Does [what], and answers whether it is done. Where nobody can say, or the
  /// home says that it is so already, [made] tells of how it is now. Whatever
  /// did not work is in [wrong].
  Future<bool> doing(
    Future<void> Function() what, {
    required bool Function(Home now) made,
    String? unsure,
  }) async {
    if (busy) return false;
    final words = HouseholdStrings.of(context);
    setState(() {
      busy = true;
      wrong = null;
    });
    String? said;
    try {
      await what();
    } on BackendError catch (e) {
      final now = household.trouble == null ? household.now : null;
      final settled =
          isLost(e) || const {'conflict', 'no_change'}.contains(e.code);
      if (!settled || now == null || !made(now)) {
        said = isLost(e) ? unsure ?? words.unsure : words.why(e);
      }
    }
    if (mounted) {
      setState(() {
        busy = false;
        wrong = said;
      });
    }
    return said == null;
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

/// What is not done yet, and why; nothing where all is.
class Outstanding extends StatelessWidget {
  const Outstanding(this.household, {super.key});
  final Household household;

  @override
  Widget build(BuildContext context) {
    final words = HouseholdStrings.of(context);
    final now = household.now;
    final lines = [
      // What is below is from before.
      if (household.trouble case final why? when now != null)
        Wrong(words.why(why)),
      if (now?.trouble case final why?) Wrong('${words.stuck} $why'),
      if (now != null && !now.settled && now.trouble == null) ...[
        Text(words.waiting, style: Theme.of(context).textTheme.titleSmall),
        if (now.waiting.isEmpty) Text(words.making),
      ],
      if (now != null)
        for (final waiting in now.waiting) ...[
          Text(words.waits(waiting, now)),
          if (waiting.why case final why?) Text(why, style: small(context)),
        ],
    ];
    if (lines.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: lines,
      ),
    );
  }
}

/// The top of a list: what it is, what it is for, and reading it again.
class Top extends StatelessWidget {
  const Top({
    super.key,
    required this.title,
    required this.text,
    required this.household,
  });

  final String title;
  final String text;
  final Household household;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            IconButton(
              tooltip: HouseholdStrings.of(context).again,
              icon: const Icon(Icons.refresh),
              onPressed: household.reading ? null : household.read,
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Text(text, style: small(context)),
      ),
    ],
  );
}

/// A name in the home, as it may be.
final _name = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');
bool isName(String name) => _name.hasMatch(name);

/// What someone may be called: 1 to 64 characters on one line.
bool isCalled(String text) =>
    text.isNotEmpty &&
    text.runes.length <= 64 &&
    !text.contains(RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]'));
