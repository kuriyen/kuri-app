// What more than one of chat's pages is drawn with.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:wabisabi/theme/wab_colors.dart';
import 'package:wabisabi/theme/wab_theme.dart' show kWabHansMonoFallback;

import 'api.dart';
import 'blocks.dart';
import 'names.dart';
import 'strings.dart';

/// Someone's sign: the first letter of their name; an agent's is a robot, so
/// that nobody takes one for a person.
class Sign extends StatelessWidget {
  const Sign({super.key, this.dot, this.group = false, this.size = 36});

  final Dot? dot;
  final bool group;
  final double size;

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final name = dot?.name ?? '';
    final icon = group
        ? Icons.group_outlined
        : dot?.kind == DotKind.agent
        ? Icons.smart_toy_outlined
        : null;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: wab.lineColor.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: icon != null
            ? Icon(icon, size: size * 0.55, color: wab.textColor)
            : Text(
                name.isEmpty ? '' : name.characters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: size * 0.45, color: wab.textColor),
              ),
      ),
    );
  }
}

/// Whether [url] is one that a page may open: a page or a letter.
Uri? openable(String url) {
  final uri = Uri.tryParse(url);
  return switch (uri?.scheme) {
    'http' || 'https' when uri!.host.isNotEmpty => uri,
    'mailto' when uri!.path.isNotEmpty => uri,
    _ => null,
  };
}

/// What a message says.
class Said extends StatefulWidget {
  const Said({
    super.key,
    required this.blocks,
    required this.names,
    required this.openLink,
    this.style,
    this.after,
  });

  final List<Block> blocks;
  final Names names;
  final void Function(Uri link) openLink;
  final TextStyle? style;

  /// Said in small letters behind it all.
  final String? after;

  @override
  State<Said> createState() => _SaidState();
}

class _SaidState extends State<Said> {
  final _taps = <String, TapGestureRecognizer>{};

  @override
  void dispose() {
    for (final tap in _taps.values) {
      tap.dispose();
    }
    super.dispose();
  }

  InlineSpan _span(BuildContext context, Block block) {
    final wab = WabColors.of(context);
    final words = ChatStrings.of(context);
    // The kit has no colour of its own that small text can be read in: what
    // is called or leads somewhere is told by its weight, ground and line.
    final called = TextStyle(
      fontWeight: FontWeight.w600,
      backgroundColor: wab.accentColor.withValues(alpha: 0.16),
    );
    switch (block) {
      case Words(:final text):
        return TextSpan(text: text);
      case Call(:final dot):
        final name = widget.names.of(dot);
        final tell = WhoIs.of(context);
        return TextSpan(
          text: '@$name',
          mouseCursor: tell == null ? null : SystemMouseCursors.click,
          recognizer: tell == null
              ? null
              : ((_taps['@$dot'] ??= TapGestureRecognizer())
                  ..onTap = () => tell(dot)),
          style: widget.names.isMe(dot)
              ? called.copyWith(
                  backgroundColor: wab.accentColor.withValues(alpha: 0.4),
                )
              : called,
        );
      case CallAll():
        return TextSpan(text: '@${words.everyone}', style: called);
      case Link(:final url, :final text):
        final to = openable(url);
        if (to == null) return TextSpan(text: text ?? url);
        return TextSpan(
          children: [
            TextSpan(
              text: text ?? url,
              style: TextStyle(
                decoration: TextDecoration.underline,
                decorationColor: wab.accentColor,
                decorationThickness: 2,
              ),
              mouseCursor: SystemMouseCursors.click,
              recognizer: _taps[url] ??= TapGestureRecognizer()
                ..onTap = () => widget.openLink(to),
            ),
            // Words of its own may say anything, and so may what an address
            // has before its host: so where it leads is said.
            if (text != null && text != url || to.userInfo.isNotEmpty)
              TextSpan(
                text: ' (${to.host.isEmpty ? to.path : to.host})',
                style: TextStyle(color: wab.mutedColor),
              ),
          ],
        );
      case Code() || Unknown():
        return TextSpan(
          text: words.cannotShow,
          style: TextStyle(color: wab.mutedColor),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wab = WabColors.of(context);
    final style = (Theme.of(context).textTheme.bodyLarge ?? const TextStyle())
        .merge(widget.style);
    final parts = <Widget>[];
    var line = <InlineSpan>[];
    void flush() {
      if (line.isEmpty) return;
      parts.add(Text.rich(TextSpan(children: line), style: style));
      line = [];
    }

    for (final block in widget.blocks) {
      if (block is Code) {
        flush();
        parts.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: wab.lineColor.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(6),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(10),
              child: Text(
                block.text,
                style: TextStyle(
                  fontFamily: kWabHansMonoFallback.first,
                  fontFamilyFallback: kWabHansMonoFallback,
                  fontSize: 13,
                  height: 1.45,
                  color: style.color,
                ),
              ),
            ),
          ),
        );
      } else {
        line.add(_span(context, block));
      }
    }
    if (widget.after case final after?) {
      line.add(
        TextSpan(
          text: line.isEmpty ? after : '  $after',
          style: TextStyle(fontSize: 12, color: wab.mutedColor),
        ),
      );
    }
    flush();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: parts,
    );
  }
}

/// Says that something did not work, and why.
void tellTrouble(BuildContext context, Object e) {
  final words = ChatStrings.of(context);
  tell(context, e is BackendError ? words.why(e) : words.trouble);
}

void tell(BuildContext context, String what) => ScaffoldMessenger.maybeOf(
  context,
)?.showSnackBar(SnackBar(content: Text(what)));

/// What was last said in [c], in one line: by whom, where that is not plain.
String previewOf(ChatStrings words, Names names, Conversation c, Message m) {
  final says = m.recalled
      ? words.takenBack
      : inOneLine(
          m.blocks,
          (dot) => dot == null ? words.everyone : names.of(dot),
        );
  if (names.isMe(m.by)) return '${words.you}: $says';
  return c.isGroup ? '${names.of(m.by)}: $says' : says;
}
