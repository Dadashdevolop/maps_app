"""
Örnek CSV Veri Dosyaları Oluşturucu
Arı algoritması eğitimi için örnek veri setleri oluşturur
"""

import pandas as pd
import numpy as np
from datetime import datetime, timedelta
import random
from pathlib import Path

def create_sample_routes_data(num_routes=1000):
    """Örnek rota verileri oluştur"""
    print("Rota verileri oluşturuluyor...")
    
    # İstanbul koordinatları (yaklaşık)
    istanbul_bounds = {
        'min_lat': 40.8,
        'max_lat': 41.2,
        'min_lng': 28.5,
        'max_lng': 29.5
    }
    
    routes = []
    
    for i in range(num_routes):
        # Rastgele başlangıç ve bitiş noktaları
        start_lat = random.uniform(istanbul_bounds['min_lat'], istanbul_bounds['max_lat'])
        start_lng = random.uniform(istanbul_bounds['min_lng'], istanbul_bounds['max_lng'])
        end_lat = random.uniform(istanbul_bounds['min_lat'], istanbul_bounds['max_lat'])
        end_lng = random.uniform(istanbul_bounds['min_lng'], istanbul_bounds['max_lng'])
        
        # Mesafe hesapla (basit)
        distance = np.sqrt((end_lat - start_lat)**2 + (end_lng - start_lng)**2) * 111  # km
        
        # Süre hesapla (mesafe + rastgele faktörler)
        base_duration = distance * 2  # 2 dakika/km
        traffic_factor = random.uniform(0.8, 2.0)  # Trafik faktörü
        predicted_duration = base_duration * traffic_factor
        
        # Gerçek süre (öngörülen + gürültü)
        actual_duration = predicted_duration * random.uniform(0.7, 1.5)
        
        # Rastgele zaman
        timestamp = datetime.now() - timedelta(days=random.randint(0, 365))
        
        route = {
            'start_lat': start_lat,
            'start_lng': start_lng,
            'end_lat': end_lat,
            'end_lng': end_lng,
            'distance_km': round(distance, 2),
            'duration_minutes': round(predicted_duration, 1),
            'actual_duration_minutes': round(actual_duration, 1),
            'travel_mode': random.choice(['driving', 'walking', 'transit']),
            'timestamp': timestamp.strftime('%Y-%m-%d %H:%M:%S'),
            'user_id': f'user_{random.randint(1, 100)}',
            'route_rating': random.uniform(1.0, 5.0)
        }
        
        routes.append(route)
    
    df = pd.DataFrame(routes)
    return df

def create_sample_traffic_data(num_points=5000):
    """Örnek trafik verileri oluştur"""
    print("Trafik verileri oluşturuluyor...")
    
    # İstanbul koordinatları
    istanbul_bounds = {
        'min_lat': 40.8,
        'max_lat': 41.2,
        'min_lng': 28.5,
        'max_lng': 29.5
    }
    
    traffic_points = []
    
    for i in range(num_points):
        lat = random.uniform(istanbul_bounds['min_lat'], istanbul_bounds['max_lat'])
        lng = random.uniform(istanbul_bounds['min_lng'], istanbul_bounds['max_lng'])
        
        # Trafik seviyesi
        traffic_level = random.choices(
            ['light', 'moderate', 'heavy', 'severe'],
            weights=[0.3, 0.4, 0.2, 0.1]
        )[0]
        
        # Hız (trafik seviyesine göre)
        speed_map = {'light': (60, 80), 'moderate': (40, 60), 'heavy': (20, 40), 'severe': (5, 20)}
        speed_range = speed_map[traffic_level]
        speed = random.uniform(speed_range[0], speed_range[1])
        
        # Gecikme
        delay_map = {'light': (0, 2), 'moderate': (2, 5), 'heavy': (5, 15), 'severe': (15, 30)}
        delay_range = delay_map[traffic_level]
        delay = random.uniform(delay_range[0], delay_range[1])
        
        # Rastgele zaman
        timestamp = datetime.now() - timedelta(hours=random.randint(0, 24*7))
        
        traffic_point = {
            'latitude': lat,
            'longitude': lng,
            'traffic_level': traffic_level,
            'speed_kmh': round(speed, 1),
            'congestion_delay_minutes': round(delay, 1),
            'road_type': random.choice(['highway', 'arterial', 'local']),
            'weather_condition': random.choice(['clear', 'rainy', 'foggy', 'snowy']),
            'timestamp': timestamp.strftime('%Y-%m-%d %H:%M:%S')
        }
        
        traffic_points.append(traffic_point)
    
    df = pd.DataFrame(traffic_points)
    return df

def create_sample_user_behavior_data(num_users=200):
    """Örnek kullanıcı davranış verileri oluştur"""
    print("Kullanıcı davranış verileri oluşturuluyor...")
    
    users = []
    
    for i in range(num_users):
        user_id = f'user_{i+1}'
        
        user = {
            'user_id': user_id,
            'preferred_routes': random.choice(['shortest', 'fastest', 'scenic']),
            'avoid_tolls': random.choice([True, False]),
            'avoid_highways': random.choice([True, False]),
            'departure_time': f"{random.randint(6, 22):02d}:{random.randint(0, 59):02d}",
            'day_of_week': random.randint(0, 6),
            'route_switches': random.randint(0, 5),
            'satisfaction_score': random.uniform(1.0, 5.0)
        }
        
        users.append(user)
    
    df = pd.DataFrame(users)
    return df

