// Times and sizes as a person reads them here.

/// To the minute, in the person's own time zone.
String when(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
}

/// In the largest unit that leaves a number of at least 1.
String size(int n) => n < 1024
    ? '$n B'
    : n < 1 << 20
    ? '${(n / 1024).toStringAsFixed(1)} KiB'
    : n < 1 << 30
    ? '${(n / (1 << 20)).toStringAsFixed(1)} MiB'
    : n < _tib
    ? '${(n / (1 << 30)).toStringAsFixed(1)} GiB'
    : '${(n / _tib).toStringAsFixed(1)} TiB';

/// Written out: in a browser no more than 32 bits are shifted.
const _tib = 1099511627776;
