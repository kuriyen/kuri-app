// This page's own part of the settings: who is here, how it looks, and the way to ask for
// a change to it.

import 'package:flutter/material.dart';
import 'package:kuri_frame/kuri_frame.dart' show ShellWords;

import 'words.dart';

class HomeSettings extends StatelessWidget {
  const HomeSettings({
    super.key,
    required this.here,
    required this.dark,
    required this.onDark,
    this.askForAChange,
  });

  /// What whoever is here is called; empty where the home does not say.
  final String here;

  /// Null follows the system's.
  final bool? dark;
  final void Function(bool? dark) onDark;

  /// Leads to the home's setup page, where changes are asked for: never
  /// here, for this program is what a change changes.
  final VoidCallback? askForAChange;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final words = HomeWords.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(ShellWords.of(context).settings, style: text.headlineSmall),
        if (here.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(words.pairedFor(here), style: text.bodyMedium),
        ],
        const SizedBox(height: 24),
        Text(words.appearance, style: text.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<bool?>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: null, label: Text(words.system)),
            ButtonSegment(value: false, label: Text(words.light)),
            ButtonSegment(value: true, label: Text(words.dark)),
          ],
          selected: {dark},
          onSelectionChanged: (to) => onDark(to.single),
        ),
        if (askForAChange case final ask?) ...[
          const SizedBox(height: 24),
          Text(words.thisApp, style: text.titleMedium),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.edit_note),
            label: Text(words.askForAChange),
            onPressed: ask,
          ),
        ],
      ],
    );
  }
}
