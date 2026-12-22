// What a file is, told from its name alone: the drive keeps no types.

enum FileKind { picture, video, sound, words, document, packed, other }

String _ending(String name) {
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
}

/// Each ending with what it is, and its media type.
const _known = <String, (FileKind, String)>{
  'jpg': (FileKind.picture, 'image/jpeg'),
  'jpeg': (FileKind.picture, 'image/jpeg'),
  'png': (FileKind.picture, 'image/png'),
  'gif': (FileKind.picture, 'image/gif'),
  'webp': (FileKind.picture, 'image/webp'),
  'heic': (FileKind.picture, 'image/heic'),
  'svg': (FileKind.picture, 'image/svg+xml'),
  'tif': (FileKind.picture, 'image/tiff'),
  'tiff': (FileKind.picture, 'image/tiff'),
  'mp4': (FileKind.video, 'video/mp4'),
  'm4v': (FileKind.video, 'video/mp4'),
  'mkv': (FileKind.video, 'video/x-matroska'),
  'mov': (FileKind.video, 'video/quicktime'),
  'avi': (FileKind.video, 'video/x-msvideo'),
  'webm': (FileKind.video, 'video/webm'),
  'mp3': (FileKind.sound, 'audio/mpeg'),
  'flac': (FileKind.sound, 'audio/flac'),
  'm4a': (FileKind.sound, 'audio/mp4'),
  'ogg': (FileKind.sound, 'audio/ogg'),
  'opus': (FileKind.sound, 'audio/ogg'),
  'wav': (FileKind.sound, 'audio/wav'),
  'txt': (FileKind.words, 'text/plain'),
  'md': (FileKind.words, 'text/markdown'),
  'log': (FileKind.words, 'text/plain'),
  'csv': (FileKind.words, 'text/csv'),
  'json': (FileKind.words, 'application/json'),
  'toml': (FileKind.words, 'application/toml'),
  'yaml': (FileKind.words, 'application/yaml'),
  'yml': (FileKind.words, 'application/yaml'),
  'srt': (FileKind.words, 'application/x-subrip'),
  'pdf': (FileKind.document, 'application/pdf'),
  'doc': (FileKind.document, 'application/msword'),
  'docx': (
    FileKind.document,
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ),
  'xls': (FileKind.document, 'application/vnd.ms-excel'),
  'xlsx': (
    FileKind.document,
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  ),
  'ppt': (FileKind.document, 'application/vnd.ms-powerpoint'),
  'pptx': (
    FileKind.document,
    'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  ),
  'odt': (FileKind.document, 'application/vnd.oasis.opendocument.text'),
  'epub': (FileKind.document, 'application/epub+zip'),
  'zip': (FileKind.packed, 'application/zip'),
  '7z': (FileKind.packed, 'application/x-7z-compressed'),
  'rar': (FileKind.packed, 'application/vnd.rar'),
  'tar': (FileKind.packed, 'application/x-tar'),
  'gz': (FileKind.packed, 'application/gzip'),
  'xz': (FileKind.packed, 'application/x-xz'),
  'zst': (FileKind.packed, 'application/zstd'),
};

FileKind kindOf(String name) => _known[_ending(name)]?.$1 ?? FileKind.other;

String mediaTypeOf(String name) =>
    _known[_ending(name)]?.$2 ?? 'application/octet-stream';

/// The pictures that a page can draw.
bool isDrawn(String name) =>
    const {'jpg', 'jpeg', 'png', 'gif', 'webp'}.contains(_ending(name));

/// [name] with [n] behind it, before its ending: `photo (2).jpg`.
String numbered(String name, int n) {
  final dot = name.lastIndexOf('.');
  return dot <= 0
      ? '$name ($n)'
      : '${name.substring(0, dot)} ($n)${name.substring(dot)}';
}

/// In the largest unit that leaves a number of at least 1, counted as the
/// systems of most people's computers do.
String sizeOf(int bytes) {
  const units = ['KB', 'MB', 'GB', 'TB'];
  if (bytes < 1024) return '$bytes B';
  var n = bytes / 1024;
  var unit = 0;
  while (n >= 1023.5 && unit < units.length - 1) {
    n /= 1024;
    unit++;
  }
  return '${n.toStringAsFixed(n < 99.95 ? 1 : 0)} ${units[unit]}';
}
