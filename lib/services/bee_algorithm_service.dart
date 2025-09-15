import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/bee_route_model.dart';
import 'ibb_data_service.dart';
import 'traffic_report_service.dart';

/// Arı Algoritması ile Rota Optimizasyonu Servisi
///
/// Bu servis, kullanıcı geri bildirimlerini ve gerçek zamanlı trafik verilerini
/// kullanarak en optimal rotaları bulmak için Arı Algoritması (Artificial Bee Colony)
/// kullanır.
class BeeAlgorithmService {
  static final _db = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  // Arı algoritması parametreleri
  static const int _colonySize = 50; // Toplam arı sayısı
  static const int _employedBees = 25; // İstihdam edilen arı sayısı
  static const int _onlookerBees = 20; // Gözlemci arı sayısı
  static const int _maxIterations = 100; // Maksimum iterasyon sayısı
  static const double _abandonmentLimit = 0.6; // Terk etme limiti

  /// Ana rota optimizasyon fonksiyonu
  static Future<List<BeeRoute>> optimizeRoute({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
    required String mode,
    required Map<String, dynamic> userPreferences,
  }) async {
    try {
      // 1. Mevcut rota seçeneklerini al
      final baseRoutes = await _getBaseRoutes(
        startLat,
        startLng,
        endLat,
        endLng,
        mode,
      );

      if (baseRoutes.isEmpty) return [];

      // 2. Kullanıcı geçmiş verilerini ve tercihlerini al
      final userHistory = await _getUserRouteHistory();
      final trafficData = await _getRealTimeTrafficData(
        startLat,
        startLng,
        endLat,
        endLng,
      );

      // 3. Arı algoritmasını çalıştır
      final optimizedRoutes = await _runBeeAlgorithm(
        baseRoutes: baseRoutes,
        userHistory: userHistory,
        trafficData: trafficData,
        userPreferences: userPreferences,
      );

      // 4. Sonuçları kaydet ve geri bildirim için hazırla
      await _saveOptimizationResult(optimizedRoutes, userPreferences);

      return optimizedRoutes;
    } catch (e) {
      print('Bee algorithm error: $e');
      return [];
    }
  }

  /// Temel rota seçeneklerini al
  static Future<List<BeeRoute>> _getBaseRoutes(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
    String mode,
  ) async {
    // Google Directions API'den temel rotaları al
    // Bu kısım mevcut EnhancedRoutingService ile entegre edilecek
    return [];
  }

  /// Kullanıcının geçmiş rota tercihlerini al
  static Future<List<UserRouteHistory>> _getUserRouteHistory() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return [];

