import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';

/// Gerçek zamanlı veri toplama servisi
///
/// Bu servis, kullanıcıların navigasyon sırasındaki gerçek zamanlı verilerini
/// toplar ve makine öğrenmesi modelini eğitmek için kullanır.
class RealTimeDataCollectionService {
  static final _db = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  static Timer? _dataCollectionTimer;
  static StreamSubscription<Position>? _positionStream;
  static String? _currentSessionId;
  static final List<PositionData> _positionHistory = [];
  static final List<TrafficData> _trafficHistory = [];
  static final List<UserBehaviorData> _behaviorHistory = [];

  /// Veri toplamayı başlat
  static Future<void> startDataCollection({
    required String sessionId,
    required String routeId,
    required Map<String, dynamic> routeContext,
  }) async {
    _currentSessionId = sessionId;

    // Mevcut oturumu temizle
    _positionHistory.clear();
    _trafficHistory.clear();
    _behaviorHistory.clear();

    // Konum verilerini topla
    await _startPositionTracking(routeId, routeContext);

    // Trafik verilerini topla
    await _startTrafficDataCollection(routeId);

    // Kullanıcı davranış verilerini topla
    await _startBehaviorDataCollection(routeId);

    // Periyodik veri kaydetme
    _startPeriodicDataSaving();
  }

  /// Veri toplamayı durdur
  static Future<void> stopDataCollection() async {
    _dataCollectionTimer?.cancel();
    _positionStream?.cancel();

    // Son verileri kaydet
    await _saveCollectedData();

    _currentSessionId = null;
  }

