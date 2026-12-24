/// Whether what is pasted is the files called [names], and not the [text]
/// that is beside them. [normal] writes a text as the names are written.
///
/// A spreadsheet or a letter copies a picture of the text beside it, and the
/// text is what is meant, blank cells too. A Mac says the files' names.
bool meansFiles(
  String text,
  Set<String> names, {
  required String Function(String text) normal,
}) => text
    .split(RegExp(r'[\r\n]+'))
    .where((line) => line.isNotEmpty || text.trim().isEmpty && text.isNotEmpty)
    .every((line) => names.contains(normal(line).split('/').last));
