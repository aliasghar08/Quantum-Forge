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
  final String publisher;
  final int citationCount;
  final int year;
  final String pmid;
  final bool publisherVerified;
  final double rankScore;

  const DoiSuggestion({
    required this.doi,
    required this.title,
    required this.journal,
    this.publisher = '',
    required this.citationCount,
    required this.year,
    this.pmid = '',
    this.publisherVerified = true,
    required this.rankScore,
  });

  factory DoiSuggestion.fromJson(Map<String, dynamic> json) {
    return DoiSuggestion(
      doi: json['doi'] as String? ?? '',
      title: json['title'] as String? ?? '',
      journal: json['journal'] as String? ?? '',
      publisher: json['publisher'] as String? ?? '',
      citationCount: (json['citation_count'] as num?)?.toInt() ?? 0,
      year: (json['year'] as num?)?.toInt() ?? 2020,
      pmid: json['pmid'] as String? ?? '',
      publisherVerified: json['publisher_verified'] as bool? ?? true,
      rankScore: (json['rank_score'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class AutofillSuggestionResult {
  final bool verified;
  final String? verificationError;
  final Map<String, dynamic>? metadata;
  final Map<String, FieldSuggestion> suggestions;
  final List<DoiSuggestion> suggestedDois;
  final List<Map<String, dynamic>> verifiedSources;
  final String? reactantXyz;
  final String? tsXyz;
  final String? productXyz;
  final Map<String, dynamic>? admePrediction;
  final bool validationIsValid;
  final List<String> validationWarnings;
  final bool abstain;
  final String? abstainReason;
  final double coverageGuarantee;
  final List<String> conformalSet;
  final String? fullInchiKey;
  final Map<String, dynamic> unichemIds;

  const AutofillSuggestionResult({
    this.verified = true,
    this.verificationError,
    this.metadata,
    required this.suggestions,
    required this.suggestedDois,
    this.verifiedSources = const [],
    this.reactantXyz,
    this.tsXyz,
    this.productXyz,
    this.admePrediction,
    this.validationIsValid = true,
    this.validationWarnings = const [],
    this.abstain = false,
    this.abstainReason,
    this.coverageGuarantee = 0.95,
    this.conformalSet = const [],
    this.fullInchiKey,
    this.unichemIds = const {},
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

    final rawSources = json['verified_sources'] as List<dynamic>? ?? [];
    final sources = rawSources.whereType<Map<String, dynamic>>().toList();

    final xyz = json['xyz'] as Map<String, dynamic>?;
    final val = json['validation'] as Map<String, dynamic>?;
    final rawWarns = val?['warnings'] as List<dynamic>? ?? [];
    final rawConformal = json['conformal_set'] as List<dynamic>? ?? [];
    final ikMap = json['inchikey'] as Map<String, dynamic>?;
    return AutofillSuggestionResult(
      verified: json['verified'] as bool? ?? true,
      verificationError: json['verification_error'] as String?,
      metadata: json['metadata'] as Map<String, dynamic>?,
      suggestions: suggs,
      suggestedDois: dois,
      verifiedSources: sources,
      reactantXyz: xyz?['reactant_xyz'] as String?,
      tsXyz: xyz?['ts_xyz'] as String?,
      productXyz: xyz?['product_xyz'] as String?,
      admePrediction: json['adme_prediction'] as Map<String, dynamic>?,
      validationIsValid: val?['is_valid'] as bool? ?? true,
      validationWarnings: rawWarns.map((e) => '$e').toList(),
      abstain: json['abstain'] as bool? ?? false,
      abstainReason: json['abstain_reason'] as String?,
      coverageGuarantee: (json['coverage_guarantee'] as num?)?.toDouble() ?? 0.95,
      conformalSet: rawConformal.map((e) => '$e').toList(),
      fullInchiKey: ikMap?['full_inchikey'] as String?,
      unichemIds: ikMap?['unichem_ids'] as Map<String, dynamic>? ?? const {},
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
          .timeout(const Duration(seconds: 7));
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      return AutofillSuggestionResult.fromJson(decoded);
    } catch (e) {
      debugPrint('AutofillSuggestService error: $e');
      return null;
    }
  }

  static Future<AutofillSuggestionResult?> fetchEverythingFromDoi({
    required String doi,
    required String mode,
    bool includeXyz = true,
  }) async {
    final url = ApiEndpoints.autofillFromDoiUrl;
    if (url.isEmpty || doi.trim().isEmpty) return null;
    try {
      final resp = await http
          .post(
            Uri.parse(url),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'doi': doi.trim(),
              'mode': mode,
              'include_xyz': includeXyz,
              'allow_external': true,
            }),
          )
          .timeout(const Duration(seconds: 9));
      if (resp.statusCode != 200) return null;
      final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
      return AutofillSuggestionResult.fromJson(decoded);
    } catch (e) {
      debugPrint('AutofillSuggestService.fetchEverythingFromDoi error: $e');
      return null;
    }
  }

  static Future<void> sendFeedback({
    required String mode,
    required String entityName,
    required String fieldName,
    String? suggestedValue,
    required String userValue,
  }) async {
    final url = ApiEndpoints.autofillFeedbackUrl;
    if (url.isEmpty) return;
    try {
      await http
          .post(
            Uri.parse(url),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'mode': mode,
              'entity_name': entityName,
              'field_name': fieldName,
              'suggested_value': suggestedValue,
              'user_value': userValue,
            }),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Fire-and-forget telemetry
    }
  }
}
