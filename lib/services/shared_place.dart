import 'package:latlong2/latlong.dart';

import 'coordinate_input.dart';

/// A place pulled out of a share, before any network lookup.
///
/// Coordinates win. A short Maps link is kept so it can be followed. An
/// address is kept only when the share names one (a maps query, a geo `q`,
/// or a calendar "Where:" / "Location:" line) — an event title alone is not
/// treated as a place.
class SharedPlace {
  const SharedPlace({
    this.position,
    this.label,
    this.expandUrl,
    this.addressQuery,
  });

  final LatLng? position;
  final String? label;

  /// Maps short link whose redirect target may contain the coordinates.
  final Uri? expandUrl;

  /// Place name or street address to geocode when [position] is missing.
  final String? addressQuery;

  bool get hasPosition => position != null;
}

/// Reads a shared place from the pieces Android hands over.
///
/// [text] is `EXTRA_TEXT`, [subject] is `EXTRA_SUBJECT`, [data] is the
/// intent URI (`geo:` or a link opened with VIEW).
SharedPlace? parseSharedPlace({
  String? text,
  String? subject,
  String? data,
}) {
  final chunks = <String>[
    if (data != null && data.trim().isNotEmpty) data.trim(),
    if (text != null && text.trim().isNotEmpty) text.trim(),
    if (subject != null && subject.trim().isNotEmpty) subject.trim(),
  ];
  if (chunks.isEmpty) return null;

  final blob = chunks.join('\n');
  final label = _label(subject, text);
  final position = _positionIn(blob);
  final urls = _urls(blob);

  if (position != null) {
    return SharedPlace(position: position, label: label ?? _placeName(urls));
  }

  final expand = urls.cast<Uri?>().firstWhere(
    (uri) => uri != null && _isShortMapsLink(uri),
    orElse: () => null,
  );
  final address = _addressQuery(text, urls) ?? _addressQuery(data, urls);
  if (expand == null && address == null && label == null) return null;
  if (expand == null && address == null) return null;

  return SharedPlace(
    label: label ?? _placeName(urls),
    expandUrl: expand,
    addressQuery: address,
  );
}

LatLng? _positionIn(String blob) {
  final bang = RegExp(
    r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)',
  ).firstMatch(blob);
  final fromBang = bang == null
      ? null
      : _latLng(bang.group(1)!, bang.group(2)!);
  if (fromBang != null) return fromBang;

  final at = RegExp(
    r'@(-?\d{1,3}(?:\.\d+)?),(-?\d{1,3}(?:\.\d+)?)',
  ).firstMatch(blob);
  final fromAt = at == null ? null : _latLng(at.group(1)!, at.group(2)!);
  if (fromAt != null) return fromAt;

  for (final raw in _urls(blob).map((u) => u.toString()).followedBy([blob])) {
    final geo = _geo(raw);
    if (geo != null) return geo;
  }

  for (final uri in _urls(blob)) {
    for (final key in const ['q', 'query', 'll', 'center', 'destination']) {
      final value = uri.queryParameters[key];
      if (value == null) continue;
      final point = parseCoordinates(value) ?? _pair(value);
      if (point != null) return point;
    }
  }

  final geo = _geo(blob.trim());
  if (geo != null) return geo;
  return null;
}

LatLng? _geo(String raw) {
  final trimmed = raw.trim();
  if (!trimmed.toLowerCase().startsWith('geo:')) return null;
  final head = RegExp(r'^geo:([^?\s#]*)', caseSensitive: false).firstMatch(trimmed);
  if (head == null) return null;
  final fromPath = _pair(Uri.decodeComponent(head.group(1)!));
  final qMatch = RegExp(
    r'[?&]q=([^&\s]+)',
    caseSensitive: false,
  ).firstMatch(trimmed);
  LatLng? fromQuery;
  if (qMatch != null) {
    final q = Uri.decodeComponent(qMatch.group(1)!);
    fromQuery = parseCoordinates(q) ?? _pair(q);
  }
  if (fromPath != null &&
      fromPath.latitude.abs() + fromPath.longitude.abs() > 0) {
    return fromPath;
  }
  return fromQuery ?? fromPath;
}

