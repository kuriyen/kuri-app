// The household read, then one of its pages.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show Empty, NotRead;

import 'household.dart';
import 'strings.dart';

/// [child] once the household is known, in a column as wide as is read well.
class Known extends StatelessWidget {
  const Known({
    super.key,
    required this.household,
    required this.title,
    required this.child,
  });

  final Household household;
  final String title;
  final Widget Function(BuildContext context, Home now) child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: Material(
        type: MaterialType.transparency,
        child: ListenableBuilder(
          listenable: household,
          builder: (context, _) {
            final words = HouseholdStrings.of(context);
            if (household.now case final now?) return child(context, now);
            return switch (household.trouble) {
              null => const Center(child: CircularProgressIndicator()),
              final why when why.code == 'not_owner' => Empty(
                icon: Icons.lock_outline,
                title: title,
                body: words.why(why),
              ),
              final why => NotRead(
                words.why(why),
                tryAgain: words.tryAgain,
                again: household.read,
              ),
            };
          },
        ),
      ),
    ),
  );
}