  /// Konum takibini başlat
  static Future<void> _startPositionTracking(
    String routeId,
    Map<String, dynamic> routeContext,
  ) async {
    try {
      _positionStream =
          Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 10, // 10 metre değişiklikte güncelle
            ),
          ).listen(
            (Position position) {
              _positionHistory.add(
                PositionData(
                  latitude: position.latitude,
                  longitude: position.longitude,
                  accuracy: position.accuracy,
                  speed: position.speed,
                  heading: position.heading,
                  timestamp: DateTime.now(),
                  routeId: routeId,
                  sessionId: _currentSessionId ?? '',
                ),
              );
            },
            onError: (error) {
              print('Position tracking error: $error');
            },
          );
    } catch (e) {
      print('Error starting position tracking: $e');
    }
  }

  /// Trafik verisi toplamayı başlat
  static Future<void> _startTrafficDataCollection(String routeId) async {
    // Her 30 saniyede bir trafik verisi topla
    Timer.periodic(const Duration(seconds: 30), (timer) async {
      if (_currentSessionId == null) {
        timer.cancel();
        return;
      }

      try {
        final currentPosition = _positionHistory.isNotEmpty
            ? _positionHistory.last
            : null;

        if (currentPosition != null) {
          final trafficData = await _collectTrafficData(
            currentPosition.latitude,
            currentPosition.longitude,
            routeId,
          );

          if (trafficData != null) {
            _trafficHistory.add(trafficData);
          }
        }
      } catch (e) {
        print('Traffic data collection error: $e');
      }
    });
  }

  /// Kullanıcı davranış verisi toplamayı başlat
  static Future<void> _startBehaviorDataCollection(String routeId) async {
    // Her 10 saniyede bir davranış verisi topla
    Timer.periodic(const Duration(seconds: 10), (timer) async {
      if (_currentSessionId == null) {
        timer.cancel();
        return;
      }

      try {
        final behaviorData = UserBehaviorData(
          timestamp: DateTime.now(),
          routeId: routeId,
          sessionId: _currentSessionId ?? '',
          speed: _positionHistory.isNotEmpty
              ? _positionHistory.last.speed
              : 0.0,
          acceleration: _calculateAcceleration(),
          routeDeviation: _calculateRouteDeviation(),
          userActions: _getRecentUserActions(),
        );

        _behaviorHistory.add(behaviorData);
      } catch (e) {
        print('Behavior data collection error: $e');
      }
    });
  }

  /// Periyodik veri kaydetmeyi başlat
  static void _startPeriodicDataSaving() {
    _dataCollectionTimer = Timer.periodic(
      const Duration(minutes: 2), // Her 2 dakikada bir kaydet
      (timer) async {
        if (_currentSessionId == null) {
          timer.cancel();
          return;
        }

        await _saveCollectedData();
      },
    );
  }

  /// Trafik verisi topla
  static Future<TrafficData?> _collectTrafficData(
    double latitude,
    double longitude,
    String routeId,
  ) async {
    try {
      // Google Roads API'den trafik verisi al
      // Bu kısım mevcut TrafficService ile entegre edilecek

      // Şimdilik simüle edilmiş veri
      final random = math.Random();
      return TrafficData(
        latitude: latitude,
        longitude: longitude,
        currentSpeed: 30.0 + random.nextDouble() * 40.0, // 30-70 km/h
        freeFlowSpeed: 50.0 + random.nextDouble() * 30.0, // 50-80 km/h
        congestionLevel: random.nextDouble(),
        roadType: 'main_road',
        timestamp: DateTime.now(),
        routeId: routeId,
        sessionId: _currentSessionId ?? '',
      );
    } catch (e) {
      print('Error collecting traffic data: $e');
      return null;
    }
  }

  /// İvme hesapla
  static double _calculateAcceleration() {
    if (_positionHistory.length < 2) return 0.0;

    final current = _positionHistory.last;
    final previous = _positionHistory[_positionHistory.length - 2];

    final timeDiff = current.timestamp.difference(previous.timestamp).inSeconds;
    if (timeDiff == 0) return 0.0;

    final speedDiff = current.speed - previous.speed;
    return speedDiff / timeDiff; // m/s²
  }

  /// Rota sapmasını hesapla
  static double _calculateRouteDeviation() {
    // Bu kısım gerçek rota ile karşılaştırma yapacak
    // Şimdilik rastgele değer döndür
    return math.Random().nextDouble() * 0.1; // 0-10% sapma
  }

  /// Son kullanıcı aksiyonlarını al
  static List<String> _getRecentUserActions() {
    // Bu kısım UI etkileşimlerini takip edecek
    // Şimdilik boş liste döndür
    return [];
  }

  /// Toplanan verileri kaydet
  static Future<void> _saveCollectedData() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null || _currentSessionId == null) return;

    try {
      // Konum verilerini kaydet
      if (_positionHistory.isNotEmpty) {
        await _db.collection('real_time_positions').add({
          'userId': uid,
          'sessionId': _currentSessionId,
          'positions': _positionHistory.map((p) => p.toMap()).toList(),
          'timestamp': FieldValue.serverTimestamp(),
        });
        _positionHistory.clear();
      }

      // Trafik verilerini kaydet
      if (_trafficHistory.isNotEmpty) {
        await _db.collection('real_time_traffic').add({
          'userId': uid,
          'sessionId': _currentSessionId,
          'trafficData': _trafficHistory.map((t) => t.toMap()).toList(),
          'timestamp': FieldValue.serverTimestamp(),
        });
        _trafficHistory.clear();
      }

      // Davranış verilerini kaydet
      if (_behaviorHistory.isNotEmpty) {
        await _db.collection('real_time_behavior').add({
          'userId': uid,
          'sessionId': _currentSessionId,
          'behaviorData': _behaviorHistory.map((b) => b.toMap()).toList(),
          'timestamp': FieldValue.serverTimestamp(),
        });
        _behaviorHistory.clear();
      }
    } catch (e) {
      print('Error saving collected data: $e');
    }
  }

  /// Kullanıcı geri bildirimini kaydet
  static Future<void> saveUserFeedback({
    required String routeId,
    required double satisfaction,
    required String feedback,
    required Map<String, dynamic> context,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    try {
      await _db.collection('user_feedback').add({
        'userId': uid,
        'routeId': routeId,
        'sessionId': _currentSessionId,
        'satisfaction': satisfaction,
        'feedback': feedback,
        'context': context,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error saving user feedback: $e');
    }
  }

  /// Model eğitimi için veri hazırla
  static Future<Map<String, dynamic>> prepareTrainingData({
    required String userId,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      // Kullanıcının tüm verilerini al
      final positionSnapshot = await _db
          .collection('real_time_positions')
          .where('userId', isEqualTo: userId)
          .where(
            'timestamp',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate),
          )
          .where('timestamp', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
          .get();

      final trafficSnapshot = await _db
          .collection('real_time_traffic')
          .where('userId', isEqualTo: userId)
          .where(
            'timestamp',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate),
          )
          .where('timestamp', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
          .get();

      final behaviorSnapshot = await _db
          .collection('real_time_behavior')
          .where('userId', isEqualTo: userId)
          .where(
            'timestamp',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate),
          )
          .where('timestamp', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
          .get();

      final feedbackSnapshot = await _db
          .collection('user_feedback')
          .where('userId', isEqualTo: userId)
          .where(
            'timestamp',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startDate),
          )
          .where('timestamp', isLessThanOrEqualTo: Timestamp.fromDate(endDate))
          .get();

      return {
        'positions': positionSnapshot.docs.map((doc) => doc.data()).toList(),
        'traffic': trafficSnapshot.docs.map((doc) => doc.data()).toList(),
        'behavior': behaviorSnapshot.docs.map((doc) => doc.data()).toList(),
        'feedback': feedbackSnapshot.docs.map((doc) => doc.data()).toList(),
        'total_records':
            positionSnapshot.docs.length +
            trafficSnapshot.docs.length +
            behaviorSnapshot.docs.length +
            feedbackSnapshot.docs.length,
      };
    } catch (e) {
      print('Error preparing training data: $e');
      return {'error': e.toString()};
    }
  }
}

/// Konum verisi modeli
class PositionData {
  final double latitude;
  final double longitude;
  final double accuracy;
  final double speed;
  final double heading;
  final DateTime timestamp;
  final String routeId;
  final String sessionId;

  PositionData({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.speed,
    required this.heading,
    required this.timestamp,
    required this.routeId,
    required this.sessionId,
  });

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
      'speed': speed,
      'heading': heading,
      'timestamp': Timestamp.fromDate(timestamp),
      'routeId': routeId,
      'sessionId': sessionId,
    };
  }
}

