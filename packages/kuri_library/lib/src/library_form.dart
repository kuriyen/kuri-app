// What a new library is called, and the folder it is made of.

import 'package:flutter/material.dart';
import 'package:kuri_look/parts.dart' show Bar, small;

import 'libraries.dart';
import 'libraries_strings.dart';

/// Shows the folders of the home's machine, and says which was picked, by its
/// whole path there.
typedef FolderChoice =
    Widget Function({
      required void Function(String path) onPicked,
      required VoidCallback onBack,
    });

class LibraryForm extends StatefulWidget {
  const LibraryForm({
    super.key,
    this.was,
    this.folders,
    required this.onBack,
    required this.onMake,
  });

  /// One that was not made, to begin with.
  final Making? was;
  final FolderChoice? folders;
  final VoidCallback onBack;
  final void Function(String name, String folder) onMake;

  @override
  State<LibraryForm> createState() => _LibraryFormState();
}

class _LibraryFormState extends State<LibraryForm> {
  late final _name = TextEditingController(text: widget.was?.name);
  late final _folder = TextEditingController(text: widget.was?.folder);
  bool _choosing = false;

  /// Whether what is missing is said: not before it is pressed.
  bool _pressed = false;

  /// The name taken from a folder. One the person wrote is not replaced.
  String? _taken;

  @override
  void didUpdateWidget(LibraryForm old) {
    super.didUpdateWidget(old);
    // They went away while one was chosen: when they are back, the person may
    // be typing.
    if (widget.folders == null) _choosing = false;
  }

  @override
  void dispose() {
    _name.dispose();
    _folder.dispose();
    super.dispose();
  }

  void _picked(String path) => setState(() {
    _choosing = false;
    _folder.text = path;
    if (_name.text.isEmpty || _name.text == _taken) {
      _name.text = _taken = path
          .split('/')
          .lastWhere((part) => part.isNotEmpty, orElse: () => '');
    }
  });

  String get _called => _name.text.trim();

  /// As it was written: a folder's name may end in a space.
  String get _path => _folder.text;

  bool get _named => _called.isNotEmpty && _called.runes.length <= 100;
  bool get _whole => _path.startsWith('/') && _path.length > 1;

  void _make() {
    if (_named && _whole) return widget.onMake(_called, _path);
    setState(() => _pressed = true);
  }

  @override
  Widget build(BuildContext context) {
    final words = LibrariesStrings.of(context);
    final folders = widget.folders;
    if (_choosing && folders != null) {
      return folders(
        onPicked: _picked,
        onBack: () => setState(() => _choosing = false),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Bar(
          back: widget.onBack,
          backTo: words.back,
          title: Semantics(
            header: true,
            child: Text(
              words.add,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Text(words.addWhy, style: small(context)),
              const SizedBox(height: 20),
              TextField(
                controller: _folder,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: words.folder,
                  helperText: words.folderWhy,
                  helperMaxLines: 3,
                  errorText: _pressed && !_whole ? words.folderWrong : null,
                  errorMaxLines: 3,
                  suffixIcon: folders == null
                      ? null
                      : TextButton(
                          onPressed: () => setState(() => _choosing = true),
                          child: Text(words.choose),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: words.name,
                  errorText: _pressed && !_named ? words.nameWrong : null,
                  errorMaxLines: 3,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _make(),
              ),
              const SizedBox(height: 24),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(onPressed: _make, child: Text(words.make)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
