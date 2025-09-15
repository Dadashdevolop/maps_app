import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/bee_algorithm_service.dart';
import '../models/bee_route_model.dart';
import '../services/real_time_data_collection_service.dart';

/// Arı algoritması durumu
class BeeAlgorithmState {
  final List<BeeRoute> optimizedRoutes;
  final bool isLoading;
  final String? error;
  final Map<String, dynamic> userPreferences;
  final ModelPerformanceMetrics? performanceMetrics;
  final bool isDataCollectionActive;

  BeeAlgorithmState({
    this.optimizedRoutes = const [],
    this.isLoading = false,
    this.error,
    this.userPreferences = const {},
    this.performanceMetrics,
    this.isDataCollectionActive = false,
  });

  BeeAlgorithmState copyWith({
    List<BeeRoute>? optimizedRoutes,
    bool? isLoading,
    String? error,
    Map<String, dynamic>? userPreferences,
    ModelPerformanceMetrics? performanceMetrics,
    bool? isDataCollectionActive,
  }) {
    return BeeAlgorithmState(
      optimizedRoutes: optimizedRoutes ?? this.optimizedRoutes,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      userPreferences: userPreferences ?? this.userPreferences,
      performanceMetrics: performanceMetrics ?? this.performanceMetrics,
      isDataCollectionActive:
          isDataCollectionActive ?? this.isDataCollectionActive,
    );
  }
}

/// Arı algoritması kontrolcüsü
class BeeAlgorithmController extends StateNotifier<BeeAlgorithmState> {
  BeeAlgorithmController() : super(BeeAlgorithmState());

  /// Rota optimizasyonu başlat
  Future<void> optimizeRoute({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
    required String mode,
    Map<String, dynamic>? preferences,
  }) async {
    state = state.copyWith(isLoading: true, error: null);

    try {
      // Kullanıcı tercihlerini güncelle
      final userPrefs = Map<String, dynamic>.from(state.userPreferences);
      if (preferences != null) {
        userPrefs.addAll(preferences);
      }

      // Arı algoritması ile rota optimizasyonu
      final routes = await BeeAlgorithmService.optimizeRoute(
        startLat: startLat,
        startLng: startLng,
        endLat: endLat,
        endLng: endLng,
        mode: mode,
        userPreferences: userPrefs,
      );

      state = state.copyWith(
        optimizedRoutes: routes,
        isLoading: false,
        userPreferences: userPrefs,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Rota optimizasyonu hatası: ${e.toString()}',
      );
    }
  }

  /// Kullanıcı tercihlerini güncelle
  void updateUserPreferences(Map<String, dynamic> preferences) {
    final updatedPrefs = Map<String, dynamic>.from(state.userPreferences);
    updatedPrefs.addAll(preferences);

    state = state.copyWith(userPreferences: updatedPrefs);
  }

  /// Kullanıcı geri bildirimi kaydet
  Future<void> saveUserFeedback({
    required String routeId,
    required double satisfaction,
    required String feedback,
    Map<String, dynamic>? context,
  }) async {
    try {
      await BeeAlgorithmService.saveUserFeedback(
        routeId: routeId,
        satisfaction: satisfaction,
        feedback: feedback,
        context: context ?? {},
      );

      // Gerçek zamanlı veri toplama servisine de kaydet
      await RealTimeDataCollectionService.saveUserFeedback(
        routeId: routeId,
        satisfaction: satisfaction,
        feedback: feedback,
        context: context ?? {},
      );
    } catch (e) {
      print('Geri bildirim kaydetme hatası: $e');
    }
  }

  /// Veri toplamayı başlat
  Future<void> startDataCollection({
    required String sessionId,
    required String routeId,
    Map<String, dynamic>? routeContext,
  }) async {
    try {
      await RealTimeDataCollectionService.startDataCollection(
        sessionId: sessionId,
        routeId: routeId,
        routeContext: routeContext ?? {},
      );

      state = state.copyWith(isDataCollectionActive: true);
    } catch (e) {
      print('Veri toplama başlatma hatası: $e');
    }
  }

  /// Veri toplamayı durdur
  Future<void> stopDataCollection() async {
    try {
      await RealTimeDataCollectionService.stopDataCollection();
      state = state.copyWith(isDataCollectionActive: false);
    } catch (e) {
      print('Veri toplama durdurma hatası: $e');
    }
  }

  /// Model performansını güncelle
  Future<void> updateModelPerformance() async {
    try {
      final metrics = await BeeAlgorithmService.analyzeModelPerformance();

      if (metrics['status'] == 'success') {
        final performanceMetrics = ModelPerformanceMetrics.fromMap(metrics);
        state = state.copyWith(performanceMetrics: performanceMetrics);
      }
    } catch (e) {
      print('Model performansı güncelleme hatası: $e');
    }
  }

  /// Hata durumunu temizle
  void clearError() {
    state = state.copyWith(error: null);
  }

  /// Rotaları temizle
  void clearRoutes() {
    state = state.copyWith(optimizedRoutes: []);
  }
}

/// Arı algoritması provider'ı
final beeAlgorithmProvider =
    StateNotifierProvider<BeeAlgorithmController, BeeAlgorithmState>(
      (ref) => BeeAlgorithmController(),
    );

/// Optimize edilmiş rotalar provider'ı
final optimizedRoutesProvider = Provider<List<BeeRoute>>((ref) {
  return ref.watch(beeAlgorithmProvider).optimizedRoutes;
});

/// Model performansı provider'ı
final modelPerformanceProvider = Provider<ModelPerformanceMetrics?>((ref) {
  return ref.watch(beeAlgorithmProvider).performanceMetrics;
});

/// Veri toplama durumu provider'ı
final dataCollectionStatusProvider = Provider<bool>((ref) {
  return ref.watch(beeAlgorithmProvider).isDataCollectionActive;
});

/// Kullanıcı tercihleri provider'ı
final userPreferencesProvider = Provider<Map<String, dynamic>>((ref) {
  return ref.watch(beeAlgorithmProvider).userPreferences;
});