def create_sample_traffic_reports_data(num_reports=500):
    """Örnek trafik rapor verileri oluştur"""
    print("Trafik rapor verileri oluşturuluyor...")
    
    # İstanbul koordinatları
    istanbul_bounds = {
        'min_lat': 40.8,
        'max_lat': 41.2,
        'min_lng': 28.5,
        'max_lng': 29.5
    }
    
    reports = []
    
    for i in range(num_reports):
        lat = random.uniform(istanbul_bounds['min_lat'], istanbul_bounds['max_lat'])
        lng = random.uniform(istanbul_bounds['min_lng'], istanbul_bounds['max_lng'])
        
        report_type = random.choice(['accident', 'construction', 'road_closure', 'police_check', 'event'])
        severity = random.choices(
            ['low', 'medium', 'high', 'critical'],
            weights=[0.4, 0.3, 0.2, 0.1]
        )[0]
        
        # Rastgele zaman
        timestamp = datetime.now() - timedelta(hours=random.randint(0, 24*3))
        
        report = {
            'latitude': lat,
            'longitude': lng,
            'report_type': report_type,
            'severity': severity,
            'timestamp': timestamp.strftime('%Y-%m-%d %H:%M:%S'),
            'reliability_score': random.uniform(0.3, 1.0),
            'upvotes': random.randint(0, 20),
            'downvotes': random.randint(0, 5),
            'impact_duration_hours': random.uniform(0.5, 8.0)
        }
        
        reports.append(report)
    
    df = pd.DataFrame(reports)
    return df

def create_sample_ibb_data(num_records=2000):
    """Örnek İBB verileri oluştur"""
    print("İBB verileri oluşturuluyor...")
    
    regions = ['Kadıköy', 'Beşiktaş', 'Şişli', 'Fatih', 'Beyoğlu', 'Üsküdar', 'Bakırköy', 'Maltepe']
    data_types = ['traffic', 'air_quality', 'public_transport', 'events', 'road_conditions']
    
    records = []
    
    for i in range(num_records):
        region = random.choice(regions)
        data_type = random.choice(data_types)
        
        # Rastgele zaman
        timestamp = datetime.now() - timedelta(hours=random.randint(0, 24*30))
        
        record = {
            'region': region,
            'data_type': data_type,
            'timestamp': timestamp.strftime('%Y-%m-%d %H:%M:%S'),
            'traffic_density': random.uniform(0.0, 1.0),
            'air_quality_index': random.randint(20, 150),
            'public_transport_delays': random.randint(0, 30),
            'road_conditions': random.choice(['dry', 'wet', 'icy', 'snowy']),
            'weather_temperature': random.uniform(-5, 35),
            'weather_humidity': random.uniform(20, 90),
            'weather_precipitation': random.uniform(0, 10)
        }
        
        records.append(record)
    
    df = pd.DataFrame(records)
    return df

def main():
    """Ana fonksiyon - Tüm örnek veri dosyalarını oluştur"""
    print("Arı Algoritması için örnek veri dosyaları oluşturuluyor...")
    print("=" * 60)
    
    # Data klasörünü oluştur
    data_dir = Path("data")
    data_dir.mkdir(exist_ok=True)
    
    # Rota verileri
    routes_df = create_sample_routes_data(1000)
    routes_df.to_csv("data/routes.csv", index=False)
    print(f"✅ routes.csv oluşturuldu: {len(routes_df)} kayıt")
    
    # Trafik verileri
    traffic_df = create_sample_traffic_data(5000)
    traffic_df.to_csv("data/traffic.csv", index=False)
    print(f"✅ traffic.csv oluşturuldu: {len(traffic_df)} kayıt")
    
    # Kullanıcı davranış verileri
    user_behavior_df = create_sample_user_behavior_data(200)
    user_behavior_df.to_csv("data/user_behavior.csv", index=False)
    print(f"✅ user_behavior.csv oluşturuldu: {len(user_behavior_df)} kayıt")
    
    # Trafik rapor verileri
    traffic_reports_df = create_sample_traffic_reports_data(500)
    traffic_reports_df.to_csv("data/traffic_reports.csv", index=False)
    print(f"✅ traffic_reports.csv oluşturuldu: {len(traffic_reports_df)} kayıt")
    
    # İBB verileri
    ibb_df = create_sample_ibb_data(2000)
    ibb_df.to_csv("data/ibb_data.csv", index=False)
    print(f"✅ ibb_data.csv oluşturuldu: {len(ibb_df)} kayıt")
    
    print("\n" + "=" * 60)
    print("🎉 Tüm örnek veri dosyaları oluşturuldu!")
    print("\nDosya konumları:")
    print("- data/routes.csv")
    print("- data/traffic.csv")
    print("- data/user_behavior.csv")
    print("- data/traffic_reports.csv")
    print("- data/ibb_data.csv")
    
    print("\nŞimdi eğitimi başlatabilirsiniz:")
    print("python train_from_csv.py")

if __name__ == "__main__":
    main()
