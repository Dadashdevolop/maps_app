"""
AI Rota Optimizasyon API Servisi
Flutter uygulamasından gelen istekleri işler ve eğitilmiş modeli kullanır
"""

from flask import Flask, request, jsonify
import joblib
import numpy as np
import pandas as pd
from datetime import datetime
import json
import logging
from pathlib import Path

# Logging ayarları
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = Flask(__name__)

# Model ve parametreler
model = None
feature_names = None
model_params = None

def load_model():
    """Eğitilmiş modeli yükle"""
    global model, feature_names, model_params
    
    try:
        # Model dosyalarını yükle
        model_path = Path("data/latest_ibb_model.joblib")
        params_path = Path("data/latest_ibb_params.json")
        features_path = Path("data/latest_ibb_features.json")
        
        if not model_path.exists():
            raise FileNotFoundError("Model dosyası bulunamadı")
        
        model = joblib.load(model_path)
        
        with open(params_path, 'r') as f:
            model_params = json.load(f)
        
        with open(features_path, 'r') as f:
            feature_names = json.load(f)
        
        logger.info("Model başarıyla yüklendi")
        logger.info(f"Model parametreleri: {model_params}")
        logger.info(f"Özellik sayısı: {len(feature_names)}")
        
    except Exception as e:
        logger.error(f"Model yükleme hatası: {e}")
        raise

def prepare_features(route_data):
    """Rota verilerini model için hazırla"""
    try:
        # Temel özellikler
        features = {
            'LATITUDE': route_data.get('start_lat', 0),
            'LONGITUDE': route_data.get('start_lng', 0),
            'AVERAGE_SPEED': route_data.get('avg_speed', 50),
            'NUMBER_OF_VEHICLES': route_data.get('vehicle_count', 100),
        }
        
        # Trafik verileri
        traffic_data = route_data.get('traffic_data', {})
        real_time = traffic_data.get('real_time', {})
        historical = traffic_data.get('historical', {})
        user_reports = traffic_data.get('user_reports', [])
        ibb_data = traffic_data.get('ibb', {})
        
        # Trafik yoğunluğu hesapla
        congestion_level = real_time.get('congestion_level', 'moderate')
        speed_factor = real_time.get('speed_factor', 0.8)
        
        features['TRAFFIC_DENSITY'] = _calculate_traffic_density(congestion_level, speed_factor)
        features['TRAFFIC_SCORE'] = _calculate_traffic_score(features, traffic_data)
        
        # Kategorik özellikler
        features.update(_get_traffic_level_features(congestion_level))
        features.update(_get_speed_category_features(features['AVERAGE_SPEED']))
        features.update(_get_region_features(route_data.get('start_lat', 0), route_data.get('start_lng', 0)))
        
        # Zaman özellikleri
        now = datetime.now()
        features['HOUR'] = now.hour
        features['DAY_OF_WEEK'] = now.weekday
        features['MONTH'] = now.month
        features['IS_WEEKEND'] = 1 if now.weekday() >= 5 else 0
        features['IS_RUSH_HOUR'] = 1 if now.hour in [7, 8, 9, 17, 18, 19] else 0
        
        # Hız istatistikleri
        features['SPEED_RANGE'] = route_data.get('max_speed', 80) - route_data.get('min_speed', 20)
        features['SPEED_CV'] = features['SPEED_RANGE'] / (features['AVERAGE_SPEED'] + 1e-6)
        
        # Araç yoğunluğu kategorileri
        vehicle_count = features['NUMBER_OF_VEHICLES']
        features['VEHICLE_DENSITY_LOW'] = 1 if vehicle_count < 50 else 0
        features['VEHICLE_DENSITY_MEDIUM'] = 1 if 50 <= vehicle_count < 150 else 0
        features['VEHICLE_DENSITY_HIGH'] = 1 if vehicle_count >= 150 else 0
        
        # Kullanıcı raporları etkisi
        features['REPORTS_COUNT'] = len(user_reports)
        features['AVG_RELIABILITY'] = np.mean([r.get('reliability_score', 0.5) for r in user_reports]) if user_reports else 0.5
        features['HIGH_SEVERITY_RATIO'] = np.mean([1 if r.get('severity') in ['high', 'critical'] else 0 for r in user_reports]) if user_reports else 0
        
        # İBB verileri
        features['AVG_TRAFFIC_DENSITY'] = ibb_data.get('traffic_density', 0.5)
        features['AVG_AIR_QUALITY'] = ibb_data.get('air_quality', 50)
        features['AVG_TRANSPORT_DELAYS'] = ibb_data.get('transport_delays', 0)
        features['WEATHER_IMPACT'] = ibb_data.get('weather_impact', 0)
        
        return features
        
    except Exception as e:
        logger.error(f"Özellik hazırlama hatası: {e}")
        return {}

def _calculate_traffic_density(congestion_level, speed_factor):
    """Trafik yoğunluğu hesapla"""
    density_map = {
        'light': 0.2,
        'moderate': 0.5,
        'heavy': 0.8,
        'severe': 1.0
    }
    return density_map.get(congestion_level, 0.5) * speed_factor

def _calculate_traffic_score(features, traffic_data):
    """Trafik skoru hesapla"""
    # Hız faktörü
    speed_factor = min(features['AVERAGE_SPEED'] / 100.0, 1.0)
    
    # Araç yoğunluğu faktörü
    vehicle_factor = 1.0 - min(features['NUMBER_OF_VEHICLES'] / 200.0, 1.0)
    
    # Hız değişkenliği faktörü
    variance_factor = 1.0 - min(features['SPEED_CV'], 1.0)
    
    # Zaman faktörü
    time_factor = 0.7 if features['IS_RUSH_HOUR'] else 1.0
    
    # Hafta sonu faktörü
    weekend_factor = 1.1 if features['IS_WEEKEND'] else 1.0
    
    # Toplam skor
    score = (speed_factor * 0.4 + 
            vehicle_factor * 0.3 + 
            variance_factor * 0.2 + 
            time_factor * 0.1) * weekend_factor
    
    return max(0, min(1, score))

