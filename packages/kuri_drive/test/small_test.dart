import 'package:flutter_test/flutter_test.dart';
import 'package:kuri_drive/src/api.dart';
import 'package:kuri_drive/src/files.dart';
import 'package:kuri_drive/src/order.dart';
import 'package:kuri_drive/src/spot.dart';

Item _item(String name, {bool dir = false, int size = 0, int day = 1}) => Item(
  name: name,
  dir: dir,
  size: size,
  modified: DateTime(2026, 1, day),
  tag: 't',
);

void main() {
  test('a place says where one is, and is read back as it was written', () {
    for (final spot in [
      const InFolder('Family'),
      const InFolder('家 & 朋友/1', 'a b/100%/照片#1?'),
      const AtFile('Family', 'x/..hidden/a+b.txt'),
      const InTrash('Family'),
    ]) {
      final written = spot.written;
      expect(written, isNot(contains(' ')));
      final read = Spot.of(written) as Inside;
      expect(read.runtimeType, spot.runtimeType);
      expect(read.id, spot.id);
      expect(read.written, written);
    }
    expect(const InFolder('F', 'a/b').written, 'in/F/a/b');
  });

  test('a place that is none leads to the start', () {
    for (final place in [
      '',
      'in',
      'in/',
      'at/Family',
      'trash/Family/x',
      'in/Family//x',
      'in/Family/a%2Fb',
      'in/Family/%E0%A4%A',
      'elsewhere/Family',
    ]) {
      expect(Spot.of(place), isA<Start>(), reason: place);
    }
  });

  test('names are sorted as a person counts', () {
    final names = ['10.jpg', '2.jpg', 'B', 'a', '02.jpg', 'c12b', 'c2b', '海'];
    expect(names..sort(compareNames), [
      '02.jpg',
      '2.jpg',
      '10.jpg',
      'a',
      'B',
      'c2b',
      'c12b',
      '海',
    ]);
    expect(compareNames('9' * 30, '1${'0' * 30}'), isNegative);
    expect(compareNames('a', 'A'), isNot(0), reason: 'two files');
  });

  test('folders come first, whatever is sorted by', () {
    final all = [
      _item('b.txt', size: 5, day: 3),
      _item('z', dir: true, day: 1),
      _item('a.txt', size: 9, day: 2),
      _item('y', dir: true, day: 2),
      _item('c.txt', size: 5, day: 4),
    ];
    List<String> by(SortBy by, {bool down = false}) => [
      for (final e in ordered(all, by: by, down: down)) e.name,
    ];
    expect(by(SortBy.name), ['y', 'z', 'a.txt', 'b.txt', 'c.txt']);
    expect(by(SortBy.name, down: true), ['z', 'y', 'c.txt', 'b.txt', 'a.txt']);
    expect(by(SortBy.size, down: true), ['y', 'z', 'a.txt', 'b.txt', 'c.txt']);
    expect(by(SortBy.modified, down: true), [
      'y',
      'z',
      'c.txt',
      'b.txt',
      'a.txt',
    ]);
  });

  test('sizes are in the unit that leaves a small number', () {
    expect(
      [0, 1023, 1024, 1536, 1048524, 104857600, 5 << 30, 3 << 50].map(sizeOf),
      [
        '0 B',
        '1023 B',
        '1.0 KB',
        '1.5 KB',
        '1.0 MB',
        '100 MB',
        '5.0 GB',
        '3072 TB',
      ],
    );
  });

  test('a file\'s kind is its ending\'s', () {
    expect(kindOf('A.JPG'), FileKind.picture);
    expect(kindOf('.png'), FileKind.other, reason: 'a name, no ending');
    expect(mediaTypeOf('a.tar.gz'), 'application/gzip');
    expect(mediaTypeOf('a'), 'application/octet-stream');
    expect(isDrawn('a.heic'), isFalse);
  });

  test('a number goes before the ending', () {
    expect(numbered('photo.jpg', 2), 'photo (2).jpg');
    expect(numbered('.bashrc', 3), '.bashrc (3)');
    expect(numbered('README', 2), 'README (2)');
  });
}
