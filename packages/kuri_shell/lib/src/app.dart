import 'package:flutter/widgets.dart';

import 'backend.dart';
import 'host.dart';
import 'who.dart';

/// One app in a shell's list. Adding an app is adding one of these, and
/// nothing else in the shell changes.
sealed class Entry {
  const Entry({required this.id, required this.names, required this.icon});

  /// `chat`: in addresses, beside what it keeps, and what others open it
  /// by. It never changes.
  final String id;

  /// What it is called, by language tag. `en` is always there.
  final Map<String, String> names;
  final IconData icon;
}

/// An app that runs in a program of its own, with its own pairing: one that
/// may do what this shell's program must not be able to. The shell only
/// opens it, at the address the home gives, and lists it if there is one.
final class Elsewhere extends Entry {
  const Elsewhere({
    required super.id,
    required super.names,
    required super.icon,
  });
}

/// An app that runs in the shell, and what it tells the shell about itself.
final class KuriApp extends Entry {
  const KuriApp({
    required super.id,
    required super.names,
    required super.icon,
    required this.contracts,
    required this.start,
    this.small = false,
    this.settings = false,
    this.outside = const {},
  });

  /// The contracts it calls, each a service's name and the version of what
  /// is asked of it: `chat/1` is the service `chat`, so whoever pairs a shell
  /// can work out from its list what the pairing has to reach
  /// ([services]). The shell refuses the app any other contract,
  /// which keeps this list true. It guards nothing: apps in one program are
  /// not kept apart, and what a program may do is what it was paired for.
  final Set<String> contracts;

  /// The services of [contracts], as a home names them.
  Set<String> get services => {
    for (final c in contracts) c.substring(0, c.lastIndexOf('/')),
  };

  /// The origins outside the home that it reads by [Host.fetch] or shows
  /// pictures from. Whoever serves the page lets it reach these and no more.
  final Set<String> outside;

  /// Whether it can be drawn small ([Running.small]), and whether it has
  /// settings of its own ([Running.settings]).
  final bool small;
  final bool settings;

  final Running Function(Shell shell) start;
}

/// All that an app is given.
final class Shell {
  const Shell({required this.who, required this.backend, required this.host});

  final Who who;
  final Backend backend;
  final Host host;
}

/// An app at work for one account. The shell starts one when somebody comes
/// and stops it when they go, so it never sees two accounts. It is started
/// before its page is first shown, and may never be: it does then only what
/// notices need, and reads the rest once [page] is built.
abstract class Running {
  Widget page(BuildContext context);

  /// The page in a small window, over other apps.
  Widget small(BuildContext context) => page(context);

  /// Its part of the shell's settings.
  Widget settings(BuildContext context) => const SizedBox.shrink();

  /// Something would be lost if it were stopped now. For a tab being
  /// closed, which waits for nothing.
  bool get loses => false;

  /// Saves what it can, and answers whether it may be stopped with nothing
  /// lost. Asked before signing out and before loading a new version; on a
  /// no, the shell asks the person.
  Future<bool> settle() async => !loses;

  void stop() {}
}
