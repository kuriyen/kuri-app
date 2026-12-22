// Where in the drive a person is, as the app's place writes it.

/// `in/PLACE/PATH` is a folder, `at/PLACE/PATH` a file, `trash/PLACE` what was
/// removed from a place, and anything else the start. Each name is written as
/// in an address.
sealed class Spot {
  const Spot();

  factory Spot.of(String place) {
    final [kind, ...names] = place.split('/');
    if (names.isEmpty) return const Start();
    final List<String> plain;
    try {
      plain = [for (final name in names) Uri.decodeComponent(name)];
    } on ArgumentError {
      return const Start();
    }
    final [id, ...path] = plain;
    // A name that holds a slash would be another path than the one written.
    if (id.isEmpty || path.any((n) => n.isEmpty || n.contains('/'))) {
      return const Start();
    }
    return switch (kind) {
      'in' => InFolder(id, path.join('/')),
      'at' when path.isNotEmpty => AtFile(id, path.join('/')),
      'trash' when path.isEmpty => InTrash(id),
      _ => const Start(),
    };
  }

  String get written;

  static String _written(String kind, String id, [String path = '']) => [
    kind,
    Uri.encodeComponent(id),
    if (path.isNotEmpty) ...path.split('/').map(Uri.encodeComponent),
  ].join('/');
}

final class Start extends Spot {
  const Start();
  @override
  String get written => '';
}

/// Somewhere in the place [id].
sealed class Inside extends Spot {
  const Inside(this.id);
  final String id;
}

final class InFolder extends Inside {
  const InFolder(super.id, [this.path = '']);
  final String path;
  @override
  String get written => Spot._written('in', id, path);
}

final class AtFile extends Inside {
  const AtFile(super.id, this.path);
  final String path;
  @override
  String get written => Spot._written('at', id, path);
}

final class InTrash extends Inside {
  const InTrash(super.id);
  @override
  String get written => Spot._written('trash', id);
}
