// The shell's own settings: who is here, how it looks, and the way to ask for
// a change to it.

import 'package:flutter/material.dart';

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Settings', style: text.headlineSmall),
        if (here.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Paired for $here', style: text.bodyMedium),
        ],
        const SizedBox(height: 24),
        Text('Appearance', style: text.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<bool?>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: null, label: Text('System')),
            ButtonSegment(value: false, label: Text('Light')),
            ButtonSegment(value: true, label: Text('Dark')),
          ],
          selected: {dark},
          onSelectionChanged: (to) => onDark(to.single),
        ),
        if (askForAChange case final ask?) ...[
          const SizedBox(height: 24),
          Text('This app', style: text.titleMedium),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.edit_note),
            label: const Text('Ask for a change'),
            onPressed: ask,
          ),
        ],
      ],
    );
  }
}
