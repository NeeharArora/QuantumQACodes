import 'dart:convert';
import 'dart:io';

/// One JSON file that is never half written. If it can't be read, it is put
/// aside as "name.broken-(time)" and not overwritten.
class JsonFile {
  JsonFile(this._folder, this.name);
  final Directory _folder;
  final String name;

  Future<void> _last = Future.value();
  Future<void>? _waiting;

  File get _file => File('${_folder.path}/$name');
  File get _temp => File('${_folder.path}/$name.tmp');

  /// The content, or null if there is none or it can't be read.
  Future<Map<String, dynamic>?> read() async {
    if (!await _file.exists()) return null;
    try {
      final json = jsonDecode(await _file.readAsString());
      if (json is Map<String, dynamic>) return json;
    } on FormatException {
      // Put aside below.
    } on FileSystemException {
      // Put aside below.
    }
    await _file.rename(_brokenPath);
    return null;
  }

  /// Keeps a copy when only a part of the content can be used.
  Future<void> keepCopy() => _file.copy(_brokenPath);

  String get _brokenPath =>
      '${_file.path}.broken-${DateTime.now().microsecondsSinceEpoch}';

  /// Writes what [content] gives at the moment of writing. Writes happen one
  /// after the other, and calls while one is waiting share that one.
  Future<void> write(Object Function() content) {
    final waiting = _waiting;
    if (waiting != null) return waiting;
    final previous = _last;
    final write = () async {
      await previous;
      _waiting = null;
      await _temp.writeAsString(jsonEncode(content()), flush: true);
      await _temp.rename(_file.path);
    }();
    _waiting = write;
    // A failed write must not stop the next one.
    _last = write.catchError((Object _) {});
    return write;
  }

  /// Deletes the copies of broken files.
  Future<void> deleteCopies() async {
    await for (final entry in _folder.list()) {
      final isCopy = entry.uri.pathSegments.last.startsWith('$name.broken-');
      if (entry is File && isCopy) await entry.delete();
    }
  }
}
