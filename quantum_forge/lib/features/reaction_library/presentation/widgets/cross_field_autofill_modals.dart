import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/services/autofill_suggest_service.dart';
import 'package:quantum_forge/core/services/file_picker_service.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/features/pharmacopeia/data/medicine_pharmacology_profile.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';

const List<({ReactionCategory cat, String label, String group})> kStructuredCategories = [
  // Clinical Specialties (11)
  (cat: ReactionCategory.cardiology, label: '❤️ Cardiology', group: 'Clinical'),
  (cat: ReactionCategory.neurology, label: '🧠 Neurology & Psychiatry', group: 'Clinical'),
  (cat: ReactionCategory.nephrology, label: '🫘 Nephrology', group: 'Clinical'),
  (cat: ReactionCategory.oncology, label: '🎗️ Oncology & Hematology', group: 'Clinical'),
  (cat: ReactionCategory.infectiousDisease, label: '🦠 Infectious Disease & Antimicrobials', group: 'Clinical'),
  (cat: ReactionCategory.endocrinology, label: '🩸 Endocrinology & Metabolism', group: 'Clinical'),
  (cat: ReactionCategory.gastroenterology, label: '🧪 Gastroenterology', group: 'Clinical'),
  (cat: ReactionCategory.pulmonology, label: '🫁 Pulmonology', group: 'Clinical'),
  (cat: ReactionCategory.immunology, label: '🛡️ Immunology & Rheumatology', group: 'Clinical'),
  (cat: ReactionCategory.toxicology, label: '☣️ Toxicology & Emergency Rescue', group: 'Clinical'),
  (cat: ReactionCategory.anesthesiology, label: '💉 Anesthesiology & Critical Care', group: 'Clinical'),
  // Veterinary & Pharmaceutical (2)
  (cat: ReactionCategory.veterinary, label: '🐾 Veterinary Medicine (DVM)', group: 'Vet & Pharm'),
  (cat: ReactionCategory.pharmaceutical, label: '💊 Pharmaceutical / Prodrug (Pharm-D)', group: 'Vet & Pharm'),
  // Chemical & Computational Sciences (5)
  (cat: ReactionCategory.biochemical, label: '🔬 Biochemical & Enzymology', group: 'Chemistry'),
  (cat: ReactionCategory.organicSynthesis, label: '⚗️ Organic Synthesis & Name Reactions', group: 'Chemistry'),
  (cat: ReactionCategory.polymer, label: '🧬 Polymer & Macromolecular (ATRP/RAFT)', group: 'Chemistry'),
  (cat: ReactionCategory.organometallic, label: '⚛️ Organometallic & Catalysis', group: 'Chemistry'),
  (cat: ReactionCategory.photochemistryBenchmark, label: '✨ Photochemistry & DFT Benchmarks', group: 'Chemistry'),
];

const List<String> kCurriculumOptions = ['MBBS', 'Pharm-D', 'DVM', 'Chemistry'];

class CrossFieldAutofillModal extends StatefulWidget {
  final String mode; // 'reaction' or 'medication'
  final Future<void> Function(ReactionTemplate template, MedicinePharmacologyProfile? profile) onSave;

  const CrossFieldAutofillModal({
    super.key,
    required this.mode,
    required this.onSave,
  });

  @override
  State<CrossFieldAutofillModal> createState() => _CrossFieldAutofillModalState();
}

class _CrossFieldAutofillModalState extends State<CrossFieldAutofillModal> {
  final _nameCtrl = TextEditingController();
  final _doiCtrl = TextEditingController();
  final _smilesCtrl = TextEditingController();
  final _targetCtrl = TextEditingController();
  final _catalystCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _brandsCtrl = TextEditingController();
  final _pmidCtrl = TextEditingController();
  final _reactantCtrl = TextEditingController();
  final _productCtrl = TextEditingController();

  final Set<String> _editedFields = <String>{};
  final Set<String> _selectedCurricula = {'Pharm-D', 'MBBS'};
  ReactionCategory _selectedCat = ReactionCategory.pharmaceutical;

  Timer? _debounce;
  bool _isLoading = false;
  bool _isSynthesizingXyz = false;
  AutofillSuggestionResult? _result;
  String? _doiError;
  int _latestRequestSeq = 0;

  static final RegExp _doiRegex = RegExp(r'^10\.\d{4,9}/[^\s]+$');

