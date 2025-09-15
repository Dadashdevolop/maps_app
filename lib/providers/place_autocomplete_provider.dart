import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../constants/app_constants.dart';

class Suggestion {
  final String description;
  final double? lat;
  final double? lng;
  const Suggestion(this.description, {this.lat, this.lng});
}

class PlaceAutocompleteState {
  final String field; // 'start' | 'end' | ''
  final String query;
  final bool loading;
  final List<Suggestion> suggestions;

  const PlaceAutocompleteState({
    this.field = '',
    this.query = '',
    this.loading = false,
    this.suggestions = const [],
  });

  PlaceAutocompleteState copyWith({
    String? field,
    String? query,
    bool? loading,
    List<Suggestion>? suggestions,
  }) => PlaceAutocompleteState(
    field: field ?? this.field,
    query: query ?? this.query,
    loading: loading ?? this.loading,
    suggestions: suggestions ?? this.suggestions,
  );
}

class PlaceAutocompleteController
    extends StateNotifier<PlaceAutocompleteState> {
  PlaceAutocompleteController() : super(const PlaceAutocompleteState());

  Timer? _debounce;

  void queryField(String field, String q) {
    _debounce?.cancel();
    if (q.trim().length < 3) {
      state = state.copyWith(
        field: field,
        query: q,
        suggestions: [],
        loading: false,
      );
      return;
    }
    state = state.copyWith(field: field, query: q, loading: true);
    _debounce = Timer(const Duration(milliseconds: 400), () => _fetch(q));
  }

  Future<void> _fetch(String q) async {
    final gKey = AppConstants.googleApiKey;
    if (!AppConstants.hasGoogle) {
      state = state.copyWith(loading: false, suggestions: []);
      return;
    }

    final out = <Suggestion>[];
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/place/autocomplete/json?input=${Uri.encodeComponent(q)}&language=tr&key=$gKey',
      );
      final resp = await http.get(url);
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final predictions = data['predictions'] as List<dynamic>?;
        if (predictions != null) {
          for (final pred in predictions) {
            final desc = pred['description'] as String? ?? '';
            final placeId = pred['place_id'] as String? ?? '';
            if (desc.isNotEmpty && placeId.isNotEmpty) {
              // Fetch details to get exact lat/lng
              final detUrl = Uri.parse(
                'https://maps.googleapis.com/maps/api/place/details/json?place_id=$placeId&fields=geometry/location&language=tr&key=$gKey',
              );
              try {
                final detResp = await http.get(detUrl);
                if (detResp.statusCode == 200) {
                  final detData = json.decode(detResp.body);
                  final loc = detData['result']?['geometry']?['location'];
                  final lat = (loc?['lat'] as num?)?.toDouble();
                  final lng = (loc?['lng'] as num?)?.toDouble();
                  out.add(Suggestion(desc, lat: lat, lng: lng));
                } else {
                  out.add(Suggestion(desc));
                }
              } catch (_) {
                out.add(Suggestion(desc));
              }
            }
          }
        }
      }
    } catch (_) {}

    state = state.copyWith(loading: false, suggestions: out);
  }

  void clear() {
    _debounce?.cancel();
    state = const PlaceAutocompleteState();
  }

  void searchPlaces(String query) {
    queryField('end', query);
  }

  void clearSuggestions() {
    state = state.copyWith(suggestions: []);
  }
}

final placeAutocompleteProvider =
    StateNotifierProvider<PlaceAutocompleteController, PlaceAutocompleteState>(
      (ref) => PlaceAutocompleteController(),
    );
