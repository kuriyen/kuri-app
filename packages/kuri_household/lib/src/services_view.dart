// The owners' page of the home's services: which it runs, which it could, and
// why one that it should does not.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show askSure, small;

import 'doing.dart';
import 'household.dart';
import 'page_frame.dart';
import 'strings.dart';

class ServicesView extends StatefulWidget {
  const ServicesView({
    super.key,
    required this.household,
    this.next = const {},
  });
  final Household household;

  /// What an owner says of a service once the home runs it, by its name: goes
  /// to where that is said.
  final Map<String, VoidCallback> next;

  @override
  State<ServicesView> createState() => _ServicesViewState();
}

class _ServicesViewState extends State<ServicesView> with Doing {
  @override
  Household get household => widget.household;

  /// The one pressed last: what went wrong is said there, and that it starts.
  String? _at;

  Future<void> _add(Service service) async {
    _at = service.name;
    final words = HouseholdStrings.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final done = await doing(
      () => household.addService(service.name),
      made: (now) => now.service(service.name)?.added ?? false,
    );
    if (done && service.given && mounted) {
      messenger?.showSnackBar(SnackBar(content: Text(words.addedNow)));
    }
  }

  Future<void> _remove(Service service) async {
    final words = HouseholdStrings.of(context);
    final sure = await askSure(
      context,
      title: words.stopSure(words.service(service.name)),
      text: words.stopWhy,
      no: words.cancel,
      yes: words.remove,
    );
    if (!sure || !mounted) return;
    _at = service.name;
    await doing(
      () => household.removeService(service.name),
      made: (now) => !(now.service(service.name)?.added ?? false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final words = HouseholdStrings.of(context);
    return Known(
      household: household,
      title: words.services,
      child: (context, now) => ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Top(
            title: words.services,
            text: words.servicesWhy,
            household: household,
          ),
          Outstanding(household),
          for (final service in now.services) _tile(context, words, service),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, HouseholdStrings words, Service service) {
    final name = words.service(service.name);
    final here = _at == service.name;
    final (state, icon) = switch (service) {
      Service(added: false) => (words.notAdded, Icons.circle_outlined),
      Service(runs: true, needs: null) => (
        words.runs,
        Icons.check_circle_outline,
      ),
      Service(runs: true) => (words.runs, Icons.info_outline),
      _ => (words.notRunning, Icons.error_outline),
    };
    return ListTile(
      key: ValueKey(service.name),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
      leading: Icon(icon),
      title: Text(name),
      subtitleTextStyle: Theme.of(context).textTheme.bodyMedium,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (words.serviceWhy[service.name] case final what?)
            Text(what, style: small(context)),
          Text(state),
          if (!service.given) Text(words.ownersOnly),
          if (service.added && !service.runs)
            if (service.why case final why?) Wrong(why),
          if (service.added)
            if (service.needs case (final what, final detail)?) ...[
              Text(words.lacks[what]!),
              // That there is no library yet says all there is to it.
              if (what != Lacks.library) Text(detail, style: small(context)),
            ],
          if (here && busy && !service.added) Text(words.starting),
          if (here)
            if (wrong case final wrong?) Wrong(wrong),
          if (service.added && service.runs)
            if ((widget.next[service.name], words.serviceNext[service.name])
                case (final go?, final what?))
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: go,
                child: Text(what),
              ),
        ],
      ),
      trailing: service.added
          ? TextButton(
              onPressed: busy ? null : () => _remove(service),
              child: Text(words.remove, semanticsLabel: words.removeThis(name)),
            )
          : FilledButton(
              onPressed: busy ? null : () => _add(service),
              child: Text(
                words.addService,
                semanticsLabel: words.addThis(name),
              ),
            ),
    );
  }
}
