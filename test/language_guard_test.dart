import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/indonesian_words.dart';

/// Penjaga dua bahasa: teks berbahasa Indonesia di lib/ harus jadi argumen
/// pertama tr(), dan argumen kedua tr() tidak boleh masih Indonesia.

/// Teks Indonesia yang sah di luar tr(), per berkas. Semuanya data tersimpan,
/// kunci, atau pesan log, bukan teks antarmuka berbahasa tunggal.
const _allowed = <String, Set<String>>{
  // Nilai tersimpan (deviceName dan airflowLevel), sama di kedua bahasa.
  'lib/models/pod_config.dart': {'Lainnya'},
  'lib/screens/add_config_screen.dart': {'Lainnya', 'Setengah'},
  'lib/screens/widgets/config_form_sections.dart': {'Lainnya'},
  // Format CSV tidak pernah berubah: judul kolom, alias impor, nilai Aktif,
  // dan nilai airflow yang disimpan.
  'lib/utils/csv_codec.dart': {
    'Harga', 'Tanggal', 'Aktif', 'Catatan', 'harga', 'tanggal', 'aktif', 'catatan',
    'tidak', 'Setengah', 'Tertutup Rapat', 'Terbuka Penuh',
  },
};

/// Pasangan tr() yang memang sama dalam kedua bahasa.
const _sameInBoth = <String>{};

typedef Literal = ({int start, int end, String text});

/// Semua literal string di [src]; komentar dilewati, interpolasi jadi spasi.
/// [code] menerima src dengan isi komentar dan string dikosongkan.
List<Literal> literals(String src, StringBuffer code) {
  final found = <Literal>[];
  final blank = src.split('');
  var i = 0;

  void wipe(int from, int to) {
    for (var k = from; k < to; k++) {
      if (blank[k] != '\n') blank[k] = ' ';
    }
  }

  late void Function() string;

  /// Maju satu unsur kode (komentar, string, atau karakter).
  void step() {
    if (src.startsWith('//', i)) {
      final end = src.indexOf('\n', i);
      final to = end < 0 ? src.length : end;
      wipe(i, to);
      i = to;
    } else if (src.startsWith('/*', i)) {
      final to = src.indexOf('*/', i + 2) + 2;
      wipe(i, to);
      i = to;
    } else if (src[i] == "'" || src[i] == '"') {
      string();
    } else {
      i++;
    }
  }

  string = () {
    final start = i;
    final raw = i > 0 && src[i - 1] == 'r';
    final quote = src.startsWith(src[i] * 3, i) ? src[i] * 3 : src[i];
    final text = StringBuffer();
    final inner = <(int, int)>[];
    i += quote.length;
    while (!src.startsWith(quote, i)) {
      if (!raw && src[i] == r'\') {
        text.write(' ');
        i += 2;
      } else if (!raw && src.startsWith(r'${', i)) {
        final from = i += 2;
        for (var depth = 1; depth > 0;) {
          if (src[i] == '{') depth++;
          if (src[i] == '}') depth--;
          if (depth > 0) {
            step();
          } else {
            i++;
          }
        }
        inner.add((from, i - 1));
        text.write(' ');
      } else if (!raw && src[i] == r'$') {
        i++;
        while (RegExp(r'\w').hasMatch(src[i])) {
          i++;
        }
        text.write(' ');
      } else {
        text.write(src[i++]);
      }
    }
    i += quote.length;
    found.add((start: start, end: i, text: text.toString()));
    // Isi interpolasi tetap terbaca sebagai kode; sisanya dikosongkan.
    var from = start + quote.length;
    for (final (a, b) in inner) {
      wipe(from, a);
      from = b;
    }
    wipe(from, i - quote.length);
  };

  while (i < src.length) {
    step();
  }
  code.write(blank.join());
  return found;
}

/// Rentang argumen tiap pemanggilan tr() di [code] yang sudah dikosongkan.
List<List<(int, int)>> trCalls(String code) {
  final calls = <List<(int, int)>>[];
  for (final match in RegExp(r'(?<![\w.])tr\(').allMatches(code)) {
    final args = <(int, int)>[];
    var from = match.end;
    var depth = 0;
    for (var i = from; i < code.length; i++) {
      final c = code[i];
      if ('([{'.contains(c)) depth++;
      if (')]}'.contains(c)) depth--;
      if (depth < 0 || (depth == 0 && c == ',')) {
        if (code.substring(from, i).trim().isNotEmpty) args.add((from, i));
        from = i + 1;
        if (depth < 0) break;
      }
    }
    // Deklarasi tr(String id, String en) bukan pemanggilan.
    if (!code.substring(match.end).startsWith('String ')) calls.add(args);
  }
  return calls;
}

void main() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .map((f) => (path: f.path.replaceAll(r'\', '/'), file: f))
      // display_names berisi nilai tersimpan dan baris katalog dari server.
      .where((f) => f.path.endsWith('.dart') && f.path != 'lib/utils/display_names.dart')
      .toList();

  test('pemindai mengenali literal, komentar, dan tr()', () {
    final code = StringBuffer();
    final found = literals(
        "// 'x'\nfinal a = tr('satu \${n > 0 ? 'dua' : ''}', 'one'); /* 'y' */", code);
    expect([for (final l in found) l.text], ['dua', '', 'satu  ', 'one']);
    expect(trCalls(code.toString()).single, hasLength(2));
  });

  test('tidak ada teks Indonesia di luar argumen pertama tr()', () {
    final problems = <String>[];
    for (final (:path, :file) in files) {
      final src = file.readAsStringSync();
      final code = StringBuffer();
      final found = literals(src, code);
      final calls = trCalls(code.toString());
      for (final l in found) {
        if (calls.any((c) => c.isNotEmpty && l.start >= c.first.$1 && l.end <= c.first.$2)) continue;
        if (!indonesianWords.hasMatch(l.text) || (_allowed[path]?.contains(l.text) ?? false)) continue;
        final lineStart = src.lastIndexOf('\n', l.start) + 1;
        final before = src.substring(lineStart, l.start);
        if (RegExp(r'^\s*(import|export|part)\b').hasMatch(before) || before.contains('debugPrint(')) continue;
        problems.add('$path:${'\n'.allMatches(src.substring(0, l.start)).length + 1} ${l.text}');
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  test('tiap tr() punya dua teks yang tidak kosong dan berbeda', () {
    final problems = <String>[];
    for (final (:path, :file) in files) {
      final src = file.readAsStringSync();
      final code = StringBuffer();
      literals(src, code);
      for (final call in trCalls(code.toString())) {
        if (call.length != 2) continue;
        final texts = [
          for (final (from, to) in call) src.substring(from, to).trim(),
        ];
        final empty = texts.any((t) => t == "''" || t == '""');
        if ((empty || texts[0] == texts[1]) && !_sameInBoth.contains(texts[0])) {
          problems.add('$path: ${texts.join(' | ')}');
        }
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });
}
