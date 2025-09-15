class AppConstants {
  // Google Maps API Key - Replace with your actual API key
  static const String googleApiKey = 'AIzaSyD9HLtXhh72QP5DnEg6YkRSabA6xbHDwK4';
  static bool get hasGoogle => googleApiKey.isNotEmpty;

  static void printDebugInfo() {
    print('🔑 Google API Key: ${googleApiKey.substring(0, 10)}...');
    print('🔑 Has Google: $hasGoogle');
  }

  // Default Map Settings
  static const double defaultLatitude = 39.9334; // Ankara
  static const double defaultLongitude = 32.8597;
  static const double defaultZoom = 10.0;
}
