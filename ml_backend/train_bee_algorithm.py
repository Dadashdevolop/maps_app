#!/usr/bin/env python3
"""
Arı Algoritması ile Rota Optimizasyonu - ML Model Eğitimi
Bu script Firebase'den veri çekerek makine öğrenmesi modelini eğitir.
"""

import json
import numpy as np
import pandas as pd
from datetime import datetime, timedelta
from typing import Dict, List, Tuple, Optional
import firebase_admin
from firebase_admin import credentials, firestore
from sklearn.preprocessing import StandardScaler, LabelEncoder
from sklearn.model_selection import train_test_split
from sklearn.ensemble import RandomForestRegressor
from sklearn.metrics import mean_squared_error, r2_score
import joblib
import os

class BeeAlgorithmTrainer:
    def __init__(self, firebase_credentials_path: str):
        """Arı algoritması eğitici sınıfını başlat"""
        self.db = self._initialize_firebase(firebase_credentials_path)
        self.scaler = StandardScaler()
        self.label_encoder = LabelEncoder()
        self.model = None
        
    def _initialize_firebase(self, credentials_path: str):
        """Firebase bağlantısını başlat"""
        try:
            if not firebase_admin._apps:
                cred = credentials.Certificate(credentials_path)
                firebase_admin.initialize_app(cred)
            return firestore.client()
        except Exception as e:
            print(f"Firebase bağlantı hatası: {e}")
            return None
    
    def collect_training_data(self, days_back: int = 30) -> pd.DataFrame:
        """Eğitim verilerini Firebase'den topla"""
        print("📊 Eğitim verileri toplanıyor...")
        
        # Son N günün verilerini al
        end_date = datetime.now()
        start_date = end_date - timedelta(days=days_back)
        
        training_data = []
        
        # İBB verilerini de topla
        try:
            ibb_data = self._collect_ibb_data(start_date, end_date)
            training_data.extend(ibb_data)
            print(f"✅ {len(ibb_data)} İBB veri kaydı toplandı")
        except Exception as e:
            print(f"⚠️ İBB veri toplama hatası: {e}")
        
        try:
            # Kullanıcı rota geçmişi
            route_history = self.db.collection('user_route_history')\
                .where('timestamp', '>=', start_date)\
                .where('timestamp', '<=', end_date)\
                .stream()
            
            for doc in route_history:
                data = doc.to_dict()
                training_data.append({
                    'type': 'route_history',
                    'user_id': data.get('userId'),
                    'satisfaction': data.get('userSatisfaction', 0.0),
                    'route_data': data.get('routeData', {}),
                    'timestamp': data.get('timestamp'),
                    'selected_route_id': data.get('selectedRouteId'),
                })
            
            # Kullanıcı geri bildirimleri
            feedback = self.db.collection('user_feedback')\
                .where('timestamp', '>=', start_date)\
                .where('timestamp', '<=', end_date)\
                .stream()
            
            for doc in feedback:
                data = doc.to_dict()
                training_data.append({
                    'type': 'feedback',
                    'user_id': data.get('userId'),
                    'satisfaction': data.get('satisfaction', 0.0),
                    'route_id': data.get('routeId'),
                    'feedback_text': data.get('feedback', ''),
                    'context': data.get('context', {}),
                    'timestamp': data.get('timestamp'),
                })
            
            # Gerçek zamanlı konum verileri
            positions = self.db.collection('real_time_positions')\
                .where('timestamp', '>=', start_date)\
                .where('timestamp', '<=', end_date)\
                .stream()
            
            for doc in positions:
                data = doc.to_dict()
                positions_list = data.get('positions', [])
                for pos in positions_list:
                    training_data.append({
                        'type': 'position',
                        'user_id': data.get('userId'),
                        'latitude': pos.get('latitude', 0.0),
                        'longitude': pos.get('longitude', 0.0),
                        'speed': pos.get('speed', 0.0),
                        'accuracy': pos.get('accuracy', 0.0),
                        'timestamp': pos.get('timestamp'),
                    })
            
            # Trafik verileri
            traffic = self.db.collection('real_time_traffic')\
                .where('timestamp', '>=', start_date)\
                .where('timestamp', '<=', end_date)\
                .stream()
            
            for doc in traffic:
                data = doc.to_dict()
                traffic_list = data.get('trafficData', [])
                for traffic_item in traffic_list:
                    training_data.append({
                        'type': 'traffic',
                        'user_id': data.get('userId'),
                        'latitude': traffic_item.get('latitude', 0.0),
                        'longitude': traffic_item.get('longitude', 0.0),
                        'current_speed': traffic_item.get('currentSpeed', 0.0),
                        'free_flow_speed': traffic_item.get('freeFlowSpeed', 0.0),
                        'congestion_level': traffic_item.get('congestionLevel', 0.0),
                        'road_type': traffic_item.get('roadType', ''),
                        'timestamp': traffic_item.get('timestamp'),
                    })
            
            print(f"✅ {len(training_data)} veri kaydı toplandı")
            return pd.DataFrame(training_data)
            
        except Exception as e:
            print(f"❌ Veri toplama hatası: {e}")
            return pd.DataFrame()
    
    def _collect_ibb_data(self, start_date: datetime, end_date: datetime) -> List[Dict]:
        """İBB verilerini topla"""
        ibb_data = []
        
        try:
            # İBB veri koleksiyonları
            ibb_collections = [
                'ibb_traffic_data',
                'ibb_air_quality_data', 
                'ibb_event_data',
                'ibb_road_condition_data',
                'ibb_public_transport_data'
            ]
            
            for collection_name in ibb_collections:
                try:
                    snapshot = self.db.collection(collection_name)\
                        .where('timestamp', '>=', start_date)\
                        .where('timestamp', '<=', end_date)\
                        .get()
                    
                    for doc in snapshot:
                        data = doc.to_dict()
                        data['type'] = collection_name
                        data['source'] = 'ibb'
                        ibb_data.append(data)
                        
                except Exception as e:
                    print(f"İBB koleksiyon {collection_name} hatası: {e}")
                    continue
                    
        except Exception as e:
            print(f"İBB veri toplama genel hatası: {e}")
            
        return ibb_data
    
    def preprocess_data(self, df: pd.DataFrame) -> Tuple[np.ndarray, np.ndarray]:
        """Verileri ön işleme tabi tut"""
        print("🔧 Veriler ön işleniyor...")
        
        # Özellikleri hazırla
        features = []
        targets = []
        
        # Kullanıcı bazında grupla
        for user_id in df['user_id'].unique():
            user_data = df[df['user_id'] == user_id]
            
            # Rota geçmişi verilerini işle
            route_history = user_data[user_data['type'] == 'route_history']
            if not route_history.empty:
                for _, row in route_history.iterrows():
                    # Özellikler
                    feature_vector = self._extract_features(row, user_data)
                    if feature_vector is not None:
                        features.append(feature_vector)
                        targets.append(row['satisfaction'])
            
            # Geri bildirim verilerini işle
            feedback = user_data[user_data['type'] == 'feedback']
            if not feedback.empty:
                for _, row in feedback.iterrows():
                    feature_vector = self._extract_features(row, user_data)
                    if feature_vector is not None:
                        features.append(feature_vector)
                        targets.append(row['satisfaction'])
        
        if not features:
            print("❌ Özellik çıkarılamadı")
            return np.array([]), np.array([])
        
        # Özellikleri normalize et
        features_array = np.array(features)
        features_normalized = self.scaler.fit_transform(features_array)
        
        print(f"✅ {len(features)} özellik vektörü hazırlandı")
        return features_normalized, np.array(targets)
    
    def _extract_features(self, row: pd.Series, user_data: pd.DataFrame) -> Optional[np.ndarray]:
        """Tek bir veri satırından özellik vektörü çıkar"""
        try:
            features = []
            
            # Temel özellikler
            features.append(row.get('satisfaction', 0.0))
            
            # Zaman özellikleri
            if 'timestamp' in row and row['timestamp']:
                timestamp = row['timestamp']
                if hasattr(timestamp, 'hour'):
                    features.extend([
                        timestamp.hour,
                        timestamp.weekday(),
                        timestamp.month,
                    ])
                else:
                    features.extend([0, 0, 0])
            else:
                features.extend([0, 0, 0])
            
            # Rota verisi özellikleri
            if 'route_data' in row and isinstance(row['route_data'], dict):
                route_data = row['route_data']
                features.extend([
                    route_data.get('distance', 0.0),
                    route_data.get('duration', 0.0),
                    route_data.get('efficiency', 0.0),
                ])
            else:
                features.extend([0.0, 0.0, 0.0])
            
            # Kullanıcı davranış özellikleri
            user_positions = user_data[user_data['type'] == 'position']
            if not user_positions.empty:
                avg_speed = user_positions['speed'].mean()
                max_speed = user_positions['speed'].max()
                features.extend([avg_speed, max_speed])
            else:
                features.extend([0.0, 0.0])
            
            # Trafik özellikleri
            user_traffic = user_data[user_data['type'] == 'traffic']
            if not user_traffic.empty:
                avg_congestion = user_traffic['congestion_level'].mean()
                features.append(avg_congestion)
            else:
                features.append(0.0)
            
            return np.array(features)
            
        except Exception as e:
            print(f"Özellik çıkarma hatası: {e}")
            return None
    
    def train_model(self, X: np.ndarray, y: np.ndarray) -> Dict:
        """Makine öğrenmesi modelini eğit"""
        print("🤖 Model eğitiliyor...")
        
        if len(X) == 0 or len(y) == 0:
            return {'error': 'Eğitim verisi bulunamadı'}
        
        # Veriyi eğitim ve test setlerine böl
        X_train, X_test, y_train, y_test = train_test_split(
            X, y, test_size=0.2, random_state=42
        )
        
        # Random Forest modeli kullan
        self.model = RandomForestRegressor(
            n_estimators=100,
            max_depth=10,
            random_state=42,
            n_jobs=-1
        )
        
        # Modeli eğit
        self.model.fit(X_train, y_train)
        
        # Tahminler yap
        y_pred = self.model.predict(X_test)
        
        # Performans metrikleri
        mse = mean_squared_error(y_test, y_pred)
        r2 = r2_score(y_test, y_pred)
        
        print(f"✅ Model eğitildi - MSE: {mse:.4f}, R²: {r2:.4f}")
        
        return {
            'mse': mse,
            'r2_score': r2,
            'feature_importance': self.model.feature_importances_.tolist(),
            'training_samples': len(X_train),
            'test_samples': len(X_test),
        }
    
    def save_model(self, model_path: str = 'models/bee_algorithm_model.pkl'):
        """Eğitilmiş modeli kaydet"""
        if self.model is None:
            print("❌ Kaydedilecek model bulunamadı")
            return False
        
        try:
            os.makedirs(os.path.dirname(model_path), exist_ok=True)
            
            # Modeli kaydet
            joblib.dump(self.model, model_path)
            
            # Scaler'ı kaydet
            scaler_path = model_path.replace('.pkl', '_scaler.pkl')
            joblib.dump(self.scaler, scaler_path)
            
            print(f"✅ Model kaydedildi: {model_path}")
            return True
            
        except Exception as e:
            print(f"❌ Model kaydetme hatası: {e}")
            return False
    
    def load_model(self, model_path: str = 'models/bee_algorithm_model.pkl'):
        """Kaydedilmiş modeli yükle"""
        try:
            self.model = joblib.load(model_path)
            scaler_path = model_path.replace('.pkl', '_scaler.pkl')
            self.scaler = joblib.load(scaler_path)
            print(f"✅ Model yüklendi: {model_path}")
            return True
        except Exception as e:
            print(f"❌ Model yükleme hatası: {e}")
            return False
    
    def predict_satisfaction(self, features: np.ndarray) -> float:
        """Yeni veri için memnuniyet tahmini yap"""
        if self.model is None:
            print("❌ Model yüklenmemiş")
            return 0.0
        
        try:
            # Özellikleri normalize et
            features_normalized = self.scaler.transform(features.reshape(1, -1))
            
            # Tahmin yap
            prediction = self.model.predict(features_normalized)[0]
            
            # 0-1 aralığına sınırla
            return max(0.0, min(1.0, prediction))
            
        except Exception as e:
            print(f"❌ Tahmin hatası: {e}")
            return 0.0
    
    def update_model_performance(self, metrics: Dict):
        """Model performansını Firebase'e kaydet"""
        try:
            self.db.collection('model_performance').add({
                'timestamp': firestore.SERVER_TIMESTAMP,
                'metrics': metrics,
                'lastUpdated': datetime.now().isoformat(),
            })
            print("✅ Model performansı güncellendi")
        except Exception as e:
            print(f"❌ Performans güncelleme hatası: {e}")

