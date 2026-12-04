import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:quantum_forge/core/config/api_endpoints.dart';

class FieldSuggestion {
  final dynamic value;
  final double confidence;
  final String provenance;

  const FieldSuggestion({
    required this.value,
    required this.confidence,
    required this.provenance,
  });

  factory FieldSuggestion.fromJson(Map<String, dynamic> json) {
    return FieldSuggestion(
      value: json['value'],
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      provenance: json['provenance'] as String? ?? 'ML-Predicted',
    );
  }
}

class DoiSuggestion {
  final String doi;
  final String title;
  final String journal;
  final int citationCount;
  final int year;
  final double rankScore;

  const DoiSuggestion({
    required this.doi,
    required this.title,
    required this.journal,
    required this.citationCount,
    required this.year,
    required this.rankScore,
  });

  factory DoiSuggestion.fromJson(Map<String, dynamic> json) {
    return DoiSuggestion(
      doi: json['doi'] as String? ?? '',
      title: json['title'] as String? ?? '',
      journal: json['journal'] as String? ?? '',
      citationCount: (json['citation_count'] as num?)?.toInt() ?? 0,
      year: (json['year'] as num?)?.toInt() ?? 2020,
      rankScore: (json['rank_score'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class AutofillSuggestionResult {
  final Map<String, FieldSuggestion> suggestions;
  final List<DoiSuggestion> suggestedDois;
  final String? reactantXyz;
  final String? tsXyz;
  final String? productXyz;
  final Map<String, dynamic>? admePrediction;

  const AutofillSuggestionResult({
    required this.suggestions,
    required this.suggestedDois,
    this.reactantXyz,
    this.tsXyz,
    this.productXyz,
    this.admePrediction,
  });

  factory AutofillSuggestionResult.fromJson(Map<String, dynamic> json) {
    final rawSuggs = json['suggestions'] as Map<String, dynamic>? ?? {};
    final suggs = <String, FieldSuggestion>{};
    rawSuggs.forEach((k, v) {
      if (v is Map<String, dynamic>) {
        suggs[k] = FieldSuggestion.fromJson(v);
      }
    });

    final rawDois = json['suggested_dois'] as List<dynamic>? ?? [];
    final dois = rawDois
        .whereType<Map<String, dynamic>>()
        .map(DoiSuggestion.fromJson)
        .where((d) => d.doi.isNotEmpty)
        .toList();

    final xyz = json['xyz'] as Map<String, dynamic>?;
    return AutofillSuggestionResult(
      suggestions: suggs,
      suggestedDois: dois,
      reactantXyz: xyz?['reactant_xyz'] as String?,
      tsXyz: xyz?['ts_xyz'] as String?,
      productXyz: xyz?['product_xyz'] as String?,
      admePrediction: json['adme_prediction'] as Map<String, dynamic>?,
    );
  }
}

class AutofillSuggestService {
  const AutofillSuggestService._();

  static Future<AutofillSuggestionResult?> fetchSuggestions({
    required String mode,
    required String triggerField,
    required Map<String, String?> fields,
    bool includeXyz = false,
  }) async {
    final url = ApiEndpoints.autofillSuggestUrl;
    if (url.isEmpty) return null;
    try {
      final resp = await http
          .post(
            Uri.parse(url),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'mode': mode,
              'trigger_field': triggerField,
              'fields': fields,
              'include_xyz': includeXyz,
              'allow_external': true,
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      return AutofillSuggestionResult.fromJson(decoded);
    } catch (e) {
      debugPrint('AutofillSuggestService error: $e');
      return null;
    }
  }
}
