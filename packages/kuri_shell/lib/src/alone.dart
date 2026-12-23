import 'package:flutter/material.dart';

import 'app.dart';

/// The least shell there is: [app] by itself, over the whole window. A program
/// of one app mounts it under its own [MaterialApp].
class Alone extends StatefulWidget {
  const Alone(this.app, {super.key, required this.shell});

  final KuriApp app;
  final Shell shell;

  @override
  State<Alone> createState() => _AloneState();
}

class _AloneState extends State<Alone> {
  late final Running _running = widget.app.start(widget.shell);

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Builder(builder: _running.page)),
  );

  @override
  void dispose() {
    _running.stop();
    super.dispose();
  }
}