    try {
      final snapshot = await _db
          .collection('user_route_history')
          .where('userId', isEqualTo: uid)
          .orderBy('timestamp', descending: true)
          .limit(100)
          .get();

      return snapshot.docs
          .map((doc) => UserRouteHistory.fromFirestore(doc))
          .toList();
    } catch (e) {
      print('Error fetching user history: $e');
      return [];
    }
  }

  /// Gerçek zamanlı trafik verilerini al
  static Future<Map<String, dynamic>> _getRealTimeTrafficData(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) async {
    try {
      // İBB verilerini al
      final startRegionData = await IBBDataService.getRegionData(
        latitude: startLat,
        longitude: startLng,
        radiusKm: 2.0, // 2km yarıçap
      );

      final endRegionData = await IBBDataService.getRegionData(
        latitude: endLat,
        longitude: endLng,
        radiusKm: 2.0,
      );

      // Rota boyunca orta nokta verilerini al
      final midLat = (startLat + endLat) / 2;
      final midLng = (startLng + endLng) / 2;
      final midRegionData = await IBBDataService.getRegionData(
        latitude: midLat,
        longitude: midLng,
        radiusKm: 5.0, // Daha geniş yarıçap
      );

      // Kullanıcı trafik raporlarını al
      final userReports = await TrafficReportService.getActiveReportsInArea(
        latitude: midLat,
        longitude: midLng,
        radiusKm: 3.0,
      );

      return {
        'start_region': {
          'traffic_intensity': startRegionData.trafficIntensityScore,
          'air_quality': startRegionData.airQualityScore,
          'event_intensity': startRegionData.eventIntensityScore,
          'bus_count': startRegionData.busData.length,
          'metro_stations': startRegionData.metroData.length,
          'camera_count': startRegionData.cameraData.length,
        },
        'end_region': {
          'traffic_intensity': endRegionData.trafficIntensityScore,
          'air_quality': endRegionData.airQualityScore,
          'event_intensity': endRegionData.eventIntensityScore,
          'bus_count': endRegionData.busData.length,
          'metro_stations': endRegionData.metroData.length,
          'camera_count': endRegionData.cameraData.length,
        },
        'mid_region': {
          'traffic_intensity': midRegionData.trafficIntensityScore,
          'air_quality': midRegionData.airQualityScore,
          'event_intensity': midRegionData.eventIntensityScore,
          'bus_count': midRegionData.busData.length,
          'metro_stations': midRegionData.metroData.length,
          'camera_count': midRegionData.cameraData.length,
        },
        'road_conditions': midRegionData.roadData
            .map(
              (road) => {
                'condition': road.condition,
                'reason': road.reason,
                'impact_level': road.impactLevel,
                'latitude': road.latitude,
                'longitude': road.longitude,
              },
            )
            .toList(),
        'events': midRegionData.eventData
            .map(
              (event) => {
                'title': event.title,
                'type': event.type,
                'expected_attendance': event.expectedAttendance,
                'start_date': event.startDate.toIso8601String(),
                'end_date': event.endDate.toIso8601String(),
                'latitude': event.latitude,
                'longitude': event.longitude,
              },
            )
            .toList(),
        'user_reports': userReports
            .map(
              (report) => {
                'id': report.id,
                'type': report.reportType,
                'severity': report.severity,
                'description': report.description,
                'latitude': report.latitude,
                'longitude': report.longitude,
                'timestamp': report.timestamp.toIso8601String(),
                'upvotes': report.upvotes,
                'downvotes': report.downvotes,
                'reliability_score': report.reliabilityScore,
              },
            )
            .toList(),
        'user_reports_count': userReports.length,
        'user_reports_impact': _calculateUserReportsImpact(userReports),
      };
    } catch (e) {
      print('İBB veri hatası: $e');
      return {};
    }
  }

  /// Arı algoritmasını çalıştır
  static Future<List<BeeRoute>> _runBeeAlgorithm({
    required List<BeeRoute> baseRoutes,
    required List<UserRouteHistory> userHistory,
    required Map<String, dynamic> trafficData,
    required Map<String, dynamic> userPreferences,
  }) async {
    final colony = <Bee>[];
    final bestRoutes = <BeeRoute>[];

    // 1. Koloniyi başlat
    for (int i = 0; i < _colonySize; i++) {
      colony.add(
        Bee(
          id: i,
          position: _generateRandomPosition(baseRoutes),
          fitness: 0.0,
          trialCount: 0,
          isEmployed: i < _employedBees,
        ),
      );
    }

    // 2. Ana döngü
    for (int iteration = 0; iteration < _maxIterations; iteration++) {
      // İstihdam edilen arıların çalışması
      await _employedBeesPhase(
        colony,
        userHistory,
        trafficData,
        userPreferences,
      );

      // Gözlemci arıların çalışması
      await _onlookerBeesPhase(
        colony,
        userHistory,
        trafficData,
        userPreferences,
      );

      // Keşif arılarının çalışması
      await _scoutBeesPhase(colony, baseRoutes);

      // En iyi çözümleri güncelle
      _updateBestRoutes(colony, bestRoutes);
    }

    return bestRoutes.take(5).toList(); // En iyi 5 rotayı döndür
  }

  /// İstihdam edilen arıların çalışma fazı
  static Future<void> _employedBeesPhase(
    List<Bee> colony,
    List<UserRouteHistory> userHistory,
    Map<String, dynamic> trafficData,
    Map<String, dynamic> userPreferences,
  ) async {
    for (final bee in colony.where((b) => b.isEmployed)) {
      // Yeni pozisyon öner
      final newPosition = _generateNewPosition(bee.position);

      // Fitness hesapla
      final newFitness = await _calculateFitness(
        newPosition,
        userHistory,
        trafficData,
        userPreferences,
      );

      // Eğer yeni pozisyon daha iyiyse güncelle
      if (newFitness > bee.fitness) {
        bee.position = newPosition;
        bee.fitness = newFitness;
        bee.trialCount = 0;
      } else {
        bee.trialCount++;
      }
    }
  }

  /// Gözlemci arıların çalışma fazı
  static Future<void> _onlookerBeesPhase(
    List<Bee> colony,
    List<UserRouteHistory> userHistory,
    Map<String, dynamic> trafficData,
    Map<String, dynamic> userPreferences,
  ) async {
    // Fitness değerlerine göre seçim olasılıklarını hesapla
    final probabilities = _calculateSelectionProbabilities(colony);

    for (int i = 0; i < _onlookerBees; i++) {
      // Rulet tekerleği ile arı seç
      final selectedBee = _selectBeeByRoulette(colony, probabilities);

      // Yeni pozisyon öner
      final newPosition = _generateNewPosition(selectedBee.position);

      // Fitness hesapla
      final newFitness = await _calculateFitness(
        newPosition,
        userHistory,
        trafficData,
        userPreferences,
      );

      // Eğer yeni pozisyon daha iyiyse güncelle
      if (newFitness > selectedBee.fitness) {
        selectedBee.position = newPosition;
        selectedBee.fitness = newFitness;
        selectedBee.trialCount = 0;
      } else {
        selectedBee.trialCount++;
      }
    }
  }

  /// Keşif arılarının çalışma fazı
  static Future<void> _scoutBeesPhase(
    List<Bee> colony,
    List<BeeRoute> baseRoutes,
  ) async {
    for (final bee in colony) {
      if (bee.trialCount > _abandonmentLimit * _maxIterations) {
        // Arıyı yeni pozisyona gönder
        bee.position = _generateRandomPosition(baseRoutes);
        bee.fitness = 0.0;
        bee.trialCount = 0;
      }
    }
  }

  /// Fitness fonksiyonu - kullanıcı tercihleri ve gerçek verileri dikkate alır
  static Future<double> _calculateFitness(
    List<double> position,
    List<UserRouteHistory> userHistory,
    Map<String, dynamic> trafficData,
    Map<String, dynamic> userPreferences,
  ) async {
    double fitness = 0.0;

    // 1. Mesafe faktörü (daha kısa rotalar daha yüksek fitness)
    final distance = position[0];
    fitness += (1000 / distance) * 0.3; // Mesafe ağırlığı %30

    // 2. Süre faktörü (daha hızlı rotalar daha yüksek fitness)
    final duration = position[1];
    fitness += (3600 / duration) * 0.4; // Süre ağırlığı %40

    // 3. Kullanıcı tercih faktörü
    final userPreferenceScore = _calculateUserPreferenceScore(
      position,
      userHistory,
      userPreferences,
    );
    fitness += userPreferenceScore * 0.2; // Kullanıcı tercihi ağırlığı %20

    // 4. Trafik faktörü
    final trafficScore = _calculateTrafficScore(position, trafficData);
    fitness += trafficScore * 0.1; // Trafik ağırlığı %10

    return fitness;
  }

  /// Kullanıcı tercih skorunu hesapla
  static double _calculateUserPreferenceScore(
    List<double> position,
    List<UserRouteHistory> userHistory,
    Map<String, dynamic> userPreferences,
  ) {
    if (userHistory.isEmpty) return 0.5; // Varsayılan skor

    // Kullanıcının geçmişte benzer rotaları tercih etme oranını hesapla
    double score = 0.0;
    int count = 0;

    for (final history in userHistory) {
      final similarity = _calculateRouteSimilarity(position, history.routeData);
      score += similarity * history.userSatisfaction;
      count++;
    }

    return count > 0 ? score / count : 0.5;
  }

  /// Trafik skorunu hesapla
  static double _calculateTrafficScore(
    List<double> position,
    Map<String, dynamic> trafficData,
  ) {
    if (trafficData.isEmpty) return 0.5;

    double score = 0.5; // Varsayılan skor

    try {
      // Başlangıç bölgesi trafik yoğunluğu
      final startTraffic =
          trafficData['start_region']?['traffic_intensity'] ?? 0.5;

      // Bitiş bölgesi trafik yoğunluğu
      final endTraffic = trafficData['end_region']?['traffic_intensity'] ?? 0.5;

      // Orta bölge trafik yoğunluğu
      final midTraffic = trafficData['mid_region']?['traffic_intensity'] ?? 0.5;

      // Ortalama trafik yoğunluğu (düşük değer daha iyi)
      final avgTraffic = (startTraffic + endTraffic + midTraffic) / 3;
      score = 1.0 - avgTraffic; // Tersine çevir (düşük trafik = yüksek skor)

      // Hava kalitesi etkisi
      final startAirQuality =
          trafficData['start_region']?['air_quality'] ?? 0.5;
      final endAirQuality = trafficData['end_region']?['air_quality'] ?? 0.5;
      final midAirQuality = trafficData['mid_region']?['air_quality'] ?? 0.5;
      final avgAirQuality =
          (startAirQuality + endAirQuality + midAirQuality) / 3;
      score += (1.0 - avgAirQuality) * 0.2; // Hava kalitesi ağırlığı %20

      // Etkinlik yoğunluğu etkisi
      final startEventIntensity =
          trafficData['start_region']?['event_intensity'] ?? 0.0;
      final endEventIntensity =
          trafficData['end_region']?['event_intensity'] ?? 0.0;
      final midEventIntensity =
          trafficData['mid_region']?['event_intensity'] ?? 0.0;
      final avgEventIntensity =
          (startEventIntensity + endEventIntensity + midEventIntensity) / 3;
      score -=
          avgEventIntensity *
          0.3; // Etkinlik yoğunluğu ağırlığı %30 (negatif etki)

      // Yol durumu etkisi
      final roadConditions = trafficData['road_conditions'] as List? ?? [];
      if (roadConditions.isNotEmpty) {
        double roadPenalty = 0.0;
        for (final road in roadConditions) {
          final condition = road['condition'] as String? ?? 'iyi';
          final impactLevel = (road['impact_level'] as int? ?? 1).toDouble();

          switch (condition) {
            case 'iyi':
              roadPenalty += 0.0;
              break;
            case 'orta':
              roadPenalty += 0.2 * impactLevel;
              break;
            case 'kötü':
              roadPenalty += 0.5 * impactLevel;
              break;
            case 'kapalı':
              roadPenalty += 1.0 * impactLevel;
              break;
          }
        }
        score -=
            roadPenalty /
            roadConditions.length *
            0.4; // Yol durumu ağırlığı %40
      }

      // Toplu taşıma erişilebilirliği
      final startBusCount =
          (trafficData['start_region']?['bus_count'] as int? ?? 0).toDouble();
      final endBusCount = (trafficData['end_region']?['bus_count'] as int? ?? 0)
          .toDouble();
      final startMetroCount =
          (trafficData['start_region']?['metro_stations'] as int? ?? 0)
              .toDouble();
      final endMetroCount =
          (trafficData['end_region']?['metro_stations'] as int? ?? 0)
              .toDouble();

      final publicTransportScore =
          ((startBusCount + endBusCount + startMetroCount + endMetroCount) /
              4) /
          10.0;
      score += publicTransportScore * 0.1; // Toplu taşıma ağırlığı %10

      // Kullanıcı raporları etkisi
      final userReportsImpact =
          trafficData['user_reports_impact'] as double? ?? 0.0;
      score -=
          userReportsImpact *
          0.5; // Kullanıcı raporları ağırlığı %50 (negatif etki)
    } catch (e) {
      print('Trafik skor hesaplama hatası: $e');
    }

    return score.clamp(0.0, 1.0);
  }

  /// Kullanıcı raporlarının etkisini hesapla
  static double _calculateUserReportsImpact(List<dynamic> userReports) {
    if (userReports.isEmpty) return 0.0;

    double totalImpact = 0.0;
    int validReports = 0;

    for (final report in userReports) {
      try {
        final reportType = report['type'] as String? ?? '';
        final severity = report['severity'] as String? ?? 'orta';
        final reliabilityScore = (report['reliability_score'] as num? ?? 0.5)
            .toDouble();

        // Rapor türüne göre temel etki
        double baseImpact = 0.5;
        switch (reportType) {
          case 'kaza':
            baseImpact = 0.9;
            break;
          case 'yol_calismasi':
            baseImpact = 0.7;
            break;
          case 'trafik_tikali':
            baseImpact = 0.6;
            break;
          case 'etkinlik':
            baseImpact = 0.4;
            break;
          case 'hava_durumu':
            baseImpact = 0.3;
            break;
          case 'diger':
            baseImpact = 0.2;
            break;
        }

        // Şiddet seviyesine göre çarpan
        double severityMultiplier = 1.0;
        switch (severity) {
          case 'dusuk':
            severityMultiplier = 0.5;
            break;
          case 'orta':
            severityMultiplier = 0.75;
            break;
          case 'yuksek':
            severityMultiplier = 1.0;
            break;
          case 'kritik':
            severityMultiplier = 1.5;
            break;
        }

        // Güvenilirlik skoruna göre çarpan
        final reliabilityMultiplier = reliabilityScore;

        // Toplam etki hesapla
        final reportImpact =
            baseImpact * severityMultiplier * reliabilityMultiplier;
        totalImpact += reportImpact;
        validReports++;
      } catch (e) {
        print('Rapor etki hesaplama hatası: $e');
        continue;
      }
    }

    return validReports > 0
        ? (totalImpact / validReports).clamp(0.0, 1.0)
        : 0.0;
  }

  /// Rota benzerliğini hesapla
  static double _calculateRouteSimilarity(
    List<double> position1,
    Map<String, dynamic> position2,
  ) {
    // İki rota arasındaki benzerliği hesapla
    return 0.5; // Varsayılan benzerlik
  }

  /// Yeni pozisyon üret
  static List<double> _generateNewPosition(List<double> currentPosition) {
    final random = math.Random();
    final newPosition = List<double>.from(currentPosition);

    // Pozisyonu rastgele değiştir
    for (int i = 0; i < newPosition.length; i++) {
      newPosition[i] += (random.nextDouble() - 0.5) * 0.1;
    }

    return newPosition;
  }

  /// Rastgele pozisyon üret
  static List<double> _generateRandomPosition(List<BeeRoute> baseRoutes) {
    if (baseRoutes.isEmpty) {
      return [
        math.Random().nextDouble() * 1000,
        math.Random().nextDouble() * 3600,
      ];
    }

    final route = baseRoutes[math.Random().nextInt(baseRoutes.length)];
    return [route.distance, route.duration];
  }

  /// Seçim olasılıklarını hesapla
  static List<double> _calculateSelectionProbabilities(List<Bee> colony) {
    final totalFitness = colony.fold(0.0, (total, bee) => total + bee.fitness);
    return colony.map((bee) => bee.fitness / totalFitness).toList();
  }

  /// Rulet tekerleği ile arı seç
  static Bee _selectBeeByRoulette(
    List<Bee> colony,
    List<double> probabilities,
  ) {
    final random = math.Random();
    final randomValue = random.nextDouble();

    double cumulativeProbability = 0.0;
    for (int i = 0; i < colony.length; i++) {
      cumulativeProbability += probabilities[i];
      if (randomValue <= cumulativeProbability) {
        return colony[i];
      }
    }

    return colony.last;
  }

  /// En iyi rotaları güncelle
  static void _updateBestRoutes(List<Bee> colony, List<BeeRoute> bestRoutes) {
    colony.sort((a, b) => b.fitness.compareTo(a.fitness));

    for (int i = 0; i < math.min(5, colony.length); i++) {
      final bee = colony[i];
      final route = BeeRoute(
        id: 'bee_${bee.id}',
        distance: bee.position[0],
        duration: bee.position[1],
        fitness: bee.fitness,
        algorithm: 'bee_colony',
        confidence: bee.fitness / 100.0,
      );

      if (bestRoutes.length < 5) {
        bestRoutes.add(route);
      } else if (route.fitness > bestRoutes.last.fitness) {
        bestRoutes[4] = route;
        bestRoutes.sort((a, b) => b.fitness.compareTo(a.fitness));
      }
    }
  }

  /// Optimizasyon sonucunu kaydet
  static Future<void> _saveOptimizationResult(
    List<BeeRoute> routes,
    Map<String, dynamic> userPreferences,
  ) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;

    try {
      await _db.collection('bee_optimization_results').add({
        'userId': uid,
        'timestamp': FieldValue.serverTimestamp(),
        'routes': routes.map((r) => r.toMap()).toList(),
        'userPreferences': userPreferences,
        'algorithm': 'bee_colony',
      });
    } catch (e) {
      print('Error saving optimization result: $e');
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
        'satisfaction': satisfaction,
        'feedback': feedback,
        'context': context,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('Error saving user feedback: $e');
    }
  }

  /// Model performansını analiz et
  static Future<Map<String, dynamic>> analyzeModelPerformance() async {
    try {
      final snapshot = await _db
          .collection('user_feedback')
          .orderBy('timestamp', descending: true)
          .limit(1000)
          .get();

      if (snapshot.docs.isEmpty) {
        return {'status': 'no_data'};
      }

      final feedbacks = snapshot.docs
          .map((doc) => UserFeedback.fromFirestore(doc))
          .toList();

      // Performans metriklerini hesapla
      final avgSatisfaction =
          feedbacks.map((f) => f.satisfaction).reduce((a, b) => a + b) /
          feedbacks.length;

      final positiveFeedback = feedbacks
          .where((f) => f.satisfaction >= 0.7)
          .length;

      return {
        'status': 'success',
        'total_feedbacks': feedbacks.length,
        'average_satisfaction': avgSatisfaction,
        'positive_feedback_rate': positiveFeedback / feedbacks.length,
        'last_updated': DateTime.now().toIso8601String(),
      };
    } catch (e) {
      print('Error analyzing model performance: $e');
      return {'status': 'error', 'message': e.toString()};
    }
  }
}

/// Arı sınıfı
class Bee {
  final int id;
  List<double> position;
  double fitness;
  int trialCount;
  final bool isEmployed;

  Bee({
    required this.id,
    required this.position,
    required this.fitness,
    required this.trialCount,
    required this.isEmployed,
  });
}