def main():
    """Ana eğitim fonksiyonu"""
    print("🐝 Arı Algoritması ML Model Eğitimi Başlatılıyor...")
    
    # Firebase credentials dosyasının yolu
    credentials_path = "firebase_credentials.json"
    
    if not os.path.exists(credentials_path):
        print(f"❌ Firebase credentials dosyası bulunamadı: {credentials_path}")
        return
    
    # Eğiticiyi başlat
    trainer = BeeAlgorithmTrainer(credentials_path)
    
    if trainer.db is None:
        print("❌ Firebase bağlantısı kurulamadı")
        return
    
    # Veri topla
    df = trainer.collect_training_data(days_back=30)
    
    if df.empty:
        print("❌ Eğitim verisi bulunamadı")
        return
    
    # Veriyi ön işle
    X, y = trainer.preprocess_data(df)
    
    if len(X) == 0:
        print("❌ Özellik çıkarılamadı")
        return
    
    # Modeli eğit
    metrics = trainer.train_model(X, y)
    
    if 'error' in metrics:
        print(f"❌ Eğitim hatası: {metrics['error']}")
        return
    
    # Modeli kaydet
    if trainer.save_model():
        # Performansı güncelle
        trainer.update_model_performance(metrics)
        print("🎉 Model eğitimi tamamlandı!")
    else:
        print("❌ Model kaydedilemedi")

if __name__ == "__main__":
    main()
