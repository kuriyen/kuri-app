/// A dot: an account, a person's or an agent's. Chat draws lines between
/// dots. Anything grouped over them, such as an organisation, is another
/// layer's, not carried here.
final class Dot {
  const Dot({
    required this.id,
    required this.name,
    this.kind = DotKind.person,
    this.agentOf,
    this.standsIn = false,
    this.gone = false,
  });

  /// The id the backend's contracts use for it, handed to [Backend] as it
  /// is. Opaque: never parsed, never shown.
  final String id;
  final String name;
  final DotKind kind;

  /// For an agent, the id of the dot it acts for.
  final String? agentOf;

  /// Not somebody the home named, but in the place of whoever is here until
  /// it does. Whoever [Who.changes] gives next is the same account.
  final bool standsIn;

  /// Nobody the shell can name: they left, or there never was one. [name]
  /// says so in its words. Not said of one it could not ask about.
  final bool gone;

  /// Equal in every field: whether it is the same dot is [id]'s to say.
  @override
  bool operator ==(Object other) =>
      other is Dot &&
      other.id == id &&
      other.name == name &&
      other.kind == kind &&
      other.agentOf == agentOf &&
      other.standsIn == standsIn &&
      other.gone == gone;

  @override
  int get hashCode => Object.hash(id, name, kind, agentOf, standsIn, gone);
}

enum DotKind { person, agent }

/// Who is signed in, and what they may do.
abstract interface class Who {
  /// Who is signed in now, or null when nobody is.
  Dot? get me;

  /// [me] now, as soon as it is listened to, then each time it changes: a
  /// different dot when another account is chosen, null when signed out.
  /// The first value closes the gap between reading [me] and listening.
  /// Never an error; done only when the
  /// shell is disposed.
  ///
  /// A package that sees a different id, or null, drops everything it
  /// holds for the one before, and every answer still on its way to them.
  /// Only the id counts: a dot renamed is the same dot,
  /// and nothing is dropped. Nor is anything after one that stood in
  /// ([Dot.standsIn]): that was the same person, not named yet. Each package
  /// tests this.
  Stream<Dot?> get changes;

  /// Whether [me] may do [action] (`chat.send`), on [on] if given.
  bool may(String action, {String? on});

  /// The dots with [ids], those [me] cannot reach too: whoever wrote a
  /// message may have left since. The shell names one that nobody knows any
  /// more, so that no page ever shows an id.
  Future<Map<String, Dot>> named(Iterable<String> ids);

  /// Dots [me] can reach whose name or address matches [query], a page at
  /// a time. With `more` and no `next` there are others that no page leads
  /// to: more of the name finds them.
  Future<({List<Dot> dots, String? next, bool more})> reachable(
    String query, {
    String? cursor,
  });
}
