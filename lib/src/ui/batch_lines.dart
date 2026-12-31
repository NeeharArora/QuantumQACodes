import 'dart:convert';

const maxBatch = 1000;

/// Titles have one byte for their length in a code.
const maxTitleBytes = 255;

typedef BatchLine = ({String title, String content});

/// One item per line: `title, content`. Lists from a spreadsheet have a tab
/// between the two.
List<BatchLine> readLines(String text) => [
  for (final line in const LineSplitter().convert(text))
    if (line.trim() != '') _read(line),
];

BatchLine _read(String line) {
  final at = line.indexOf(line.contains('\t') ? '\t' : ',');
  return at < 0
      ? (title: line.trim(), content: '')
      : (
          title: line.substring(0, at).trim(),
          content: line.substring(at + 1).trim(),
        );
}

/// What is wrong with the list, or null.
String? linesProblem(List<BatchLine> lines) {
  if (lines.isEmpty) return 'Please write at least one line.';
  if (lines.length > maxBatch) {
    return 'This list has ${lines.length} lines. A batch can have up to 1,000.';
  }
  for (final (i, line) in lines.indexed) {
    if (line.title == '') {
      return 'Item ${i + 1} has no title before the comma.';
    }
    if (utf8.encode(line.title).length > maxTitleBytes) {
      return 'The title of item ${i + 1} is too long.';
    }
  }
  return null;
}
