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

  static String _idFor(String path) {
    final name = path.split(RegExp(r'[\\/]')).last;
    const suffix = '.json';
    if (name.toLowerCase().endsWith(suffix) && name.length > suffix.length) {
      return name.substring(0, name.length - suffix.length);
    }
    return name;
  }
}
