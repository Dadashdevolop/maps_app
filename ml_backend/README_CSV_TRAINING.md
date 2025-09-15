# CSV Verilerinden Arı Algoritması Eğitimi

Bu kılavuz, CSV dosyalarından veri okuyup arı algoritmasını eğitmek için gerekli adımları açıklar.

## 📁 Gerekli Dosyalar

### 1. **routes.csv** (Zorunlu)
Rota geçmişi verileri:
```csv
start_lat,start_lng,end_lat,end_lng,distance_km,duration_minutes,actual_duration_minutes,travel_mode,timestamp,user_id,route_rating
41.0082,28.9784,41.0055,28.9769,2.5,15.0,18.0,driving,2024-01-15 14:30:00,user_1,4.5
```

### 2. **traffic.csv** (Opsiyonel)
Trafik durumu verileri:
```csv
latitude,longitude,traffic_level,speed_kmh,congestion_delay_minutes,road_type,weather_condition,timestamp
41.0075,28.9780,heavy,25.0,5.0,highway,rainy,2024-01-15 14:30:00
```

### 3. **user_behavior.csv** (Opsiyonel)
Kullanıcı davranış verileri:
```csv
user_id,preferred_routes,avoid_tolls,avoid_highways,departure_time,day_of_week,route_switches,satisfaction_score
user_1,fastest,true,false,08:00,1,2,4.2
```

### 4. **traffic_reports.csv** (Opsiyonel)
Trafik rapor verileri:
```csv
latitude,longitude,report_type,severity,timestamp,reliability_score,upvotes,downvotes,impact_duration_hours
41.0075,28.9780,accident,high,2024-01-15 14:25:00,0.85,12,2,2.5
```

### 5. **ibb_data.csv** (Opsiyonel)
İBB açık verileri:
```csv
region,data_type,timestamp,traffic_density,air_quality_index,public_transport_delays,road_conditions,weather_temperature,weather_humidity,weather_precipitation
Kadıköy,traffic,2024-01-15 14:30:00,0.75,45,3,wet,15,70,0.2
```

## 🚀 Hızlı Başlangıç

### 1. Örnek Veri Oluştur
```bash
cd ml_backend
python create_sample_data.py
```

### 2. Eğitimi Başlat
```bash
python train_from_csv.py
```

## 📊 Veri Formatları

### Rota Verileri (routes.csv)
| Sütun | Tip | Açıklama |
|-------|-----|----------|
| start_lat | float | Başlangıç enlemi |
| start_lng | float | Başlangıç boylamı |
| end_lat | float | Bitiş enlemi |
| end_lng | float | Bitiş boylamı |
| distance_km | float | Mesafe (km) |
| duration_minutes | float | Öngörülen süre (dakika) |
| actual_duration_minutes | float | Gerçek süre (dakika) |
| travel_mode | string | Seyahat modu (driving/walking/transit) |
| timestamp | datetime | Zaman damgası |
| user_id | string | Kullanıcı ID |
| route_rating | float | Rota puanı (1-5) |

### Trafik Verileri (traffic.csv)
| Sütun | Tip | Açıklama |
|-------|-----|----------|
| latitude | float | Enlem |
| longitude | float | Boylam |
| traffic_level | string | Trafik seviyesi (light/moderate/heavy/severe) |
| speed_kmh | float | Hız (km/h) |
| congestion_delay_minutes | float | Tıkanıklık gecikmesi (dakika) |
| road_type | string | Yol tipi (highway/arterial/local) |
| weather_condition | string | Hava durumu |
| timestamp | datetime | Zaman damgası |

## 🔧 Özelleştirme

### Kendi Verilerinizi Kullanma
1. CSV dosyalarınızı `data/` klasörüne koyun
2. Sütun isimlerini yukarıdaki formatlara uygun hale getirin
3. `train_from_csv.py` dosyasını çalıştırın

### Veri Temizleme
```python
# csv_data_loader.py dosyasında _clean_* metodlarını düzenleyin
def _clean_route_data(self, df: pd.DataFrame) -> pd.DataFrame:
    # Kendi temizleme kurallarınızı ekleyin
    pass
```

### Özellik Mühendisliği
```python
# csv_data_loader.py dosyasında _extract_route_features metodunu düzenleyin
def _extract_route_features(self, route, ...):
    # Yeni özellikler ekleyin
    features['custom_feature'] = calculate_custom_feature(route)
    return features
```

## 📈 Model Performansı

### Eğitim Sonrası Dosyalar
- `latest_model.joblib` - Eğitilmiş model
- `latest_params.json` - Arı algoritması parametreleri
- `latest_features.json` - Özellik isimleri
- `training_report_*.txt` - Eğitim raporu

### Performans Metrikleri
- **Verimlilik Oranı**: Gerçek süre / Öngörülen süre
- **Model Skoru**: R² değeri
- **Trafik Kaçınma**: Ağır trafikli yollardan kaçınma oranı

## 🐛 Sorun Giderme

### Yaygın Hatalar

#### 1. "Rota verileri yüklenemedi!"
```bash
# routes.csv dosyasının varlığını kontrol edin
ls -la data/routes.csv
```

#### 2. "Eksik sütunlar" uyarısı
```python
# Gerekli sütunları kontrol edin
required_columns = ['start_lat', 'start_lng', 'end_lat', 'end_lng', ...]
```

#### 3. "Veri kaydedilirken hata"
```bash
# data/ klasörü yazma izinlerini kontrol edin
chmod 755 data/
```

### Log Dosyaları
```bash
# Detaylı log için
python train_from_csv.py 2>&1 | tee training.log
```

## 📚 Gelişmiş Kullanım

### Çoklu Veri Seti Eğitimi
```python
# Farklı veri setleriyle eğitim
trainer = CSVBeeAlgorithmTrainer("data")
trainer.train_from_csv_files(
    routes_file="data/routes_2024.csv",
    traffic_file="data/traffic_2024.csv",
    # ... diğer dosyalar
)
```

### Model Karşılaştırması
```python
# Farklı modelleri karşılaştır
from train_bee_algorithm import MLModelTrainer
trainer = MLModelTrainer()

# Random Forest
rf_model = trainer.train_random_forest(X, y)

# XGBoost
xgb_model = trainer.train_xgboost(X, y)

# Performansları karşılaştır
```

## 🎯 Sonraki Adımlar

1. **Model Değerlendirme**: Test verisiyle model performansını ölçün
2. **Hiperparametre Optimizasyonu**: Optuna ile parametreleri optimize edin
3. **A/B Testing**: Farklı modelleri gerçek kullanıcılarla test edin
4. **Sürekli Öğrenme**: Yeni verilerle modeli güncelleyin

## 📞 Destek

Sorularınız için:
- GitHub Issues
- E-posta: support@mapsapp.com
- Dokümantasyon: [docs.mapsapp.com](https://docs.mapsapp.com)