LatLng? _pair(String value) {
  final match = RegExp(
    r'(-?\d{1,3}(?:\.\d+)?)\s*,\s*(-?\d{1,3}(?:\.\d+)?)',
  ).firstMatch(value.trim());
  if (match == null) return null;
  return _latLng(match.group(1)!, match.group(2)!);
}

LatLng? _latLng(String latRaw, String lngRaw) {
  final lat = double.tryParse(latRaw);
  final lng = double.tryParse(lngRaw);
  if (lat == null || lng == null) return null;
  if (lat.abs() > 90 || lng.abs() > 180) return null;
  return LatLng(lat, lng);
}

List<Uri> _urls(String blob) {
  final found = <Uri>[];
  for (final match in RegExp(
    r'(?:https?://|geo:)[^\s<>"]+',
    caseSensitive: false,
  ).allMatches(blob)) {
    var raw = match.group(0)!;
    while (raw.endsWith('.') || raw.endsWith(',') || raw.endsWith(')')) {
      raw = raw.substring(0, raw.length - 1);
    }
    final uri = Uri.tryParse(raw);
    if (uri != null) found.add(uri);
  }
  return found;
}

bool _isShortMapsLink(Uri uri) {
  final host = uri.host.toLowerCase();
  return host == 'maps.app.goo.gl' ||
      host == 'goo.gl' ||
      host.endsWith('.app.goo.gl');
}

String? _addressQuery(String? text, List<Uri> urls) {
  if (text != null) {
    for (final line in text.split(RegExp(r'\r?\n'))) {
      final where = RegExp(
        r'^(?:where|location)\s*:\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line.trim());
      if (where == null) continue;
      final value = where.group(1)!.trim();
      if (value.isEmpty || _positionIn(value) != null) continue;
      return value;
    }
  }
  for (final uri in urls) {
    if (uri.scheme.toLowerCase() == 'geo') {
      final q = uri.queryParameters['q'];
      if (q != null && q.trim().isNotEmpty && _pair(q) == null && parseCoordinates(q) == null) {
        return q.trim();
      }
    }
    for (final key in const ['q', 'query']) {
      final value = uri.queryParameters[key];
      if (value == null || value.trim().isEmpty) continue;
      if (_pair(value) != null || parseCoordinates(value) != null) continue;
      return value.trim();
    }
  }
  return null;
}

String? _placeName(List<Uri> urls) {
  for (final uri in urls) {
    final segments = uri.pathSegments;
    final place = segments.indexOf('place');
    if (place >= 0 && place + 1 < segments.length) {
      final name = Uri.decodeComponent(segments[place + 1]).replaceAll('+', ' ').trim();
      if (name.isNotEmpty) return _clip(name);
    }
  }
  return null;
}

String? _label(String? subject, String? text) {
  final titled = subject?.trim();
  if (titled != null && titled.isNotEmpty && !_looksLikeUrl(titled)) {
    return _clip(titled);
  }
  if (text == null) return null;
  for (final line in text.split(RegExp(r'\r?\n'))) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || _looksLikeUrl(trimmed)) continue;
    if (RegExp(r'^(when|where|location)\s*:', caseSensitive: false).hasMatch(trimmed)) {
      continue;
    }
    return _clip(trimmed);
  }
  return null;
}

bool _looksLikeUrl(String value) {
  final lower = value.toLowerCase();
  return lower.startsWith('http://') ||
      lower.startsWith('https://') ||
      lower.startsWith('geo:');
}

String _clip(String value) {
  final compact = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.length <= 80) return compact;
  return '${compact.substring(0, 79)}…';
}
