import 'dart:convert';
import 'dart:io';

/// The standalone SDK has only its checked-in fixtures. A checkout with
/// shared fixtures must resolve every requested source or fail the check.
File? referenceFile(String name) {
  final index = File('../fixtures/flutter-sources.json');
  if (!index.existsSync()) {
    if (File('../fixtures/room-scan-bridge/messages.json').existsSync()) {
      throw StateError('Missing Flutter reference index');
    }
    return null;
  }

  final paths = jsonDecode(index.readAsStringSync()) as Map<String, dynamic>;
  final path = paths[name] as String;
  final parts = path.split('/');
  if (parts.last != name || parts.any((part) => part.isEmpty || part == '..')) {
    throw FormatException('Invalid reference for $name');
  }
  final file = File('../../$path');
  if (!file.existsSync()) throw StateError('Missing reference for $name');
  return file;
}