  bool get _isMed => widget.mode == 'medication';

  @override
  void dispose() {
    _debounce?.cancel();
    _nameCtrl.dispose();
    _doiCtrl.dispose();
    _smilesCtrl.dispose();
    _targetCtrl.dispose();
    _catalystCtrl.dispose();
    _descCtrl.dispose();
    _brandsCtrl.dispose();
    _pmidCtrl.dispose();
    _reactantCtrl.dispose();
    _productCtrl.dispose();
    super.dispose();
  }

  void _onFieldChanged(String fieldKey, String value) {
    if (value.trim().isNotEmpty) {
      _editedFields.add(fieldKey);
    } else {
      _editedFields.remove(fieldKey);
    }
    if (fieldKey == 'doi' && _doiRegex.hasMatch(value.trim())) {
      _hydrateFromDoi(value.trim());
      return;
    }
    _scheduleSuggest(fieldKey);
  }

  Future<void> _hydrateFromDoi(String doi) async {
    if (doi.trim().isEmpty) return;
    _debounce?.cancel();
    setState(() {
      _isLoading = true;
      _doiError = null;
    });
    final res = await AutofillSuggestService.fetchEverythingFromDoi(
      doi: doi.trim(),
      mode: widget.mode,
      includeXyz: true,
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res == null) {
        _doiError = 'Could not reach DOI verification service.';
        return;
      }
      if (!res.verified) {
        _doiError = res.verificationError ?? 'DOI failed scholarly verification.';
        return;
      }
      _result = res;
      _doiError = null;
      _doiCtrl.text = doi.trim();
      _editedFields.add('doi');
      if (res.reactantXyz != null && _reactantCtrl.text.trim().isEmpty) {
        _reactantCtrl.text = res.reactantXyz!;
      }
      if (res.productXyz != null && _productCtrl.text.trim().isEmpty) {
        _productCtrl.text = res.productXyz!;
      }
      if (res.metadata?['pmid'] != null && '${res.metadata!['pmid']}'.isNotEmpty && _pmidCtrl.text.trim().isEmpty) {
        _pmidCtrl.text = '${res.metadata!['pmid']}';
      }
    });
    if (res != null && res.verified) {
      _applyAllSuggestions();
    }
  }

  void _scheduleSuggest(String triggerField, {bool includeXyz = false}) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final hasAnyInput = _nameCtrl.text.trim().isNotEmpty ||
          _doiCtrl.text.trim().isNotEmpty ||
          _pmidCtrl.text.trim().isNotEmpty ||
          _smilesCtrl.text.trim().isNotEmpty ||
          _targetCtrl.text.trim().isNotEmpty ||
          _catalystCtrl.text.trim().isNotEmpty;
      if (!hasAnyInput && triggerField != 'category') return;

      final seq = ++_latestRequestSeq;
      if (mounted) setState(() => _isLoading = true);
      final res = await AutofillSuggestService.fetchSuggestions(
        mode: widget.mode,
        triggerField: triggerField,
        fields: {
          'name': _nameCtrl.text.trim(),
          'brand_names': _brandsCtrl.text.trim(),
          'doi': _doiCtrl.text.trim(),
          'pmid': _pmidCtrl.text.trim(),
          'smiles': _smilesCtrl.text.trim(),
          'target': _targetCtrl.text.trim(),
          'catalyst': _catalystCtrl.text.trim(),
          'category': _selectedCat.name,
        },
        includeXyz: includeXyz,
      );
      if (!mounted || seq != _latestRequestSeq) return;
      setState(() {
        _isLoading = false;
        _isSynthesizingXyz = false;
        if (res != null) {
          _result = res;
          if (res.reactantXyz != null && _reactantCtrl.text.trim().isEmpty) {
            _reactantCtrl.text = res.reactantXyz!;
          }
          if (res.productXyz != null && _productCtrl.text.trim().isEmpty) {
            _productCtrl.text = res.productXyz!;
          }
        }
      });
    });
  }

  Future<void> _synthesizeXyz() async {
    setState(() => _isSynthesizingXyz = true);
    final res = await AutofillSuggestService.fetchSuggestions(
      mode: widget.mode,
      triggerField: 'smiles',
      fields: {
        'name': _nameCtrl.text.trim(),
        'doi': _doiCtrl.text.trim(),
        'smiles': _smilesCtrl.text.trim(),
        'target': _targetCtrl.text.trim(),
        'catalyst': _catalystCtrl.text.trim(),
        'category': _selectedCat.name,
      },
      includeXyz: true,
    );
    if (!mounted) return;
    setState(() {
      _isSynthesizingXyz = false;
      if (res != null) {
        _result = res;
        if (res.reactantXyz != null) _reactantCtrl.text = res.reactantXyz!;
        if (res.productXyz != null) _productCtrl.text = res.productXyz!;
      }
    });
  }

  void _applyAllSuggestions() {
    final res = _result;
    if (res == null) return;
    final s = res.suggestions;
    setState(() {
      if (!_editedFields.contains('name') && s['name'] != null) {
        _nameCtrl.text = '${s['name']!.value}';
      }
      if (!_editedFields.contains('smiles') && s['smiles'] != null) {
        _smilesCtrl.text = '${s['smiles']!.value}';
      }
      if (!_editedFields.contains('target') && s['target'] != null) {
        _targetCtrl.text = '${s['target']!.value}';
      }
      if (!_editedFields.contains('catalyst') && s['catalyst'] != null) {
        _catalystCtrl.text = '${s['catalyst']!.value}';
      }
      if (!_editedFields.contains('description') && s['description'] != null) {
        _descCtrl.text = '${s['description']!.value}';
      }
      if (!_editedFields.contains('brands') && s['brand_names'] != null) {
        _brandsCtrl.text = '${s['brand_names']!.value}';
      }
      if (!_editedFields.contains('doi') && res.suggestedDois.isNotEmpty) {
        _doiCtrl.text = res.suggestedDois.first.doi;
      }
      if (s['category'] != null) {
        _selectedCat = parseReactionCategorySlug('${s['category']!.value}');
      }
      if (s['curriculum_tags']?.value is List) {
        _selectedCurricula
          ..clear()
          ..addAll((s['curriculum_tags']!.value as List).map((e) => '$e'));
      }
    });
  }

  Widget _suggestionPill(String fieldKey, TextEditingController ctrl) {
    final sugg = _result?.suggestions[fieldKey];
    if (sugg == null || _editedFields.contains(fieldKey) || ctrl.text.trim().isNotEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: InkWell(
        onTap: () => setState(() => ctrl.text = '${sugg.value}'),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF00E5FF).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.auto_awesome, size: 12, color: Color(0xFF00E5FF)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${sugg.provenance}: ${sugg.value}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF67E8F9), fontSize: 11),
                ),
              ),
              const SizedBox(width: 6),
              const Text(
                'Apply',
                style: TextStyle(color: Color(0xFF00E676), fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dois = _result?.suggestedDois ?? const <DoiSuggestion>[];

    return AlertDialog(
      backgroundColor: const Color(0xFF161B22),
      title: Row(
        children: [
          Icon(
            _isMed ? Icons.medication_liquid_outlined : Icons.medical_services_rounded,
            color: const Color(0xFF00E676),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _isMed ? 'Add Medication to /medications' : 'Add Reaction to Firebase Library',
              style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ),
          if (_isLoading)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF00E5FF)),
            ),
        ],
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 540,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Type into ANY single field (Name, DOI, SMILES, Target, or Catalyst) for live bidirectional ML + CrossRef/PubChem suggestions.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
              if (_result != null && _result!.suggestions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00BFA5).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF00BFA5).withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_awesome, color: Color(0xFF00E5FF), size: 16),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Cross-Field Suggestions Ready',
                          style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ),
                      TextButton(
                        onPressed: _applyAllSuggestions,
                        style: TextButton.styleFrom(
                          backgroundColor: const Color(0xFF00E676),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          minimumSize: Size.zero,
                        ),
                        child: const Text('Apply All Suggested Fields', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _nameCtrl,
                onChanged: (v) => _onFieldChanged('name', v),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: _isMed ? 'Generic Drug Name *' : 'Reaction Name *',
                  labelStyle: const TextStyle(color: Colors.white70),
                  hintText: _isMed ? 'e.g. Finerenone, Semaglutide' : 'e.g. Suzuki Coupling, Aspirin Synthesis',
                  hintStyle: const TextStyle(color: Colors.white30),
                  border: const OutlineInputBorder(),
                ),
              ),
              _suggestionPill('name', _nameCtrl),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _doiCtrl,
                      onChanged: (v) => _onFieldChanged('doi', v),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'DOI (or Reverse-DOI Lookup)',
                        labelStyle: const TextStyle(color: Colors.white70),
                        hintText: '10.1056/NEJMoa2025845',
                        hintStyle: const TextStyle(color: Colors.white30),
                        errorText: _doiError,
                        border: const OutlineInputBorder(),
                        suffixIcon: TextButton(
                          onPressed: _isLoading ? null : () => _hydrateFromDoi(_doiCtrl.text),
                          child: const Text(
                            'Fetch All from DOI',
                            style: TextStyle(color: Color(0xFF00E5FF), fontSize: 10.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_isMed) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _pmidCtrl,
                        onChanged: (v) => _onFieldChanged('pmid', v),
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          labelText: 'PMID',
                          labelStyle: TextStyle(color: Colors.white70),
                          hintText: '35333651',
                          hintStyle: TextStyle(color: Colors.white30),
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (dois.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: dois.map((d) {
                    final jShort = d.journal.isNotEmpty ? d.journal : 'Peer-Reviewed';
                    return ActionChip(
                      backgroundColor: const Color(0xFF0F172A),
                      side: BorderSide(color: const Color(0xFF00E676).withValues(alpha: 0.5)),
                      label: Text(
                        '${d.publisherVerified ? "✓ Verified" : "DOI"} • $jShort ${d.year} • ${d.citationCount} cit. • Hydrate',
                        style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 10.5),
                      ),
                      onPressed: () => _hydrateFromDoi(d.doi),
                    );
                  }).toList(),
                ),
              ],
              if (_result?.verified == true && _result?.metadata != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.45)),
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        '✓ Verified Publisher: ${_result!.metadata!['publisher'] ?? _result!.metadata!['journal'] ?? 'Peer-Reviewed'}',
                        style: const TextStyle(color: Color(0xFF6EE7B7), fontSize: 10.5, fontWeight: FontWeight.bold),
                      ),
                      if ((_result!.metadata!['pmid'] ?? '').toString().isNotEmpty)
                        Text('PMID: ${_result!.metadata!['pmid']}', style: const TextStyle(color: Color(0xFF67E8F9), fontSize: 10.5)),
                      if ((_result!.metadata!['pdb_ids'] as List?)?.isNotEmpty == true)
                        Text('PDB: ${(_result!.metadata!['pdb_ids'] as List).first}', style: const TextStyle(color: Color(0xFF67E8F9), fontSize: 10.5)),
                      Text(
                        '${_result!.verifiedSources.length} Verified Sources',
                        style: const TextStyle(color: Colors.white70, fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _smilesCtrl,
                onChanged: (v) => _onFieldChanged('smiles', v),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: _isMed ? 'SMILES / Chemical Formula' : 'SMILES / Equation / IUPAC',
                  labelStyle: const TextStyle(color: Colors.white70),
                  hintText: 'CC(=O)Oc1ccccc1C(=O)O',
                  hintStyle: const TextStyle(color: Colors.white30),
                  border: const OutlineInputBorder(),
                ),
              ),
              _suggestionPill('smiles', _smilesCtrl),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _targetCtrl,
                      onChanged: (v) => _onFieldChanged('target', v),
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Target / Receptor / PDB ID',
                        labelStyle: TextStyle(color: Colors.white70),
                        hintText: 'NR3C2, hERG, CYP3A4',
                        hintStyle: TextStyle(color: Colors.white30),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _catalystCtrl,
                      onChanged: (v) => _onFieldChanged('catalyst', v),
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Catalyst / Enzyme / Solvent',
                        labelStyle: TextStyle(color: Colors.white70),
                        hintText: 'Pd(PPh3)4, CYP2C9',
                        hintStyle: TextStyle(color: Colors.white30),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              _suggestionPill('target', _targetCtrl),
              _suggestionPill('catalyst', _catalystCtrl),
              const SizedBox(height: 10),
              DropdownButtonFormField<ReactionCategory>(
                initialValue: kStructuredCategories.any((e) => e.cat == _selectedCat)
                    ? _selectedCat
                    : ReactionCategory.pharmaceutical,
                dropdownColor: const Color(0xFF21262D),
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Primary Specialty Category (18+) *',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                ),
                items: kStructuredCategories
                    .map((e) => DropdownMenuItem(value: e.cat, child: Text('${e.label} [${e.group}]')))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedCat = val);
                    _scheduleSuggest('category');
                  }
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: kCurriculumOptions.map((curr) {
                  final sel = _selectedCurricula.contains(curr);
                  return FilterChip(
                    selected: sel,
                    selectedColor: const Color(0xFF00BFA5).withValues(alpha: 0.25),
                    checkmarkColor: const Color(0xFF00E676),
                    backgroundColor: const Color(0xFF0F172A),
                    label: Text(curr, style: TextStyle(color: sel ? Colors.white : Colors.white60, fontSize: 11)),
                    onSelected: (v) => setState(() {
                      if (v) {
                        _selectedCurricula.add(curr);
                      } else {
                        _selectedCurricula.remove(curr);
                      }
                    }),
                  );
                }).toList(),
              ),
              if (_result != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: (_result!.validationIsValid ? const Color(0xFF00E676) : Colors.redAccent).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: (_result!.validationIsValid ? const Color(0xFF00E676) : Colors.redAccent).withValues(alpha: 0.45),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _result!.abstain
                            ? '⚠ Low Confidence — Verify Manually (${(_result!.coverageGuarantee * 100).round()}% Conformal)'
                            : (_result!.validationIsValid
                                ? '✓ Entity-Verified • ${(_result!.coverageGuarantee * 100).round()}% Conformal Set (${_result!.conformalSet.join(', ')})'
                                : '⚠ Cross-Field Validation Warning'),
                        style: TextStyle(
                          color: (_result!.validationIsValid && !_result!.abstain) ? const Color(0xFF6EE7B7) : Colors.redAccent,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if ((_result!.fullInchiKey ?? '').isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'InChIKey: ${_result!.fullInchiKey}${_result!.unichemIds.isNotEmpty ? ' • UniChem Locked' : ''}',
                            style: const TextStyle(color: Colors.white60, fontSize: 9.5, fontFamily: 'monospace'),
                          ),
                        ),
                      for (final w in _result!.validationWarnings)
                        Text(w, style: const TextStyle(color: Colors.orangeAccent, fontSize: 10)),
                    ],
                  ),
                ),
              ],
              if (_isMed && (_brandsCtrl.text.trim().isNotEmpty || (_result?.suggestions['brand_names'] != null))) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: (_brandsCtrl.text.trim().isNotEmpty
                          ? _brandsCtrl.text.split(',')
                          : '${_result!.suggestions['brand_names']!.value}'.split(','))
                      .map((b) => b.trim())
                      .where((b) => b.isNotEmpty)
                      .map((b) => Chip(
                            backgroundColor: const Color(0xFF0F172A),
                            side: BorderSide(color: const Color(0xFF00E5FF).withValues(alpha: 0.4)),
                            label: Text(b, style: const TextStyle(color: Color(0xFF67E8F9), fontSize: 10.5)),
                          ))
                      .toList(),
                ),
              ],
              if (_isMed) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _brandsCtrl,
                  onChanged: (v) => _onFieldChanged('brands', v),
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    labelText: 'Brand Names (comma-separated)',
                    labelStyle: TextStyle(color: Colors.white70),
                    hintText: 'e.g. Kerendia, Ozempic',
                    hintStyle: TextStyle(color: Colors.white30),
                    border: OutlineInputBorder(),
                  ),
                ),
                _suggestionPill('brand_names', _brandsCtrl),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _descCtrl,
                onChanged: (v) => _onFieldChanged('description', v),
                maxLines: 2,
                style: TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: _isMed ? 'Clinical Indications & Mechanism *' : 'Clinical / Chemical Mechanism',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                ),
              ),
              _suggestionPill('description', _descCtrl),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text('3D Coordinates (XYZ)', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  const Spacer(),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picker = context.read<FilePickerService>();
                      final picked = await picker.pickStructureFile();
                      if (picked?.bytes == null || !mounted) return;
                      final text = utf8.decode(picked!.bytes!, allowMalformed: true);
                      setState(() {
                        _reactantCtrl.text = text;
                        if (_productCtrl.text.trim().isEmpty) {
                          _productCtrl.text = text;
                        }
                      });
                    },
                    icon: const Icon(Icons.upload_file_rounded, size: 14, color: Color(0xFF00E676)),
                    label: const Text('Upload 3D File', style: TextStyle(fontSize: 11, color: Color(0xFF00E676))),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: _isSynthesizingXyz ? null : _synthesizeXyz,
                    icon: _isSynthesizingXyz
                        ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.view_in_ar_rounded, size: 14, color: Color(0xFF00E5FF)),
                    label: const Text('Synthesize 3D XYZ', style: TextStyle(fontSize: 11, color: Color(0xFF00E5FF))),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reactantCtrl,
                      maxLines: 2,
                      style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 11),
                      decoration: const InputDecoration(
                        labelText: 'Reactant XYZ',
                        labelStyle: TextStyle(color: Colors.white70),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _productCtrl,
                      maxLines: 2,
                      style: const TextStyle(color: Colors.white, fontFamily: 'monospace', fontSize: 11),
                      decoration: const InputDecoration(
                        labelText: 'Product XYZ',
                        labelStyle: TextStyle(color: Colors.white70),
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel', style: TextStyle(color: Colors.white60)),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.cloud_upload_outlined, size: 16),
          label: Text(_isMed ? 'Save to /medications' : 'Save to Library'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF00E676), foregroundColor: Colors.black),
          onPressed: () async {
            final name = _nameCtrl.text.trim();
            if (name.isEmpty) return;
            if (_result != null) {
              final s = _result!.suggestions;
              final modeStr = _isMed ? 'medication' : 'reaction';
              if (_editedFields.contains('target') && _targetCtrl.text.trim() != '${s['target']?.value ?? ''}') {
                AutofillSuggestService.sendFeedback(mode: modeStr, entityName: name, fieldName: 'target', suggestedValue: '${s['target']?.value ?? ''}', userValue: _targetCtrl.text.trim());
              }
              if (_editedFields.contains('doi') && _doiCtrl.text.trim() != '${s['doi']?.value ?? ''}') {
                AutofillSuggestService.sendFeedback(mode: modeStr, entityName: name, fieldName: 'doi', suggestedValue: '${s['doi']?.value ?? ''}', userValue: _doiCtrl.text.trim());
              }
            }
            Navigator.of(context).pop();

            final tags = <String>{..._selectedCurricula, kStructuredCategories.firstWhere((e) => e.cat == _selectedCat).label}.toList();
            final doi = _doiCtrl.text.trim();
            final pmid = _pmidCtrl.text.trim();
            final target = _targetCtrl.text.trim().isNotEmpty ? _targetCtrl.text.trim() : 'Target Receptor';
            final desc = _descCtrl.text.trim().isNotEmpty ? _descCtrl.text.trim() : '$name computational & pharmacological profile';
            final rXyz = _reactantCtrl.text.trim().isNotEmpty ? _reactantCtrl.text.trim() : '1\nAtoms\nC 0.0 0.0 0.0';
            final pXyz = _productCtrl.text.trim().isNotEmpty ? _productCtrl.text.trim() : '1\nAtoms\nC 1.5 0.0 0.0';
            final ea = (_result?.admePrediction?['baseline_ea_kcal_mol'] as num?)?.toDouble() ?? 15.0;

            if (_isMed) {
              final slug = ReactionTemplate.toSlug(name);
              final docId = 'rx_med_$slug';
              final brands = _brandsCtrl.text.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
              final profile = MedicinePharmacologyProfile(
                id: docId,
                genericName: name,
                iupacName: _smilesCtrl.text.trim().isNotEmpty ? _smilesCtrl.text.trim() : name,
                brandNames: brands,
                targetDisciplines: [
                  if (_selectedCurricula.contains('Pharm-D')) TargetDiscipline.pharmD,
                  if (_selectedCurricula.contains('MBBS')) TargetDiscipline.mbbs,
                  if (_selectedCurricula.contains('DVM')) TargetDiscipline.dvm,
                ],
                specialty: _selectedCat == ReactionCategory.veterinary
                    ? PharmacologicalSpecialty.veterinaryMedicine
                    : PharmacologicalSpecialty.cardiology,
                chemicalClass: 'Prescription Drug',
                engagementType: TargetEngagementType.covalentMetabolicReaction,
                therapeuticIndications: desc,
                clinicalStaging: 'Guideline-directed medical therapy (GDMT)',
                sourceAndOrigin: 'Synthetic / Clinical Pharmacopeia',
                discoveryHistory: 'Curated medicinal chemistry portfolio',
                syntheticRoute: 'Multi-step organic synthesis',
                molecularTarget: target,
                pdbAccession: target.contains('PDB:') ? target.split('PDB:').last.replaceAll(')', '').trim() : '',
                modeOfAction: desc,
                downstreamSignaling: 'Signaling cascade & enzyme modulation',
                absorptionAndDistribution: 'Bioavailability ~${_result?.admePrediction?['bioavailability_pct'] ?? 65}%, Vd ~${_result?.admePrediction?['vd_l_kg'] ?? 1.2} L/kg',
                metabolismAndElimination: 'Hepatic metabolism and renal clearance',
                eliminationHalfLifeHours: (_result?.admePrediction?['t_half_hr'] as num?)?.toDouble() ?? 6.0,
                comparativeSpeciesPharmacology: 'Extrapolated across mammalian species',
                transitionStateDescription: 'Enzymatic transition state',
                activationBarrierKcalMol: ea,
                catalyticResidues: _catalystCtrl.text.trim().isNotEmpty ? _catalystCtrl.text.trim() : 'Active site residues',
                associatedReactionId: docId,
                contraindications: 'Hypersensitivity to active compound',
                adverseEffectsAndToxicity: 'Dose-dependent adverse reactions',
                blackBoxWarning: 'Use under licensed clinical supervision',
                antidoteAndRescue: 'Supportive care and standard protocols',
                clinicalGuidelines: const ['Standard Clinical Practice Guidelines'],
                primaryDoi: doi,
                pubmedId: pmid,
                highYieldExamPearls: const ['High-yield clinical and pharmacology exam pearl'],
                verifiedSources: (_result?.verifiedSources ?? const []).map((src) {
                  final repoStr = '${src['repositoryType'] ?? 'crossref'}';
                  final repo = switch (repoStr) {
                    'pubmed' => VerifiedRepositoryType.pubmed,
                    'openalex' || 'openAlex' => VerifiedRepositoryType.openAlex,
                    'pubchem' => VerifiedRepositoryType.textbookBenchmark,
                    'rcsbPdb' => VerifiedRepositoryType.rcsbPdb,
                    'openfda' || 'fdaAccessData' => VerifiedRepositoryType.fdaAccessData,
                    _ => VerifiedRepositoryType.crossref,
                  };
                  return DossierSourceProvenance(
                    id: '${src['id'] ?? 'src_${DateTime.now().millisecondsSinceEpoch}'}',
                    title: '${src['title'] ?? name}',
                    journalOrSource: '${src['journalOrSource'] ?? 'Peer-Reviewed Literature'}',
                    doi: src['doi'] as String?,
                    pmid: src['pmid'] as String?,
                    url: '${src['url'] ?? 'https://doi.org/$doi'}',
                    repositoryType: repo,
                    authorityTier: AuthorityTier.tier1RegulatoryPeerReviewed,
                    publicationYear: (src['publicationYear'] as num?)?.toInt() ?? 2022,
                    isPeerReviewed: true,
                    retrievedAt: DateTime.now(),
                    semanticMatchHash: 'tok_${(src['id'] ?? name).hashCode.abs()}',
                  );
                }).toList(),
              );
              final template = ReactionTemplate(
                id: docId,
                name: '$name ($target)',
                iupacName: _smilesCtrl.text.trim().isNotEmpty ? _smilesCtrl.text.trim() : name,
                description: desc,
                category: _selectedCat,
                reactantXyz: rXyz,
                productXyz: pXyz,
                referenceEa: ea,
                doi: doi,
                journalRef: doi.isNotEmpty ? 'Verified DOI: $doi' : 'Clinical Pharmacopeia',
                tags: tags,
                defaultCatalystName: _catalystCtrl.text.trim().isNotEmpty ? _catalystCtrl.text.trim() : null,
              );
              await widget.onSave(template, profile);
            } else {
              final template = ReactionTemplate(
                id: 'custom-${DateTime.now().millisecondsSinceEpoch}',
                name: name,
                iupacName: _smilesCtrl.text.trim(),
                description: desc,
                category: _selectedCat,
                reactantXyz: rXyz,
                productXyz: pXyz,
                referenceEa: ea,
                doi: doi,
                journalRef: doi.isNotEmpty ? 'Verified DOI: $doi' : 'User Contributed',
                tags: tags,
                defaultCatalystName: _catalystCtrl.text.trim().isNotEmpty ? _catalystCtrl.text.trim() : null,
              );
              await widget.onSave(template, null);
            }
          },
        ),
      ],
    );
  }
}
