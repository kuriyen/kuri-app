// The depot as it is: its kinds, a kind's names, a name's versions and what is
// in one, and those picked to be delivered to the home's share.

import 'package:flutter/material.dart';
import 'package:kuri_home/words.dart';
import 'package:kuri_home/depot.dart';
import 'package:kuri_home/format.dart';

import 'download.dart';
import 'download_view.dart';
import 'front.dart';

class Browse extends StatelessWidget {
  const Browse({super.key, required this.front});

  final Front front;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (front.depotTrouble case final why?) ...[
              Text('The depot does not answer. ${inWords(why)}'),
              TextButton(
                onPressed: () {
                  front.tryDepot().ignore();
                  front.showSpace().ignore();
                },
                child: const Text('Try again'),
              ),
            ] else if (front.kinds.isEmpty)
              const Text('The depot is empty.'),
            if (front.unread case final unread?) ...[
              Text('${unread.what} could not be read. ${inWords(unread.why)}'),
              TextButton(
                onPressed: unread.again,
                child: const Text('Try again'),
              ),
            ],
            for (final k in front.kinds)
              ChoiceChip(
                label: Text('${k.kind}  ${k.names}'),
                selected: front.kind == k.kind,
                onSelected: (_) => front.showNames(k.kind).ignore(),
              ),
          ],
        ),
        if (front.space case final space?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              [
                '${size(space.blobs)} kept here',
                if (space.disk case (:final total, :final free))
                  '${size(free)} free of ${size(total)}',
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 16),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Names(front: front)),
              const VerticalDivider(),
              Expanded(child: Versions(front: front)),
            ],
          ),
        ),
        const Divider(),
        Basket(front: front),
      ],
    ),
  );
}

class Names extends StatelessWidget {
  const Names({super.key, required this.front});

  final Front front;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      if (front.kind != null)
        ListTile(
          title: Text(front.kind!, style: const TextStyle(fontSize: 18)),
        ),
      for (final n in front.names)
        ListTile(
          selected: front.name == n.name,
          title: Text(n.name),
          subtitle: Text(
            [
              '${n.versions} version${n.versions == 1 ? '' : 's'}',
              for (final MapEntry(:key, :value) in n.channels.entries)
                '$key: $value',
            ].join(' · '),
          ),
          onTap: () => front.showVersions(n.name).ignore(),
        ),
      if (front.namesNext != null)
        TextButton(
          onPressed: () => front.showNames(front.kind!, more: true).ignore(),
          child: const Text('More'),
        ),
    ],
  );
}

class Versions extends StatelessWidget {
  const Versions({super.key, required this.front});

  final Front front;

  @override
  Widget build(BuildContext context) {
    final detail = front.detail;
    return ListView(
      children: [
        if (front.name != null)
          ListTile(
            title: Text(front.name!, style: const TextStyle(fontSize: 18)),
          ),
        for (final v in front.versions)
          ListTile(
            selected:
                detail?.version == v.version && detail?.name == front.name,
            leading: Checkbox(
              value: front.selected.containsKey(v.manifest),
              onChanged: (on) => front.select(
                Pick(front.kind!, front.name!, v.version, v.manifest),
                on ?? false,
              ),
            ),
            title: Text(v.version),
            subtitle: Text(when(v.published)),
            onTap: () =>
                front.showDetail(front.kind!, front.name!, v.version).ignore(),
          ),
        if (front.versionsNext != null)
          TextButton(
            onPressed: () =>
                front.showVersions(front.name!, more: true).ignore(),
            child: const Text('More'),
          ),
        if (detail != null)
          Detail(
            manifest: detail,
            downloads: front.downloads,
            depot: front.depot,
          ),
      ],
    );
  }
}

class Detail extends StatelessWidget {
  const Detail({
    super.key,
    required this.manifest,
    required this.downloads,
    required this.depot,
  });

  final Manifest manifest;
  final Downloads downloads;
  final Depot depot;

  @override
  Widget build(BuildContext context) {
    final m = manifest;
    final muted = TextStyle(color: Theme.of(context).colorScheme.outline);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            m.isList
                ? 'A list of ${m.deps.length}; delivering it delivers each.'
                : '${m.files.length} file${m.files.length == 1 ? '' : 's'}',
          ),
          const SizedBox(height: 8),
          if (offersDownload(m))
            AppFiles(manifest: m, downloads: downloads, depot: depot)
          else
            Table(
              columnWidths: const {1: IntrinsicColumnWidth()},
              children: [
                if (m.isList)
                  for (final d in m.deps)
                    TableRow(
                      children: [
                        Text('${d.kind} ${d.name}'),
                        Text(d.req, style: muted),
                      ],
                    )
                else
                  for (final f in m.files)
                    TableRow(
                      children: [
                        Text(f.path),
                        Text(size(f.size), style: muted),
                      ],
                    ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The widest the choice of layout grows to.
const _layoutWidth = 380.0;

class Basket extends StatelessWidget {
  const Basket({super.key, required this.front});

  final Front front;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (front.selected.isEmpty) const Text('Nothing selected.'),
          for (final p in front.selected.values)
            InputChip(
              label: Text('${p.kind} · ${p.name} · ${p.version}'),
              onDeleted: () => front.select(p, false),
            ),
        ],
      ),
      const SizedBox(height: 8),
      // Wraps on a narrow screen rather than overflowing it.
      Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // At most this wide, a choice cut short where it does not fit,
          // rather than as wide as the longest and over a narrow screen's
          // edge.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _layoutWidth),
            child: DropdownButton<Layout>(
              isExpanded: true,
              value: front.layout,
              onChanged: (l) => front.setLayout(l!),
              items: const [
                DropdownMenuItem(
                  value: Layout.tree,
                  child: Text(
                    'kind / name / version / files',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                DropdownMenuItem(
                  value: Layout.flat,
                  child: Text(
                    'kind / files (for MO2, a game\'s mod folder)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: front.selected.isEmpty || front.delivering
                ? null
                : () => front.deliver().catchError((_) => const <Delivered>[]),
            child: const Text('Deliver to the share'),
          ),
        ],
      ),
      if (front.result.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: SelectableText(
            front.result,
            style: TextStyle(
              fontFamily: 'monospace',
              color: front.resultIsError
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
          ),
        ),
    ],
  );
}
