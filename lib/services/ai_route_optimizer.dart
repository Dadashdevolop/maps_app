import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// AI Rota Optimizatörü
/// Eğitilmiş arı algoritması modelini kullanarak rota optimizasyonu yapar
class AIRouteOptimizer {
  static const String _baseUrl = 'http://localhost:5000'; // Python backend URL
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Rota optimizasyonu yap
  static Future<Map<String, dynamic>> optimizeRoute({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
    required String travelMode,
    Map<String, dynamic>? userPreferences,
  }) async {
    try {
      // 1. Mevcut rotayı al
      final currentRoute = await _getCurrentRoute(
        startLat,
        startLng,
        endLat,
        endLng,
        travelMode,
      );

      // 2. Trafik verilerini topla
      final trafficData = await _collectTrafficData(
        startLat,
        startLng,
        endLat,
        endLng,
      );

      // 3. Kullanıcı tercihlerini al
      final preferences = userPreferences ?? await _getUserPreferences();

      // 4. AI modeli ile optimizasyon yap
      final optimizedRoute = await _callAIModel({
        'start_lat': startLat,
        'start_lng': startLng,
        'end_lat': endLat,
        'end_lng': endLng,
        'travel_mode': travelMode,
        'current_route': currentRoute,
        'traffic_data': trafficData,
        'user_preferences': preferences,
      });

      // 5. Sonucu kaydet ve döndür
      await _saveOptimizationResult(optimizedRoute);

      return optimizedRoute;
    } catch (e) {
      print('AI rota optimizasyon hatası: $e');
      // Hata durumunda varsayılan rota döndür
      return await _getFallbackRoute(startLat, startLng, endLat, endLng);
    }
  }

  /// Mevcut rotayı Google Maps'ten al
  static Future<Map<String, dynamic>> _getCurrentRoute(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
    String travelMode,
  ) async {
    // Google Maps Directions API çağrısı
    final response = await http.get(
      Uri.parse(
        'https://maps.googleapis.com/maps/api/directions/json?'
        'origin=$startLat,$startLng&'
        'destination=$endLat,$endLng&'
        'mode=$travelMode&'
        'key=YOUR_GOOGLE_MAPS_API_KEY',
      ),
    );

    if (response.statusCode == 200) {
      final data = json.decode(response.body);
      return data;
    }

    throw Exception('Rota alınamadı');
  }

  /// Trafik verilerini topla
  static Future<Map<String, dynamic>> _collectTrafficData(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) async {
    final trafficData = <String, dynamic>{};

    try {
      // 1. Gerçek zamanlı trafik verileri
      final realTimeTraffic = await _getRealTimeTraffic(
        startLat,
        startLng,
        endLat,
        endLng,
      );
      trafficData['real_time'] = realTimeTraffic;

      // 2. Tarihsel trafik verileri
      final historicalTraffic = await _getHistoricalTraffic(
        startLat,
        startLng,
        endLat,
        endLng,
      );
      trafficData['historical'] = historicalTraffic;

      // 3. Kullanıcı trafik raporları
      final userReports = await _getUserTrafficReports(
        startLat,
        startLng,
        endLat,
        endLng,
      );
      trafficData['user_reports'] = userReports;

      // 4. İBB verileri
      final ibbData = await _getIBBData(startLat, startLng, endLat, endLng);
      trafficData['ibb'] = ibbData;
    } catch (e) {
      print('Trafik veri toplama hatası: $e');
    }

    return trafficData;
  }

  /// Gerçek zamanlı trafik verileri
  static Future<Map<String, dynamic>> _getRealTimeTraffic(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) async {
    // Google Maps Traffic API veya başka trafik servisi
    return {
      'congestion_level': 'moderate',
      'speed_factor': 0.8,
      'incidents': [],
    };
  }

  /// Tarihsel trafik verileri
  static Future<Map<String, dynamic>> _getHistoricalTraffic(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) async {
    // Firebase'den tarihsel veriler
    final now = DateTime.now();
    final hour = now.hour;
    final dayOfWeek = now.weekday;

    return {
      'hour': hour,
      'day_of_week': dayOfWeek,
      'avg_speed': 45.0,
      'congestion_probability': 0.3,
    };
  }

  /// Kullanıcı trafik raporları
  static Future<List<Map<String, dynamic>>> _getUserTrafficReports(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) async {
    try {
      final reports = await _firestore
          .collection('traffic_reports')
          .where('latitude', isGreaterThanOrEqualTo: startLat - 0.01)
          .where('latitude', isLessThanOrEqualTo: endLat + 0.01)
          .where('longitude', isGreaterThanOrEqualTo: startLng - 0.01)
          .where('longitude', isLessThanOrEqualTo: endLng + 0.01)
          .where('isActive', isEqualTo: true)
          .get();

      return reports.docs.map((doc) => doc.data()).toList();
    } catch (e) {
      print('Kullanıcı raporları alınamadı: $e');
      return [];
    }
  }

