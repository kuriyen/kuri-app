// The drive's page: the places, and what the person is at in one of them;
// beside each other where there is room, one at a time where there is not.
// Where they are is the app's place (`spot.dart`).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';
import 'package:kuri_look/parts.dart';
import 'package:wabisabi/theme/wab_colors.dart';

import 'api.dart';
import 'drive.dart';
import 'file_view.dart';
import 'folder_view.dart';
import 'parts.dart';
import 'spot.dart';
import 'strings.dart';
import 'transfers_view.dart';
import 'trash_view.dart';

/// At this width and wider the places stand beside a folder, and at the
/// second a file stands beside its folder too.
const besideWidth = 760.0;
const threeWidth = 1100.0;
const _placesWidth = 220.0;
const _fileWidth = 360.0;

class DrivePage extends StatefulWidget {
  const DrivePage({super.key, required this.drive});
  final Drive drive;

  @override
  State<DrivePage> createState() => _DrivePageState();
}

class _DrivePageState extends State<DrivePage> {
  Drive get _drive => widget.drive;
  Host get _host => _drive.host;

  /// Where the person came from in this page, the last first of all: going up
  /// to where they just were is going back, and leaves no stop behind.
  final _before = <String>[];
  late String _here = _host.place.value;

  StreamSubscription<void>? _drops;

  @override
  void initState() {
    super.initState();
    _host.place.addListener(_moved);
    _host.seen.addListener(_look);
    unawaited(_drive.start());
  }

  @override
  void dispose() {
    _host.place.removeListener(_moved);
    _host.seen.removeListener(_look);
    unawaited(_drops?.cancel());
    super.dispose();
  }

  /// What is shared may have changed since.
  void _look() {
    if (_host.seen.value) unawaited(_drive.readPlaces());
  }

  /// By the browser's own way back, or by an address.
  void _moved() {
    final now = _host.place.value;
    if (now == _here) return;
    if (_before.isNotEmpty && _before.last == now) {
      _before.removeLast();
    } else {
      _before.clear();
    }
    _here = now;
  }

  /// Whether the places stand beside what is open.
  bool _wide = false;

  /// What is shown at [place]: with room for both, nothing is left to be
  /// chosen first, and the start is the first place.
  String _shows(String place) {
    final first = _drive.places?.firstOrNull;
    return _wide && first != null && Spot.of(place) is Start
        ? InFolder(first.id).written
        : place;
  }

  void _go(Spot to, {bool replace = false}) {
    final place = to.written;
    if (place == _here) return;
    if (!replace && _before.isNotEmpty && _shows(_before.last) == place) {
      return _host.back();
    }
    if (!replace) _before.add(_here);
    _here = place;
    _host.go(place, replace: replace);
  }

  /// The folder that files let go over the page are sent to.
  (Place, String)? _into;

