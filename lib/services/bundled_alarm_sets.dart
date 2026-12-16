import 'dart:io';

import 'package:flutter/services.dart';

/// Speed-camera alarm sets shipped inside the private APK.
///
/// They are assets, not compiled alarms. On launch they are copied into the
/// phone's alarm-sets folder so the drawer can list them. Other files in that
/// folder are left alone. These two filenames are replaced when the APK's
/// copy differs, so a new build can update the catalog.
class BundledAlarmSets {
  static const fileNames = [
    'bellevue-speed-cameras.json',
    'seattle-speed-cameras.json',
  ];

  static Future<void> installInto(Directory directory) async {
    final files = <String, List<int>>{};
    for (final name in fileNames) {
      try {
        final data = await rootBundle.load('alarm-sets/$name');
        files[name] = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } catch (_) {
        // A build without this asset still has to open the map.
      }
    }
    await writeIfChanged(directory, files);
  }

  /// Writes [files] into [directory], skipping a file whose bytes already match.
  static Future<void> writeIfChanged(
    Directory directory,
    Map<String, List<int>> files,
  ) async {
    if (files.isEmpty) return;
    await directory.create(recursive: true);
    for (final entry in files.entries) {
      final dest = File('${directory.path}${Platform.pathSeparator}${entry.key}');
      final next = entry.value;
      if (await dest.exists()) {
        final current = await dest.readAsBytes();
        if (_same(current, next)) continue;
      }
      await dest.writeAsBytes(next, flush: true);
    }
  }

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
