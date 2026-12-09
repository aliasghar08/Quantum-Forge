import 'dart:convert';

/// Zero-PHI client-side Faculty Case specification serialized into `?case=<base64url_json>`
/// so educators can distribute custom NeuroLab board cases via a single URL without
/// storing any Protected Health Information (PHI) on servers.
class NeuroFacultyCaseSpec {
  final String title;
  final String scenarioId;
  final double mapMmHg;
  final double icpMmHg;
  final double paco2MmHg;
  final int gcsScore;
  final String imagingPresetId;
  final String tcdNote;
  final String qeegNote;
  final String pnsNote;
  final String osceRubricTarget;

  const NeuroFacultyCaseSpec({
    required this.title,
    required this.scenarioId,
    required this.mapMmHg,
    required this.icpMmHg,
    required this.paco2MmHg,
    required this.gcsScore,
    required this.imagingPresetId,
    required this.tcdNote,
    required this.qeegNote,
    required this.pnsNote,
    required this.osceRubricTarget,
  });

  Map<String, dynamic> toJson() => {
        't': title,
        's': scenarioId,
        'm': mapMmHg,
        'i': icpMmHg,
        'p': paco2MmHg,
        'g': gcsScore,
        'img': imagingPresetId,
        'tcd': tcdNote,
        'eeg': qeegNote,
        'pns': pnsNote,
        'rubric': osceRubricTarget,
      };

  factory NeuroFacultyCaseSpec.fromJson(Map<String, dynamic> json) {
    return NeuroFacultyCaseSpec(
      title: (json['t'] as String?) ?? 'Custom Faculty Case',
      scenarioId: (json['s'] as String?) ?? 'left_m1_stroke',
      mapMmHg: (json['m'] as num?)?.toDouble() ?? 105.0,
      icpMmHg: (json['i'] as num?)?.toDouble() ?? 18.0,
      paco2MmHg: (json['p'] as num?)?.toDouble() ?? 40.0,
      gcsScore: (json['g'] as num?)?.toInt() ?? 11,
      imagingPresetId: (json['img'] as String?) ?? 'ncct_hyperdense_m1',
      tcdNote: (json['tcd'] as String?) ?? 'MCA MFV 145 cm/s | Lindegaard 3.4',
      qeegNote: (json['eeg'] as String?) ?? 'Left hemispheric delta slowing (ADR 0.32)',
      pnsNote: (json['pns'] as String?) ?? 'Intact peripheral conduction',
      osceRubricTarget: (json['rubric'] as String?) ?? 'Identify LVO territory, maintain CPP > 65 mmHg, initiate thrombectomy',
    );
  }

  String encodeBase64Url() {
    final rawJson = jsonEncode(toJson());
    return base64UrlEncode(utf8.encode(rawJson)).replaceAll('=', '');
  }

  String toShareableUrl() {
    return 'https://quantumforgeapp.com/#/neuro?case=${encodeBase64Url()}';
  }

  static NeuroFacultyCaseSpec? tryDecode(String? encoded) {
    if (encoded == null || encoded.trim().isEmpty) return null;
    try {
      var normalized = encoded.trim();
      while (normalized.length % 4 != 0) {
        normalized += '=';
      }
      final bytes = base64Url.decode(normalized);
      final map = jsonDecode(utf8.decode(bytes));
      if (map is Map<String, dynamic>) {
        return NeuroFacultyCaseSpec.fromJson(map);
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