  void _take((Place, String)? into) {
    _into = into;
    if (into == null) {
      unawaited(_drops?.cancel());
      _drops = null;
    } else {
      _drops ??= _host.dropped.listen((files) {
        if (_into case (final place, final path)?) {
          _drive.transfers.send(place, path, files);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_drive, _host.place]),
    builder: (context, _) => Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => _laidOut(context, box.maxWidth),
          ),
        ),
        Apart(child: TransfersView(transfers: _drive.transfers)),
      ],
    ),
  );

  Widget _laidOut(BuildContext context, double width) {
    final words = DriveStrings.of(context);
    final places = _drive.places;
    if (places == null || places.isEmpty) {
      _take(null);
      return switch (_drive.trouble) {
        final why? => Trouble(
          why: why,
          again: () => unawaited(_drive.readPlaces()),
        ),
        null when places == null => const Center(
          child: CircularProgressIndicator(),
        ),
        null => Empty(
          icon: Icons.folder_shared_outlined,
          title: words.nothingShared,
          body: words.nothingSharedWhy,
        ),
      };
    }
    final wide = _wide = width >= besideWidth;
    final spot = Spot.of(_shows(_host.place.value));
    if (spot is! Inside) {
      _take(null);
      return _places(context, places, null);
    }
    final place = _drive.place(spot.id);
    final folder = switch (spot) {
      InFolder(:final path) => path,
      AtFile(:final path) when width >= threeWidth => folderOf(path),
      _ => null,
    };
    _take(
      place != null && place.write && folder != null ? (place, folder) : null,
    );
    final pane = place == null
        ? _notHere(context)
        : _pane(place, spot, folder, wide);
    if (!wide) return _over(pane);
    final line = VerticalDivider(
      width: 1,
      color: WabColors.of(context).lineColor,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: _placesWidth,
          child: Apart(child: _places(context, places, spot.id)),
        ),
        line,
        Expanded(child: Apart(child: _over(pane))),
        if (place != null && spot is AtFile && folder != null) ...[
          line,
          SizedBox(
            width: _fileWidth,
            child: Apart(child: _file(place, spot.path, closes: true)),
          ),
        ],
      ],
    );
  }

  Widget _pane(Place place, Inside spot, String? folder, bool wide) {
    if (folder != null) {
      return FolderView(
        key: ValueKey(('folder', place.id)),
        drive: _drive,
        place: place,
        path: folder,
        chosen: spot is AtFile ? spot.path : null,
        toFolder: (path) => _go(InFolder(place.id, path)),
        toFile: (path) => _go(AtFile(place.id, path), replace: spot is AtFile),
        toTrash: () => _go(InTrash(place.id)),
        toStart: () => _go(const Start()),
        back: wide
            ? null
            : () => _go(
                folder.isEmpty
                    ? const Start()
                    : InFolder(place.id, folderOf(folder)),
              ),
      );
    }
    return switch (spot) {
      AtFile(:final path) => _file(place, path, closes: false),
      _ => TrashView(
        key: ValueKey(('trash', place.id)),
        drive: _drive,
        place: place,
        onBack: () => _go(InFolder(place.id)),
      ),
    };
  }

  Widget _file(Place place, String path, {required bool closes}) => FileView(
    key: ValueKey(('file', place.id)),
    drive: _drive,
    place: place,
    path: path,
    closes: closes,
    onClose: () => _go(InFolder(place.id, folderOf(path))),
    toFolder: (path) => _go(InFolder(place.id, path), replace: true),
    toFile: (path) => _go(AtFile(place.id, path), replace: true),
  );

  Widget _notHere(BuildContext context) {
    final words = DriveStrings.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Empty(
            icon: Icons.folder_off_outlined,
            title: words.notHere,
            body: words.notHereWhy,
          ),
          TextButton(
            onPressed: () => _go(const Start()),
            child: Text(words.toStart),
          ),
        ],
      ),
    );
  }

  Widget _places(BuildContext context, List<Place> places, String? chosen) {
    final wab = WabColors.of(context);
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
            child: Semantics(
              header: true,
              child: Text(
                DriveStrings.of(context).drive,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ),
          for (final place in places)
            ListTile(
              key: ValueKey(place.id),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              selected: place.id == chosen,
              selectedColor: wab.textColor,
              selectedTileColor: wab.accentColor.withValues(alpha: 0.18),
              leading: Icon(iconOfPlace(place.kind)),
              title: Text(
                place.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: place.own
                  ? Text(DriveStrings.of(context).own, style: small(context))
                  : null,
              onTap: () => _go(InFolder(place.id)),
            ),
        ],
      ),
    );
  }

  /// [pane], and over it where files would go that are dragged there.
  Widget _over(Widget pane) => ValueListenableBuilder(
    valueListenable: _host.dragged,
    builder: (context, dragged, pane) => Stack(
      fit: StackFit.expand,
      children: [
        pane!,
        if (_into case (final place, final path)? when dragged)
          IgnorePointer(
            child: Container(
              margin: const EdgeInsets.all(8),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: WabColors.of(
                  context,
                ).surfaceColor.withValues(alpha: 0.92),
                border: Border.all(
                  color: WabColors.of(context).accentColor,
                  width: 2,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                DriveStrings.of(
                  context,
                ).dropHere(path.isEmpty ? place.name : nameOf(path)),
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    ),
    child: pane,
  );
}