/// Trafik verisi modeli
class TrafficData {
  final double latitude;
  final double longitude;
  final double currentSpeed;
  final double freeFlowSpeed;
  final double congestionLevel;
  final String roadType;
  final DateTime timestamp;
  final String routeId;
  final String sessionId;

  TrafficData({
    required this.latitude,
    required this.longitude,
    required this.currentSpeed,
    required this.freeFlowSpeed,
    required this.congestionLevel,
    required this.roadType,
    required this.timestamp,
    required this.routeId,
    required this.sessionId,
  });

  Map<String, dynamic> toMap() {
    return {
      'latitude': latitude,
      'longitude': longitude,
      'currentSpeed': currentSpeed,
      'freeFlowSpeed': freeFlowSpeed,
      'congestionLevel': congestionLevel,
      'roadType': roadType,
      'timestamp': Timestamp.fromDate(timestamp),
      'routeId': routeId,
      'sessionId': sessionId,
    };
  }
}

/// Kullanıcı davranış verisi modeli
class UserBehaviorData {
  final DateTime timestamp;
  final String routeId;
  final String sessionId;
  final double speed;
  final double acceleration;
  final double routeDeviation;
  final List<String> userActions;

  UserBehaviorData({
    required this.timestamp,
    required this.routeId,
    required this.sessionId,
    required this.speed,
    required this.acceleration,
    required this.routeDeviation,
    required this.userActions,
  });

  Map<String, dynamic> toMap() {
    return {
      'timestamp': Timestamp.fromDate(timestamp),
      'routeId': routeId,
      'sessionId': sessionId,
      'speed': speed,
      'acceleration': acceleration,
      'routeDeviation': routeDeviation,
      'userActions': userActions,
    };
  }
}
