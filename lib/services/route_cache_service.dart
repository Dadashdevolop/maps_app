import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class RouteCacheEntry {
  final String key; // startLat,startLng:endLat,endLng:profile
  final String polyline;
  final double distance;
  final double duration;
  final DateTime ts;
  RouteCacheEntry({
    required this.key,
    required this.polyline,
    required this.distance,
    required this.duration,
    required this.ts,
  });
  Map<String, dynamic> toJson() => {
    'k': key,
    'p': polyline,
    'd': distance,
    't': duration,
    'ts': ts.toIso8601String(),
  };
  static RouteCacheEntry? from(Map<String, dynamic> m) {
    try {
      return RouteCacheEntry(
        key: m['k'],
        polyline: m['p'],
        distance: (m['d'] as num).toDouble(),
        duration: (m['t'] as num).toDouble(),
        ts: DateTime.parse(m['ts']),
      );
    } catch (_) {
      return null;
    }
  }
}

class RouteCacheService {
  static const _storeKey = 'route_cache_v1';
  static const _maxEntries = 40;
  static const _ttlMinutes = 120; // 2h TTL
  static Future<List<RouteCacheEntry>> _loadAll() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(_storeKey);
    if (raw == null) return [];
    try {
      final list = (json.decode(raw) as List).cast<Map<String, dynamic>>();
      return list
          .map(RouteCacheEntry.from)
          .whereType<RouteCacheEntry>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveAll(List<RouteCacheEntry> list) async {
    final sp = await SharedPreferences.getInstance();
    final data = json.encode(list.map((e) => e.toJson()).toList());
    await sp.setString(_storeKey, data);
  }

  static String buildKey(
    double slat,
    double slng,
    double elat,
    double elng,
    String profile,
  ) =>
      '${slat.toStringAsFixed(5)},${slng.toStringAsFixed(5)}:${elat.toStringAsFixed(5)},${elng.toStringAsFixed(5)}:$profile';
  static Future<RouteCacheEntry?> get(String key) async {
    final all = await _loadAll();
    final now = DateTime.now();
    // filter expired
    final fresh = all
        .where((e) => now.difference(e.ts).inMinutes < _ttlMinutes)
        .toList();
    if (fresh.length != all.length) {
      await _saveAll(fresh);
    }
    for (final e in fresh) {
      if (e.key == key) return e;
    }
    return null;
  }

  static Future<void> put(RouteCacheEntry entry) async {
    final all = await _loadAll();
    final now = DateTime.now();
    final fresh = all
        .where((e) => now.difference(e.ts).inMinutes < _ttlMinutes)
        .toList();
    final idx = fresh.indexWhere((e) => e.key == entry.key);
    if (idx >= 0) {
      fresh[idx] = entry;
    } else {
      fresh.insert(0, entry);
      if (fresh.length > _maxEntries) {
        fresh.removeLast();
      }
    }
    await _saveAll(fresh);
  }
}
