# 🐝 Arı Algoritması ile Makine Öğrenmesi Entegrasyonu

Bu dokümantasyon, Maps App uygulamasına entegre edilen Arı Algoritması (Artificial Bee Colony) ile makine öğrenmesi sistemini açıklar.

## 📋 Genel Bakış

Uygulama, kullanıcı geri bildirimlerini ve gerçek zamanlı trafik verilerini kullanarak en optimal rotaları bulmak için Arı Algoritması kullanır. Bu sistem, kullanıcı tercihlerini öğrenerek sürekli kendini geliştirir.

## 🏗️ Sistem Mimarisi

### 1. Veri Toplama Katmanı
- **Gerçek Zamanlı Konum Verisi**: Kullanıcının navigasyon sırasındaki konumu
- **Trafik Verisi**: Anlık trafik durumu ve hız bilgileri
- **Kullanıcı Davranış Verisi**: Hızlanma, yavaşlama, rota sapması
- **Geri Bildirim Verisi**: Kullanıcı memnuniyet skorları

### 2. Makine Öğrenmesi Katmanı
- **Arı Algoritması**: Rota optimizasyonu için ana algoritma
- **Random Forest**: Kullanıcı tercih tahmini
- **Veri Ön İşleme**: Özellik çıkarma ve normalizasyon

### 3. Firebase Veritabanı
- **Koleksiyonlar**:
  - `user_route_history`: Kullanıcı rota geçmişi
  - `user_feedback`: Kullanıcı geri bildirimleri
  - `real_time_positions`: Gerçek zamanlı konum verileri
  - `real_time_traffic`: Trafik verileri
  - `real_time_behavior`: Kullanıcı davranış verileri
  - `bee_optimization_results`: Algoritma sonuçları
  - `model_performance`: Model performans metrikleri

## 🔧 Kurulum ve Yapılandırma

### 1. Flutter Bağımlılıkları
```yaml
dependencies:
  flutter_riverpod: ^2.4.9
  cloud_firestore: ^4.13.6
  firebase_auth: ^4.15.3
  geolocator: ^10.1.0
  collection: ^1.18.0
  intl: ^0.19.0
```

### 2. Python ML Backend
```bash
cd ml_backend
pip install -r requirements.txt
```

### 3. Firebase Yapılandırması
- Firebase projesi oluşturun
- Firestore veritabanını etkinleştirin
- Authentication'ı yapılandırın
- `firebase_options.dart` dosyasını güncelleyin

## 🚀 Kullanım

### 1. Arı Algoritması ile Rota Hesaplama
```dart
final beeController = ref.read(beeAlgorithmProvider.notifier);
await beeController.optimizeRoute(
  startLat: 39.92077,
  startLng: 32.85411,
  endLat: 39.9334,
  endLng: 32.8597,
  mode: 'driving',
  preferences: {
    'prefer_fastest': true,
    'avoid_tolls': true,
  },
);
```

### 2. Veri Toplama Başlatma
```dart
await beeController.startDataCollection(
  sessionId: 'session_123',
  routeId: 'route_456',
  routeContext: {
    'algorithm': 'bee_colony',
    'mode': 'driving',
  },
);
```

### 3. Kullanıcı Geri Bildirimi
```dart
await beeController.saveUserFeedback(
  routeId: 'route_456',
  satisfaction: 0.8, // 0-1 arası
  feedback: 'Çok iyi rota!',
  context: {'session_id': 'session_123'},
);
```

## 🤖 ML Model Eğitimi

### 1. Veri Hazırlama
```bash
cd ml_backend
python train_bee_algorithm.py
```

### 2. Model Performansı İzleme
```dart
final metrics = await BeeAlgorithmService.analyzeModelPerformance();
print('Ortalama Memnuniyet: ${metrics['average_satisfaction']}');
```

## 📊 Veri Yapıları

### BeeRoute Modeli
```dart
class BeeRoute {
  final String id;
  final double distance;        // metre
  final double duration;        // saniye
  final double fitness;         // algoritma fitness değeri
  final String algorithm;       // kullanılan algoritma
  final double confidence;      // güven skoru (0-1)
  final Map<String, dynamic>? metadata;
}
```

### Kullanıcı Geri Bildirimi
```dart
class UserFeedback {
  final String id;
  final String userId;
  final String routeId;
  final double satisfaction;    // 0-1 arası
  final String feedback;
  final Map<String, dynamic> context;
  final DateTime timestamp;
}
```

## 🔄 Algoritma Parametreleri

### Arı Algoritması Ayarları
```dart
static const int _colonySize = 50;           // Toplam arı sayısı
static const int _employedBees = 25;         // İstihdam edilen arı sayısı
static const int _onlookerBees = 20;         // Gözlemci arı sayısı
static const int _maxIterations = 100;       // Maksimum iterasyon sayısı
static const double _abandonmentLimit = 0.6; // Terk etme limiti
```

### Fitness Fonksiyonu Ağırlıkları
- **Mesafe**: %30
- **Süre**: %40
- **Kullanıcı Tercihi**: %20
- **Trafik**: %10

## 📈 Performans Metrikleri

### Model Değerlendirme
- **Ortalama Memnuniyet**: Kullanıcı geri bildirimlerinin ortalaması
- **Pozitif Geri Bildirim Oranı**: %70+ memnuniyet oranı
- **Doğruluk**: Tahmin edilen vs gerçek memnuniyet
- **R² Skoru**: Model açıklama gücü

### Veri Kalitesi
- **Minimum Veri**: 100+ rota geçmişi
- **Güncelleme Sıklığı**: Her 2 dakikada bir
- **Veri Saklama**: 30 gün

## 🛠️ Geliştirme Notları

### 1. Hata Yönetimi
- Tüm API çağrıları try-catch ile sarılmış
- Firebase bağlantı hatalarında fallback mekanizması
- Kullanıcı dostu hata mesajları

### 2. Performans Optimizasyonu
- Veri toplama periyodik olarak yapılır
- Cache mekanizması ile API çağrıları azaltılır
- Asenkron işlemler UI'yi bloklamaz

### 3. Güvenlik
- Kullanıcı verileri şifrelenir
- Firebase güvenlik kuralları aktif
- Kişisel veri koruma uyumlu

## 🔮 Gelecek Geliştirmeler

### 1. Gelişmiş Algoritmalar
- Deep Learning modelleri
- Ensemble yöntemleri
- Online öğrenme

### 2. Daha Fazla Veri Kaynağı
- Hava durumu verisi
- Etkinlik verileri
- Sosyal medya sinyalleri

### 3. Kişiselleştirme
- Kullanıcı profilleri
- Öğrenme geçmişi
- Tercih analizi

## 📞 Destek

Herhangi bir sorun veya öneri için:
- GitHub Issues kullanın
- Dokümantasyonu güncelleyin
- Test senaryoları ekleyin

## 📄 Lisans

Bu proje MIT lisansı altında lisanslanmıştır.
