import 'source.dart';

/// Whether this person's Tinker can be asked for, and how the last question
/// for it stands (`docs/tinker.md`, "Linking").
sealed class Linking {
  const Linking();

  /// How [state] says it stands, the map that `linking` answers with. What
  /// only a newer bridge says is as if nobody was asked.
  factory Linking.of(Map<Object?, Object?> state) {
    String text(String key) => switch (state[key]) {
      final String text => text,
      _ => '',
    };
    return switch (state['state']) {
      'asked' => Waits(
        switch (state['until']) {
          final int until => until,
          _ => 0,
        },
        text('in'),
        // Another scheme does something else than show a page.
        switch (Uri.tryParse(text('open'))) {
          final open? when open.isScheme('https') && open.host.isNotEmpty =>
            open,
          _ => null,
        },
      ),
      'linked' => const Agreed(),
      'ended' => Offered(ended: text('how'), why: text('why')),
      _ => const Offered(),
    };
  }
}

/// It is not known yet.
class Unknown extends Linking {
  /// Until the bridge says.
  const Unknown();
}

/// There is nothing to ask here: the home's bridge links nobody, or not from
/// this device.
class NotOffered extends Linking {
  /// Because of what the bridge or the gateway said.
  const NotOffered();
}

/// They can be asked. If they were before, that is over.
class Offered extends Linking {
  /// Nobody was asked, or that [ended] so.
  const Offered({this.ended, this.why = '', this.fault});

  /// How the last question ended: `refused`, `expired` and so on.
  final String? ended;

  /// The other side's own words on it.
  final String why;

  /// Why the question could not be put just now.
  final TinkerFault? fault;
}

/// The question waits for them, in another app.
class Waits extends Linking {
  /// In the app called [place], at [open], until [until].
  const Waits(this.until, this.place, [this.open]);

  /// When it lapses, in milliseconds since 1970-01-01 UTC.
  final int until;

  /// What the app is called.
  final String place;

  /// Where that app shows it, if it can be opened from here.
  final Uri? open;
}

/// They agreed.
class Agreed extends Linking {
  /// The conversation can be followed now.
  const Agreed();
}