  /// İBB verileri
  static Future<Map<String, dynamic>> _getIBBData(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) async {
    // İBB API'sinden veri al
    return {
      'region': 'Kadıköy',
      'traffic_density': 0.7,
      'air_quality': 45,
      'events': [],
    };
  }

  /// Kullanıcı tercihlerini al
  static Future<Map<String, dynamic>> _getUserPreferences() async {
    final user = _auth.currentUser;
    if (user == null) return {};

    try {
      final doc = await _firestore
          .collection('user_preferences')
          .doc(user.uid)
          .get();

      return doc.data() ?? {};
    } catch (e) {
      print('Kullanıcı tercihleri alınamadı: $e');
      return {};
    }
  }

  /// AI modelini çağır
  static Future<Map<String, dynamic>> _callAIModel(
    Map<String, dynamic> input,
  ) async {
    try {
      // Python backend'e istek gönder
      final response = await http.post(
        Uri.parse('$_baseUrl/optimize_route'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(input),
      );

      if (response.statusCode == 200) {
        return json.decode(response.body);
      } else {
        throw Exception('AI model hatası: ${response.statusCode}');
      }
    } catch (e) {
      print('AI model çağrı hatası: $e');
      // Offline modda basit optimizasyon
      return _offlineOptimization(input);
    }
  }

  /// Offline optimizasyon (AI model kullanılamadığında)
  static Map<String, dynamic> _offlineOptimization(Map<String, dynamic> input) {
    // Basit kurallar tabanlı optimizasyon
    final currentRoute = input['current_route'] as Map<String, dynamic>;
    final trafficData = input['traffic_data'] as Map<String, dynamic>;

    // Trafik durumuna göre rota ayarla
    final congestionLevel =
        trafficData['real_time']?['congestion_level'] ?? 'moderate';

    Map<String, dynamic> optimizedRoute = Map.from(currentRoute);

    switch (congestionLevel) {
      case 'heavy':
        // Ağır trafikte alternatif yollar öner
        optimizedRoute['optimization'] = 'avoid_highways';
        optimizedRoute['confidence'] = 0.8;
        break;
      case 'moderate':
        optimizedRoute['optimization'] = 'balanced';
        optimizedRoute['confidence'] = 0.6;
        break;
      case 'light':
        optimizedRoute['optimization'] = 'fastest';
        optimizedRoute['confidence'] = 0.9;
        break;
    }

    return optimizedRoute;
  }

  /// Optimizasyon sonucunu kaydet
  static Future<void> _saveOptimizationResult(
    Map<String, dynamic> result,
  ) async {
    try {
      await _firestore.collection('ai_optimizations').add({
        'timestamp': FieldValue.serverTimestamp(),
        'result': result,
        'userId': _auth.currentUser?.uid,
      });
    } catch (e) {
      print('Optimizasyon sonucu kaydedilemedi: $e');
    }
  }

  /// Varsayılan rota (hata durumunda)
  static Future<Map<String, dynamic>> _getFallbackRoute(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) async {
    return {
      'status': 'fallback',
      'message': 'AI optimizasyon kullanılamıyor, varsayılan rota kullanılıyor',
      'route': await _getCurrentRoute(
        startLat,
        startLng,
        endLat,
        endLng,
        'driving',
      ),
    };
  }

  /// Rota önerilerini al
  static Future<List<Map<String, dynamic>>> getRouteSuggestions({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) async {
    try {
      // AI ile optimize edilmiş rotalar
      final optimizedRoute = await optimizeRoute(
        startLat: startLat,
        startLng: startLng,
        endLat: endLat,
        endLng: endLng,
        travelMode: 'driving',
      );

      // Alternatif rotalar oluştur
      final suggestions = <Map<String, dynamic>>[];

      // 1. AI optimize edilmiş rota
      suggestions.add({
        'id': 'ai_optimized',
        'name': 'AI Optimize Edilmiş',
        'description': 'Yapay zeka ile optimize edilmiş rota',
        'route': optimizedRoute,
        'confidence': optimizedRoute['confidence'] ?? 0.8,
        'icon': '🤖',
        'color': 0xFF4CAF50,
      });

      // 2. En hızlı rota
      suggestions.add({
        'id': 'fastest',
        'name': 'En Hızlı',
        'description': 'En kısa sürede ulaşım',
        'route': await _getCurrentRoute(
          startLat,
          startLng,
          endLat,
          endLng,
          'driving',
        ),
        'confidence': 0.9,
        'icon': '⚡',
        'color': 0xFF2196F3,
      });

      // 3. En kısa rota
      suggestions.add({
        'id': 'shortest',
        'name': 'En Kısa',
        'description': 'En kısa mesafe',
        'route': await _getCurrentRoute(
          startLat,
          startLng,
          endLat,
          endLng,
          'driving',
        ),
        'confidence': 0.7,
        'icon': '📏',
        'color': 0xFF9C27B0,
      });

      return suggestions;
    } catch (e) {
      print('Rota önerileri alınamadı: $e');
      return [];
    }
  }
}
