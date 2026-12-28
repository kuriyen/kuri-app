import 'package:flutter/material.dart';

/// Put over its apps by a shell that can say more of a dot than what they are
/// called: what an app does when someone's name or sign is pressed.
class WhoIs extends InheritedWidget {
  const WhoIs({super.key, required this.tell, required super.child});

  /// Tells who [dot] is, over the page at [context]; or over a sheet that lies
  /// on it, which goes too when that leads to another app.
  final void Function(BuildContext context, String dot) tell;

  /// What tells who a dot is; null in a shell that cannot, where a name is a
  /// name.
  static void Function(String dot)? of(BuildContext context) {
    final here = context.dependOnInheritedWidgetOfExactType<WhoIs>();
    return here == null ? null : (dot) => here.tell(context, dot);
  }

  // The same words may tell otherwise: only a press asks.
  @override
  bool updateShouldNotify(WhoIs old) => tell != old.tell;
}

/// [child], which names [dot] or is their sign, to be pressed where the shell
/// tells who they are. A [sign] stands beside a name that can be pressed too:
/// neither the keys nor whoever has the page read out come to it.
class Someone extends StatelessWidget {
  const Someone({
    super.key,
    required this.dot,
    required this.child,
    this.sign = false,
  });

  final String? dot;
  final bool sign;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tell = WhoIs.of(context);
    final dot = this.dot;
    if (tell == null || dot == null) return child;
    final pressed = Material(
      type: MaterialType.transparency,
      child: InkWell(
        canRequestFocus: !sign,
        excludeFromSemantics: sign,
        borderRadius: BorderRadius.circular(4),
        onTap: () => tell(dot),
        child: child,
      ),
    );
    return sign
        ? pressed
        : Semantics(container: true, button: true, child: pressed);
  }
}
