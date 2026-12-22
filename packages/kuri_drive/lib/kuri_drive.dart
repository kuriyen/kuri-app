/// A home's files, in the folders it shares, as an app of whatever shell it
/// is listed in.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:kuri_shell/kuri_shell.dart';

import 'src/api.dart' show driveContract, folderOf;
import 'src/drive.dart';
import 'src/drive_page.dart';
import 'src/spot.dart';
import 'src/strings.dart';
import 'src/transfers.dart';

/// Its places: `in/PLACE/PATH`, a folder, `at/PLACE/PATH`, a file, and
/// `trash/PLACE`, each name written as in an address.
const driveApp = KuriApp(
  id: 'drive',
  names: {'en': 'Drive', 'zh': '文件'},
  icon: Icons.folder_outlined,
  contracts: {driveContract},
  start: _Drive.new,
);

class _Drive extends Running {
  _Drive(Shell shell) : _drive = Drive(shell) {
    _drive.transfers.finished = _tell;
  }

  final Drive _drive;

  /// Whoever went elsewhere meanwhile is told that their files arrived, or
  /// that they are waited for.
  void _tell(List<Job> jobs) {
    final words = DriveStrings.forLocale(PlatformDispatcher.instance.locale);
    int count(Stage stage) => jobs.where((j) => j.stage == stage).length;
    final says = [
      if (count(Stage.done) case final n when n > 0) words.allSent(n),
      if (count(Stage.failed) case final n when n > 0) words.someFailed(n),
      if (count(Stage.asking) case final n when n > 0) words.someAsk(n),
    ];
    if (says.isEmpty) return;
    final last = jobs.last;
    _drive.host.notify(
      Notice(
        id: 'transfers',
        title: words.drive,
        body: words.sentence(says),
        place: InFolder(last.place.id, folderOf(last.path)).written,
      ),
    );
  }

  @override
  Widget page(BuildContext context) => DrivePage(drive: _drive);

  @override
  bool get loses => _drive.transfers.loses;

  @override
  void stop() => _drive.stop();
}