def _get_traffic_level_features(congestion_level):
    """Trafik seviyesi özellikleri"""
    features = {}
    levels = ['light', 'moderate', 'heavy', 'severe']
    
    for level in levels:
        features[f'TRAFFIC_LEVEL_{level}'] = 1 if level == congestion_level else 0
    
    return features

def _get_speed_category_features(avg_speed):
    """Hız kategorisi özellikleri"""
    features = {}
    
    if avg_speed < 20:
        category = 'very_slow'
    elif avg_speed < 40:
        category = 'slow'
    elif avg_speed < 60:
        category = 'moderate'
    elif avg_speed < 80:
        category = 'fast'
    else:
        category = 'very_fast'
    
    categories = ['very_slow', 'slow', 'moderate', 'fast', 'very_fast']
    for cat in categories:
        features[f'SPEED_CATEGORY_{cat}'] = 1 if cat == category else 0
    
    return features

def _get_region_features(lat, lng):
    """Bölge özellikleri"""
    features = {}
    
    # İstanbul bölgeleri (basit yaklaşım)
    if 41.0 <= lat <= 41.1 and 28.9 <= lng <= 29.0:
        region = 'Kadıköy'
    elif 41.0 <= lat <= 41.1 and 29.0 <= lng <= 29.1:
        region = 'Beşiktaş'
    elif 41.0 <= lat <= 41.1 and 29.1 <= lng <= 29.2:
        region = 'Şişli'
    elif 41.0 <= lat <= 41.1 and 29.2 <= lng <= 29.3:
        region = 'Fatih'
    elif 41.0 <= lat <= 41.1 and 29.3 <= lng <= 29.4:
        region = 'Beyoğlu'
    elif 41.0 <= lat <= 41.1 and 29.4 <= lng <= 29.5:
        region = 'Üsküdar'
    else:
        region = 'Diğer'
    
    regions = ['Kadıköy', 'Beşiktaş', 'Şişli', 'Fatih', 'Beyoğlu', 'Üsküdar', 'Diğer']
    for reg in regions:
        features[f'REGION_{reg}'] = 1 if reg == region else 0
    
    return features

@app.route('/optimize_route', methods=['POST'])
def optimize_route():
    """Rota optimizasyonu endpoint'i"""
    try:
        data = request.get_json()
        
        if not data:
            return jsonify({'error': 'Geçersiz veri'}), 400
        
        # Özellikleri hazırla
        features = prepare_features(data)
        
        if not features:
            return jsonify({'error': 'Özellikler hazırlanamadı'}), 400
        
        # Model için veri hazırla
        feature_vector = []
        for feature_name in feature_names:
            if feature_name in features:
                feature_vector.append(features[feature_name])
            else:
                feature_vector.append(0.0)  # Eksik özellikler için varsayılan değer
        
        # Tahmin yap
        prediction = model.predict([feature_vector])[0]
        
        # Sonuç hazırla
        result = {
            'status': 'success',
            'prediction': float(prediction),
            'confidence': min(max(prediction, 0), 1),
            'optimization_type': _get_optimization_type(prediction),
            'recommendations': _get_recommendations(prediction, features),
            'features_used': len(feature_vector),
            'timestamp': datetime.now().isoformat(),
        }
        
        logger.info(f"Rota optimizasyonu tamamlandı: {result}")
        
        return jsonify(result)
        
    except Exception as e:
        logger.error(f"Rota optimizasyon hatası: {e}")
        return jsonify({'error': str(e)}), 500

def _get_optimization_type(prediction):
    """Optimizasyon türünü belirle"""
    if prediction > 0.8:
        return 'fastest'
    elif prediction > 0.6:
        return 'balanced'
    elif prediction > 0.4:
        return 'avoid_traffic'
    else:
        return 'alternative_routes'

def _get_recommendations(prediction, features):
    """Öneriler oluştur"""
    recommendations = []
    
    if prediction < 0.5:
        recommendations.append("Trafik yoğun, alternatif yolları deneyin")
        recommendations.append("Toplu taşıma kullanmayı düşünün")
    
    if features.get('IS_RUSH_HOUR', 0) == 1:
        recommendations.append("Yoğun saatlerde, 15-30 dakika erken çıkın")
    
    if features.get('REPORTS_COUNT', 0) > 5:
        recommendations.append("Bu bölgede çok sayıda trafik raporu var")
    
    if features.get('AVG_AIR_QUALITY', 50) > 100:
        recommendations.append("Hava kalitesi düşük, pencereyi kapatın")
    
    return recommendations

@app.route('/health', methods=['GET'])
def health_check():
    """Sağlık kontrolü"""
    return jsonify({
        'status': 'healthy',
        'model_loaded': model is not None,
        'feature_count': len(feature_names) if feature_names else 0,
        'timestamp': datetime.now().isoformat()
    })

@app.route('/model_info', methods=['GET'])
def model_info():
    """Model bilgileri"""
    return jsonify({
        'model_params': model_params,
        'feature_names': feature_names,
        'model_type': type(model).__name__ if model else None
    })

if __name__ == '__main__':
    # Modeli yükle
    load_model()
    
    # API'yi başlat
    app.run(host='0.0.0.0', port=5000, debug=True)
