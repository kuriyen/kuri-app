// The files on their way, at the foot of the page wherever the person goes in
// it.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show small;
import 'package:wabisabi/theme/wab_colors.dart';

import 'files.dart';
import 'strings.dart';
import 'transfers.dart';

class TransfersView extends StatefulWidget {
  const TransfersView({super.key, required this.transfers});
  final Transfers transfers;

  @override
  State<TransfersView> createState() => _TransfersViewState();
}

class _TransfersViewState extends State<TransfersView> {
  bool _open = true;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.transfers,
    builder: (context, _) {
      final jobs = widget.transfers.jobs;
      if (jobs.isEmpty) return const SizedBox.shrink();
      final words = DriveStrings.of(context);
      final wab = WabColors.of(context);
      final asking = [
        for (final j in jobs.whereType<Sending>())
          if (j.stage == Stage.asking) j,
      ];
      final over = jobs.where((j) => !j.busy).length;
      return Material(
        color: wab.surfaceColor,
        shape: Border(top: BorderSide(color: wab.lineColor)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 8, 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${words.transfers} · $over/${jobs.length}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (over > asking.length)
                    TextButton(
                      onPressed: widget.transfers.clear,
                      child: Text(words.clear),
                    ),
                  IconButton(
                    tooltip: _open ? words.fold : words.unfold,
                    icon: Icon(_open ? Icons.expand_more : Icons.expand_less),
                    onPressed: () => setState(() => _open = !_open),
                  ),
                ],
              ),
            ),
            if (_open)
              ConstrainedBox(
                // It leaves the folder in sight, on a phone lying down too.
                constraints: BoxConstraints(
                  maxHeight: (MediaQuery.sizeOf(context).height * 0.35).clamp(
                    96,
                    260,
                  ),
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
                  children: [
                    if (asking.length > 1)
                      _Answers(
                        says: words.forAll(asking.length),
                        // Only a file can be replaced, and only one seen.
                        replace: asking.every((j) => j.there?.dir == false),
                        answer: (answer) {
                          for (final job in asking) {
                            widget.transfers.answer(job, answer);
                          }
                        },
                      ),
                    for (final job in jobs)
                      _JobRow(
                        key: ObjectKey(job),
                        job: job,
                        transfers: widget.transfers,
                      ),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _JobRow extends StatelessWidget {
  const _JobRow({super.key, required this.job, required this.transfers});

  final Job job;
  final Transfers transfers;

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    final job = this.job;
    final there = job is Sending ? job.there : null;
    final says = switch (job.stage) {
      Stage.waiting => words.waiting,
      Stage.going => words.far(job.moved, job.length),
      Stage.done => job is Sending ? words.sent : words.saved,
      Stage.stopped => words.stopped,
      Stage.failed => words.why(job.why!),
      Stage.asking => switch (there) {
        null => words.takenByOther,
        final it when it.dir => words.takenByFolder,
        final it => words.taken(
          sizeOf(it.size),
          DriveStrings.when(it.modified),
        ),
      },
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                job is Sending ? Icons.upload : Icons.download,
                size: 18,
                color: WabColors.of(context).mutedColor,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(says, style: small(context)),
                    ],
                  ),
                ),
              ),
              if (job.busy)
                IconButton(
                  tooltip: words.stop(job.name),
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => transfers.stopJob(job),
                )
              else if (job.stage == Stage.failed || job.stage == Stage.stopped)
                TextButton(
                  onPressed: () => transfers.again(job),
                  child: Text(words.tryAgain),
                ),
            ],
          ),
          if (job.stage == Stage.going)
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 4, 12, 0),
              child: ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: job.length == 0 ? null : job.moved / job.length,
                ),
              ),
            ),
          if (job is Sending && job.stage == Stage.asking)
            Padding(
              padding: const EdgeInsets.only(left: 20),
              child: _Answers(
                replace: there != null && !there.dir,
                answer: (answer) => transfers.answer(job, answer),
              ),
            ),
        ],
      ),
    );
  }
}

class _Answers extends StatelessWidget {
  const _Answers({required this.replace, required this.answer, this.says});

  final String? says;
  final bool replace;
  final void Function(Answer answer) answer;

  @override
  Widget build(BuildContext context) {
    final words = DriveStrings.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (says case final says?) Text(says),
        if (replace)
          TextButton(
            onPressed: () => answer(Answer.replace),
            child: Text(words.replace),
          ),
        TextButton(
          onPressed: () => answer(Answer.beside),
          child: Text(words.keepBoth),
        ),
        TextButton(
          onPressed: () => answer(Answer.skip),
          child: Text(words.skip),
        ),
      ],
    );
  }
}
