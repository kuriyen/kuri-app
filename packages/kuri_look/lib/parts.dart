// What more than one part of the pages is drawn with.

import 'package:flutter/material.dart';
import 'package:wabisabi/theme/wab_colors.dart';

/// Below this width a part of a page lays itself out for a phone.
const narrowWidth = 600.0;

/// A section's name, how many it holds, and what can be done with them.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    required this.count,
    this.action,
  });

  final String title;
  final int count;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final text = Theme.of(context).textTheme;
    // The larger the text, the wider a line has to be to hold both.
    final under =
        action != null &&
        MediaQuery.sizeOf(context).width <
            MediaQuery.textScalerOf(context).scale(320);
    final line = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(title, style: text.titleLarge),
        const SizedBox(width: 10),
        Text('$count', style: text.titleMedium?.copyWith(color: wab.hintColor)),
        const SizedBox(width: 16),
        Expanded(child: Divider(color: wab.lineColor)),
        if (action != null && !under) ...[const SizedBox(width: 8), action!],
      ],
    );
    if (!under) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line,
        Align(alignment: Alignment.centerRight, child: action),
      ],
    );
  }
}

/// What stands where there is nothing to show, and why.
class Empty extends StatelessWidget {
  const Empty({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: wab.lineColor),
            const SizedBox(height: 16),
            Text(title, style: text.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              body,
              style: text.bodyMedium?.copyWith(color: wab.hintColor),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// A part of the page that is read out as one, before what follows it.
///
/// Flutter reads what lies side by side in an order it takes from where each
/// thing is, so one that comes or goes may change places for the rest. In a
/// browser a field that changes places loses the keyboard: it is in a part,
/// where only what is in it can move it.
class Apart extends StatelessWidget {
  const Apart({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, explicitChildNodes: true, child: child);
}

/// The top of a pane: what it shows, and what can be done there.
class Bar extends StatelessWidget {
  const Bar({
    super.key,
    required this.title,
    this.back,
    this.backTo,
    this.actions = const [],
  }) : assert(back == null || backTo != null);

  final Widget title;
  final VoidCallback? back;

  /// Where [back] leads, said to whoever does not see it. Needed where [back]
  /// is.
  final String? backTo;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 56),
    padding: EdgeInsets.fromLTRB(back == null ? 20 : 4, 6, 8, 6),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: WabColors.of(context).lineColor),
      ),
    ),
    child: Row(
      children: [
        if (back != null)
          IconButton(
            tooltip: backTo,
            icon: const Icon(Icons.arrow_back),
            onPressed: back,
          ),
        Expanded(child: title),
        ...actions,
      ],
    ),
  );
}

/// [text] where something would be shown, and a way to try again.
class NotRead extends StatelessWidget {
  const NotRead(
    this.text, {
    super.key,
    required this.tryAgain,
    required this.again,
  });

  final String text;
  final String tryAgain;
  final VoidCallback again;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          TextButton(onPressed: again, child: Text(tryAgain)),
        ],
      ),
    ),
  );
}

/// Small letters under or beside something.
TextStyle small(BuildContext context) =>
    TextStyle(fontSize: 13, color: WabColors.of(context).mutedColor);

/// Asks before something that is not taken back lightly; whether it is to be.
Future<bool> askSure(
  BuildContext context, {
  required String title,
  required String text,
  required String no,
  required String yes,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(no),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;
