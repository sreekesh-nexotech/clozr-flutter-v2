import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import '../../domain/entities/field_tracking.dart';

/// GPS points recorded on the phone and not yet accepted by the server.
///
/// Kept in its own Hive box, not an [AppCache] box: those are wiped at
/// sign-in, and points recorded offline must survive a restart until they
/// upload (the server accepts late points for a closed session). Keys sort by
/// recording time so batches go oldest first.
class PointQueue {
  PointQueue({this.boxName = 'ft_points'});

  final String boxName;
  Box<String>? _box;

  Future<Box<String>> _open() async {
    final b = _box;
    if (b != null && b.isOpen) return b;
    return _box = Hive.isBoxOpen(boxName)
        ? Hive.box<String>(boxName)
        : await Hive.openBox<String>(boxName);
  }

  static String _key(TrackPoint p) =>
      '${p.fix.recordedAt.millisecondsSinceEpoch.toString().padLeft(15, '0')}_${p.clientPointId}';

  Future<void> add(TrackPoint p) async =>
      (await _open()).put(_key(p), jsonEncode(p.toStorage()));

  Future<int> get length async => (await _open()).length;

  /// The oldest [limit] points, keyed for [remove].
  Future<List<(String, TrackPoint)>> oldest(int limit) async {
    final box = await _open();
    final keys = box.keys.cast<String>().toList()..sort();
    final out = <(String, TrackPoint)>[];
    final broken = <String>[];
    for (final k in keys) {
      if (out.length >= limit) break;
      final raw = box.get(k);
      TrackPoint? p;
      try {
        p = raw == null
            ? null
            : TrackPoint.fromStorage(
                Map<String, dynamic>.from(jsonDecode(raw) as Map));
      } catch (_) {
        p = null;
      }
      if (p == null) {
        broken.add(k);
      } else {
        out.add((k, p));
      }
    }
    if (broken.isNotEmpty) await box.deleteAll(broken);
    return out;
  }

  Future<void> remove(Iterable<String> keys) async =>
      (await _open()).deleteAll(keys);

  /// Drops every point of [sessionId] — the server no longer knows it (it
  /// belongs to another signed-in user, or was removed).
  Future<void> dropSession(String sessionId) async {
    final box = await _open();
    final gone = <String>[];
    for (final k in box.keys.cast<String>()) {
      final raw = box.get(k);
      if (raw != null && raw.contains('"session_id":"$sessionId"')) gone.add(k);
    }
    await box.deleteAll(gone);
  }

  Future<void> clear() async => (await _open()).clear();
}
