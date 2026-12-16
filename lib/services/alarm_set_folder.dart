import 'dart:io';

import '../models/alarm_set.dart';

/// JSON alarm sets living in one directory on the device.
///
/// Files here are not compiled into the app. Each `*.json` file is one set.
class AlarmSetFolder {
  AlarmSetFolder(this.directory);

  final Directory directory;

  Future<List<AlarmSet>> load() async {
    if (!await directory.exists()) return const [];
    final files = directory
        .listSync()
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.json'))
        .toList();
    final sets = <AlarmSet>[];
    for (final file in files) {
      final set = AlarmSet.parseJson(
        await file.readAsString(),
        id: _idFor(file.path),
      );
      if (set != null) sets.add(set);
    }
    sets.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return sets;
  }

  /// Writes [contents] into this folder when it is a valid alarm set.
  ///
  /// Returns the parsed set, or null when the text is not a set. An existing
  /// file with the same name is replaced.
  Future<AlarmSet?> install(String filename, String contents) async {
    final safe = _safeFilename(filename);
    final set = AlarmSet.parseJson(contents, id: idFor(safe));
    if (set == null) return null;
    await directory.create(recursive: true);
    await File('${directory.path}${Platform.pathSeparator}$safe').writeAsString(contents);
    return set;
  }

  /// Last path segment of [uri], forced to a `.json` file name.
  static String filenameForUrl(Uri uri) {
    final raw = uri.pathSegments.isEmpty ? '' : Uri.decodeComponent(uri.pathSegments.last);
    return _safeFilename(raw.isEmpty ? 'alarm-set' : raw);
  }

  static String idFor(String path) => _idFor(path);

  static String _safeFilename(String raw) {
    var name = raw.split(RegExp(r'[\\/]')).last;
    final query = name.indexOf('?');
    if (query >= 0) name = name.substring(0, query);
    name = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (name.isEmpty || name == '.' || name == '_') name = 'alarm-set';
    if (!name.toLowerCase().endsWith('.json')) name = '$name.json';
    if (name.length > 80) name = '${name.substring(0, 70)}.json';
    return name;
  }

  static String _idFor(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    const suffix = '.json';
    if (name.toLowerCase().endsWith(suffix) && name.length > suffix.length) {
      return name.substring(0, name.length - suffix.length);
    }
    return name;
  }
}
