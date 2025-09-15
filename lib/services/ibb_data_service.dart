import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;

/// İstanbul Büyükşehir Belediyesi Veri Servisi
///
/// Bu servis, İBB'nin açık veri platformundan gerçek zamanlı verileri
/// çekerek makine öğrenmesi modelini eğitmek için kullanır.
class IBBDataService {
  // İBB API Endpoints
  static const String _baseUrl = 'https://api.ibb.gov.tr';
  static const String _dataUrl = 'https://data.ibb.gov.tr';

  // API Keys (İBB'den alınacak)
  static const String _apiKey = 'YOUR_IBB_API_KEY';
  static const String _dataApiKey = 'YOUR_IBB_DATA_API_KEY';

  /// İETT Otobüs Verilerini Al
  static Future<List<IBBBusData>> getIETTData() async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/iett/otobus/konum'),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final buses = (data['data'] as List?) ?? [];

        return buses.map((bus) => IBBBusData.fromJson(bus)).toList();
      }
    } catch (e) {
      print('İETT veri hatası: $e');
    }
    return [];
  }

  /// Metro Verilerini Al
  static Future<List<IBBMetroData>> getMetroData() async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/metro/istasyon/durum'),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final stations = (data['data'] as List?) ?? [];

        return stations
            .map((station) => IBBMetroData.fromJson(station))
            .toList();
      }
    } catch (e) {
      print('Metro veri hatası: $e');
    }
    return [];
  }

  /// Trafik Kamera Verilerini Al
  static Future<List<IBBTrafficCameraData>> getTrafficCameraData() async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/trafik/kamera/durum'),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final cameras = (data['data'] as List?) ?? [];

        return cameras
            .map((camera) => IBBTrafficCameraData.fromJson(camera))
            .toList();
      }
    } catch (e) {
      print('Trafik kamera veri hatası: $e');
    }
    return [];
  }

  /// Hava Kalitesi Verilerini Al
  static Future<List<IBBAirQualityData>> getAirQualityData() async {
    try {
      final response = await http.get(
        Uri.parse('$_dataUrl/hava-kalitesi/son-olcumler'),
        headers: {
          'Authorization': 'Bearer $_dataApiKey',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final stations = (data['data'] as List?) ?? [];

        return stations
            .map((station) => IBBAirQualityData.fromJson(station))
            .toList();
      }
    } catch (e) {
      print('Hava kalitesi veri hatası: $e');
    }
    return [];
  }

  /// Etkinlik Verilerini Al
  static Future<List<IBBEventData>> getEventData() async {
    try {
      final response = await http.get(
        Uri.parse('$_dataUrl/etkinlikler/aktif'),
        headers: {
          'Authorization': 'Bearer $_dataApiKey',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final events = (data['data'] as List?) ?? [];

        return events.map((event) => IBBEventData.fromJson(event)).toList();
      }
    } catch (e) {
      print('Etkinlik veri hatası: $e');
    }
    return [];
  }

  /// Yol Durumu Verilerini Al
  static Future<List<IBBRoadConditionData>> getRoadConditionData() async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/yol/durum'),
        headers: {
          'Authorization': 'Bearer $_apiKey',
          'Content-Type': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final roads = (data['data'] as List?) ?? [];

        return roads
            .map((road) => IBBRoadConditionData.fromJson(road))
            .toList();
      }
    } catch (e) {
      print('Yol durumu veri hatası: $e');
    }
    return [];
  }

  /// Belirli bir bölge için tüm İBB verilerini al
  static Future<IBBRegionData> getRegionData({
    required double latitude,
    required double longitude,
    required double radiusKm,
  }) async {
    try {
      // Paralel olarak tüm verileri al
      final futures = await Future.wait([
        getIETTData(),
        getMetroData(),
        getTrafficCameraData(),
        getAirQualityData(),
        getEventData(),
        getRoadConditionData(),
      ]);

      final busData = futures[0] as List<IBBBusData>;
      final metroData = futures[1] as List<IBBMetroData>;
      final cameraData = futures[2] as List<IBBTrafficCameraData>;
      final airQualityData = futures[3] as List<IBBAirQualityData>;
      final eventData = futures[4] as List<IBBEventData>;
      final roadData = futures[5] as List<IBBRoadConditionData>;

      // Bölgeye yakın verileri filtrele
      final nearbyBuses = _filterByDistance(
        busData,
        latitude,
        longitude,
        radiusKm,
      );
      final nearbyMetroStations = _filterByDistance(
        metroData,
        latitude,
        longitude,
        radiusKm,
      );
      final nearbyCameras = _filterByDistance(
        cameraData,
        latitude,
        longitude,
        radiusKm,
      );
      final nearbyAirQuality = _filterByDistance(
        airQualityData,
        latitude,
        longitude,
        radiusKm,
      );
      final nearbyEvents = _filterByDistance(
        eventData,
        latitude,
        longitude,
        radiusKm,
      );
      final nearbyRoads = _filterByDistance(
        roadData,
        latitude,
        longitude,
        radiusKm,
      );

      return IBBRegionData(
        latitude: latitude,
        longitude: longitude,
        radiusKm: radiusKm,
        timestamp: DateTime.now(),
        busData: nearbyBuses,
        metroData: nearbyMetroStations,
        cameraData: nearbyCameras,
        airQualityData: nearbyAirQuality,
        eventData: nearbyEvents,
        roadData: nearbyRoads,
      );
    } catch (e) {
      print('Bölge veri hatası: $e');
      return IBBRegionData.empty();
    }
  }

  /// Mesafeye göre veri filtrele
  static List<T> _filterByDistance<T>(
    List<T> data,
    double centerLat,
    double centerLng,
    double radiusKm,
  ) {
    return data.where((item) {
      double? lat, lng;

      if (item is IBBBusData) {
        lat = item.latitude;
        lng = item.longitude;
      } else if (item is IBBMetroData) {
        lat = item.latitude;
        lng = item.longitude;
      } else if (item is IBBTrafficCameraData) {
        lat = item.latitude;
        lng = item.longitude;
      } else if (item is IBBAirQualityData) {
        lat = item.latitude;
        lng = item.longitude;
      } else if (item is IBBEventData) {
        lat = item.latitude;
        lng = item.longitude;
      } else if (item is IBBRoadConditionData) {
        lat = item.latitude;
        lng = item.longitude;
      }

      if (lat == null || lng == null) return false;

      final distance = _calculateDistance(centerLat, centerLng, lat, lng);
      return distance <= radiusKm;
    }).toList();
  }

  /// İki nokta arası mesafe hesapla (km)
  static double _calculateDistance(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const double earthRadius = 6371.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLng = _deg2rad(lng2 - lng1);
    final a =
        (dLat / 2) * (dLat / 2) +
        (lat1 * 3.14159 / 180) *
            (lat2 * 3.14159 / 180) *
            (dLng / 2) *
            (dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  static double _deg2rad(double deg) => deg * (3.14159 / 180.0);
}

/// İETT Otobüs Veri Modeli
class IBBBusData {
  final String id;
  final String plate;
  final String route;
  final double latitude;
  final double longitude;
  final double speed;
  final String direction;
  final DateTime timestamp;
  final int delay; // gecikme süresi (dakika)

  IBBBusData({
    required this.id,
    required this.plate,
    required this.route,
    required this.latitude,
    required this.longitude,
    required this.speed,
    required this.direction,
    required this.timestamp,
    required this.delay,
  });

  factory IBBBusData.fromJson(Map<String, dynamic> json) {
    return IBBBusData(
      id: json['id'] ?? '',
      plate: json['plate'] ?? '',
      route: json['route'] ?? '',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      speed: (json['speed'] ?? 0.0).toDouble(),
      direction: json['direction'] ?? '',
      timestamp: DateTime.parse(
        json['timestamp'] ?? DateTime.now().toIso8601String(),
      ),
      delay: json['delay'] ?? 0,
    );
  }
}

/// Metro Veri Modeli
class IBBMetroData {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final int passengerCount;
  final String status; // 'normal', 'yoğun', 'kapalı'
  final int waitTime; // bekleme süresi (dakika)
  final DateTime timestamp;

  IBBMetroData({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.passengerCount,
    required this.status,
    required this.waitTime,
    required this.timestamp,
  });

  factory IBBMetroData.fromJson(Map<String, dynamic> json) {
    return IBBMetroData(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      passengerCount: json['passenger_count'] ?? 0,
      status: json['status'] ?? 'normal',
      waitTime: json['wait_time'] ?? 0,
      timestamp: DateTime.parse(
        json['timestamp'] ?? DateTime.now().toIso8601String(),
      ),
    );
  }
}

/// Trafik Kamera Veri Modeli
class IBBTrafficCameraData {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String status; // 'akıcı', 'yavaş', 'tıkalı'
  final int vehicleCount;
  final double averageSpeed;
  final DateTime timestamp;

  IBBTrafficCameraData({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.status,
    required this.vehicleCount,
    required this.averageSpeed,
    required this.timestamp,
  });

  factory IBBTrafficCameraData.fromJson(Map<String, dynamic> json) {
    return IBBTrafficCameraData(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      status: json['status'] ?? 'akıcı',
      vehicleCount: json['vehicle_count'] ?? 0,
      averageSpeed: (json['average_speed'] ?? 0.0).toDouble(),
      timestamp: DateTime.parse(
        json['timestamp'] ?? DateTime.now().toIso8601String(),
      ),
    );
  }
}

/// Hava Kalitesi Veri Modeli
class IBBAirQualityData {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double pm25;
  final double pm10;
  final double no2;
  final String quality; // 'iyi', 'orta', 'kötü', 'tehlikeli'
  final DateTime timestamp;

  IBBAirQualityData({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.pm25,
    required this.pm10,
    required this.no2,
    required this.quality,
    required this.timestamp,
  });

  factory IBBAirQualityData.fromJson(Map<String, dynamic> json) {
    return IBBAirQualityData(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      pm25: (json['pm25'] ?? 0.0).toDouble(),
      pm10: (json['pm10'] ?? 0.0).toDouble(),
      no2: (json['no2'] ?? 0.0).toDouble(),
      quality: json['quality'] ?? 'iyi',
      timestamp: DateTime.parse(
        json['timestamp'] ?? DateTime.now().toIso8601String(),
      ),
    );
  }
}

/// Etkinlik Veri Modeli
class IBBEventData {
  final String id;
  final String title;
  final double latitude;
  final double longitude;
  final DateTime startDate;
  final DateTime endDate;
  final String type; // 'konser', 'festival', 'spor', 'kültürel'
  final int expectedAttendance;
  final String status; // 'aktif', 'tamamlandı', 'iptal'

  IBBEventData({
    required this.id,
    required this.title,
    required this.latitude,
    required this.longitude,
    required this.startDate,
    required this.endDate,
    required this.type,
    required this.expectedAttendance,
    required this.status,
  });

  factory IBBEventData.fromJson(Map<String, dynamic> json) {
    return IBBEventData(
      id: json['id'] ?? '',
      title: json['title'] ?? '',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      startDate: DateTime.parse(
        json['start_date'] ?? DateTime.now().toIso8601String(),
      ),
      endDate: DateTime.parse(
        json['end_date'] ?? DateTime.now().toIso8601String(),
      ),
      type: json['type'] ?? 'kültürel',
      expectedAttendance: json['expected_attendance'] ?? 0,
      status: json['status'] ?? 'aktif',
    );
  }
}

/// Yol Durumu Veri Modeli
class IBBRoadConditionData {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String condition; // 'iyi', 'orta', 'kötü', 'kapalı'
  final String reason; // 'inşaat', 'kaza', 'etkinlik', 'bakım'
  final DateTime startTime;
  final DateTime? endTime;
  final int impactLevel; // 1-5 arası etki seviyesi

  IBBRoadConditionData({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.condition,
    required this.reason,
    required this.startTime,
    this.endTime,
    required this.impactLevel,
  });

  factory IBBRoadConditionData.fromJson(Map<String, dynamic> json) {
    return IBBRoadConditionData(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      latitude: (json['latitude'] ?? 0.0).toDouble(),
      longitude: (json['longitude'] ?? 0.0).toDouble(),
      condition: json['condition'] ?? 'iyi',
      reason: json['reason'] ?? '',
      startTime: DateTime.parse(
        json['start_time'] ?? DateTime.now().toIso8601String(),
      ),
      endTime: json['end_time'] != null
          ? DateTime.parse(json['end_time'])
          : null,
      impactLevel: json['impact_level'] ?? 1,
    );
  }
}

/// Bölge Veri Modeli
class IBBRegionData {
  final double latitude;
  final double longitude;
  final double radiusKm;
  final DateTime timestamp;
  final List<IBBBusData> busData;
  final List<IBBMetroData> metroData;
  final List<IBBTrafficCameraData> cameraData;
  final List<IBBAirQualityData> airQualityData;
  final List<IBBEventData> eventData;
  final List<IBBRoadConditionData> roadData;

  IBBRegionData({
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    required this.timestamp,
    required this.busData,
    required this.metroData,
    required this.cameraData,
    required this.airQualityData,
    required this.eventData,
    required this.roadData,
  });

  factory IBBRegionData.empty() {
    return IBBRegionData(
      latitude: 0.0,
      longitude: 0.0,
      radiusKm: 0.0,
      timestamp: DateTime.now(),
      busData: [],
      metroData: [],
      cameraData: [],
      airQualityData: [],
      eventData: [],
      roadData: [],
    );
  }

  /// Trafik yoğunluk skoru hesapla (0-1 arası)
  double get trafficIntensityScore {
    if (cameraData.isEmpty) return 0.5;

    double totalScore = 0.0;
    for (final camera in cameraData) {
      switch (camera.status) {
        case 'akıcı':
          totalScore += 0.2;
          break;
        case 'yavaş':
          totalScore += 0.6;
          break;
        case 'tıkalı':
          totalScore += 1.0;
          break;
      }
    }
    return totalScore / cameraData.length;
  }

  /// Hava kalitesi skoru hesapla (0-1 arası)
  double get airQualityScore {
    if (airQualityData.isEmpty) return 0.5;

    double totalScore = 0.0;
    for (final station in airQualityData) {
      switch (station.quality) {
        case 'iyi':
          totalScore += 0.2;
          break;
        case 'orta':
          totalScore += 0.5;
          break;
        case 'kötü':
          totalScore += 0.8;
          break;
        case 'tehlikeli':
          totalScore += 1.0;
          break;
      }
    }
    return totalScore / airQualityData.length;
  }

  /// Etkinlik yoğunluğu skoru hesapla (0-1 arası)
  double get eventIntensityScore {
    if (eventData.isEmpty) return 0.0;

    final now = DateTime.now();
    final activeEvents = eventData
        .where(
          (event) =>
              event.status == 'aktif' &&
              event.startDate.isBefore(now) &&
              event.endDate.isAfter(now),
        )
        .toList();

    if (activeEvents.isEmpty) return 0.0;

    double totalImpact = 0.0;
    for (final event in activeEvents) {
      // Etkinlik türüne göre etki ağırlığı
      double weight = 1.0;
      switch (event.type) {
        case 'konser':
          weight = 1.5;
          break;
        case 'festival':
          weight = 2.0;
          break;
        case 'spor':
          weight = 1.2;
          break;
        case 'kültürel':
          weight = 0.8;
          break;
      }

      // Katılımcı sayısına göre etki
      double attendanceFactor = (event.expectedAttendance / 10000).clamp(
        0.0,
        1.0,
      );
      totalImpact += weight * attendanceFactor;
    }

    return (totalImpact / activeEvents.length).clamp(0.0, 1.0);
  }
}
