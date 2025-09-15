import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'ibb_data_service.dart';

/// İBB Veri Senkronizasyon Servisi
///
/// Bu servis, İBB'den alınan verileri Firebase'e kaydeder
/// ve makine öğrenmesi modelini eğitmek için hazırlar.
class IBBDataSyncService {
  static final _db = FirebaseFirestore.instance;

  static Timer? _syncTimer;
  static bool _isSyncing = false;

  /// İBB veri senkronizasyonunu başlat
  static void startDataSync() {
    if (_isSyncing) return;

    _isSyncing = true;

    // Her 5 dakikada bir senkronizasyon yap
    _syncTimer = Timer.periodic(const Duration(minutes: 5), (timer) async {
      await _syncAllIBBData();
    });

    // İlk senkronizasyonu hemen yap
    _syncAllIBBData();
  }

  /// İBB veri senkronizasyonunu durdur
  static void stopDataSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
    _isSyncing = false;
  }

  /// Tüm İBB verilerini senkronize et
  static Future<void> _syncAllIBBData() async {
    try {
      print('🔄 İBB veri senkronizasyonu başlatılıyor...');

      // Paralel olarak tüm veri türlerini senkronize et
      await Future.wait([
        _syncTrafficData(),
        _syncAirQualityData(),
        _syncEventData(),
        _syncRoadConditionData(),
        _syncPublicTransportData(),
      ]);

      print('✅ İBB veri senkronizasyonu tamamlandı');
    } catch (e) {
      print('❌ İBB veri senkronizasyon hatası: $e');
    }
  }

  /// Trafik verilerini senkronize et
  static Future<void> _syncTrafficData() async {
    try {
      final trafficData = await IBBDataService.getTrafficCameraData();

      if (trafficData.isNotEmpty) {
        final batch = _db.batch();

        for (final camera in trafficData) {
          final docRef = _db.collection('ibb_traffic_data').doc();
          batch.set(docRef, {
            'camera_id': camera.id,
            'name': camera.name,
            'latitude': camera.latitude,
            'longitude': camera.longitude,
            'status': camera.status,
            'vehicle_count': camera.vehicleCount,
            'average_speed': camera.averageSpeed,
            'timestamp': FieldValue.serverTimestamp(),
            'source': 'ibb',
          });
        }

        await batch.commit();
        print('✅ ${trafficData.length} trafik verisi kaydedildi');
      }
    } catch (e) {
      print('❌ Trafik veri senkronizasyon hatası: $e');
    }
  }

  /// Hava kalitesi verilerini senkronize et
  static Future<void> _syncAirQualityData() async {
    try {
      final airQualityData = await IBBDataService.getAirQualityData();

      if (airQualityData.isNotEmpty) {
        final batch = _db.batch();

        for (final station in airQualityData) {
          final docRef = _db.collection('ibb_air_quality_data').doc();
          batch.set(docRef, {
            'station_id': station.id,
            'name': station.name,
            'latitude': station.latitude,
            'longitude': station.longitude,
            'pm25': station.pm25,
            'pm10': station.pm10,
            'no2': station.no2,
            'quality': station.quality,
            'timestamp': FieldValue.serverTimestamp(),
            'source': 'ibb',
          });
        }

        await batch.commit();
        print('✅ ${airQualityData.length} hava kalitesi verisi kaydedildi');
      }
    } catch (e) {
      print('❌ Hava kalitesi veri senkronizasyon hatası: $e');
    }
  }

  /// Etkinlik verilerini senkronize et
  static Future<void> _syncEventData() async {
    try {
      final eventData = await IBBDataService.getEventData();

      if (eventData.isNotEmpty) {
        final batch = _db.batch();

        for (final event in eventData) {
          final docRef = _db.collection('ibb_event_data').doc();
          batch.set(docRef, {
            'event_id': event.id,
            'title': event.title,
            'latitude': event.latitude,
            'longitude': event.longitude,
            'start_date': Timestamp.fromDate(event.startDate),
            'end_date': Timestamp.fromDate(event.endDate),
            'type': event.type,
            'expected_attendance': event.expectedAttendance,
            'status': event.status,
            'timestamp': FieldValue.serverTimestamp(),
            'source': 'ibb',
          });
        }

        await batch.commit();
        print('✅ ${eventData.length} etkinlik verisi kaydedildi');
      }
    } catch (e) {
      print('❌ Etkinlik veri senkronizasyon hatası: $e');
    }
  }

  /// Yol durumu verilerini senkronize et
  static Future<void> _syncRoadConditionData() async {
    try {
      final roadData = await IBBDataService.getRoadConditionData();

      if (roadData.isNotEmpty) {
        final batch = _db.batch();

        for (final road in roadData) {
          final docRef = _db.collection('ibb_road_condition_data').doc();
          batch.set(docRef, {
            'road_id': road.id,
            'name': road.name,
            'latitude': road.latitude,
            'longitude': road.longitude,
            'condition': road.condition,
            'reason': road.reason,
            'start_time': Timestamp.fromDate(road.startTime),
            'end_time': road.endTime != null
                ? Timestamp.fromDate(road.endTime!)
                : null,
            'impact_level': road.impactLevel,
            'timestamp': FieldValue.serverTimestamp(),
            'source': 'ibb',
          });
        }

        await batch.commit();
        print('✅ ${roadData.length} yol durumu verisi kaydedildi');
      }
    } catch (e) {
      print('❌ Yol durumu veri senkronizasyon hatası: $e');
    }
  }

  /// Toplu taşıma verilerini senkronize et
  static Future<void> _syncPublicTransportData() async {
    try {
      // İETT verilerini al
      final busData = await IBBDataService.getIETTData();

      // Metro verilerini al
      final metroData = await IBBDataService.getMetroData();

      if (busData.isNotEmpty || metroData.isNotEmpty) {
        final batch = _db.batch();

        // İETT verilerini kaydet
        for (final bus in busData) {
          final docRef = _db.collection('ibb_public_transport_data').doc();
          batch.set(docRef, {
            'vehicle_id': bus.id,
            'type': 'bus',
            'plate': bus.plate,
            'route': bus.route,
            'latitude': bus.latitude,
            'longitude': bus.longitude,
            'speed': bus.speed,
            'direction': bus.direction,
            'delay': bus.delay,
            'timestamp': FieldValue.serverTimestamp(),
            'source': 'ibb',
          });
        }

        // Metro verilerini kaydet
        for (final metro in metroData) {
          final docRef = _db.collection('ibb_public_transport_data').doc();
          batch.set(docRef, {
            'station_id': metro.id,
            'type': 'metro',
            'name': metro.name,
            'latitude': metro.latitude,
            'longitude': metro.longitude,
            'passenger_count': metro.passengerCount,
            'status': metro.status,
            'wait_time': metro.waitTime,
            'timestamp': FieldValue.serverTimestamp(),
            'source': 'ibb',
          });
        }

        await batch.commit();
        print(
          '✅ ${busData.length + metroData.length} toplu taşıma verisi kaydedildi',
        );
      }
    } catch (e) {
      print('❌ Toplu taşıma veri senkronizasyon hatası: $e');
    }
  }

  /// Belirli bir bölge için İBB verilerini al ve kaydet
  static Future<IBBRegionData> syncRegionData({
    required double latitude,
    required double longitude,
    required double radiusKm,
  }) async {
    try {
      // Bölge verilerini al
      final regionData = await IBBDataService.getRegionData(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
      );

      // Verileri Firebase'e kaydet
      await _saveRegionData(regionData);

      return regionData;
    } catch (e) {
      print('❌ Bölge veri senkronizasyon hatası: $e');
      return IBBRegionData.empty();
    }
  }

  /// Bölge verilerini Firebase'e kaydet
  static Future<void> _saveRegionData(IBBRegionData regionData) async {
    try {
      final docRef = _db.collection('ibb_region_data').doc();
      await docRef.set({
        'latitude': regionData.latitude,
        'longitude': regionData.longitude,
        'radius_km': regionData.radiusKm,
        'traffic_intensity_score': regionData.trafficIntensityScore,
        'air_quality_score': regionData.airQualityScore,
        'event_intensity_score': regionData.eventIntensityScore,
        'bus_count': regionData.busData.length,
        'metro_station_count': regionData.metroData.length,
        'camera_count': regionData.cameraData.length,
        'air_quality_station_count': regionData.airQualityData.length,
        'event_count': regionData.eventData.length,
        'road_condition_count': regionData.roadData.length,
        'timestamp': FieldValue.serverTimestamp(),
        'source': 'ibb',
      });
    } catch (e) {
      print('❌ Bölge veri kaydetme hatası: $e');
    }
  }

  /// İBB veri istatistiklerini al
  static Future<Map<String, dynamic>> getDataStatistics() async {
    try {
      final collections = [
        'ibb_traffic_data',
        'ibb_air_quality_data',
        'ibb_event_data',
        'ibb_road_condition_data',
        'ibb_public_transport_data',
        'ibb_region_data',
      ];

      final stats = <String, dynamic>{};

      for (final collection in collections) {
        try {
          final snapshot = await _db
              .collection(collection)
              .orderBy('timestamp', descending: true)
              .limit(1)
              .get();

          if (snapshot.docs.isNotEmpty) {
            final lastUpdate = snapshot.docs.first.data()['timestamp'];
            stats[collection] = {'last_update': lastUpdate, 'has_data': true};
          } else {
            stats[collection] = {'last_update': null, 'has_data': false};
          }
        } catch (e) {
          stats[collection] = {'error': e.toString(), 'has_data': false};
        }
      }

      return stats;
    } catch (e) {
      print('❌ İstatistik alma hatası: $e');
      return {'error': e.toString()};
    }
  }
}
