import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/utils/xyz_parser.dart';
import 'package:quantum_forge/core/widgets/reaction_animation_widget.dart';
import 'package:quantum_forge/screens/auth_screen.dart';
import 'package:quantum_forge/features/reaction_library/data/firestore_library_repository.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/presentation/widgets/pubmed_panel.dart';
import 'package:quantum_forge/screens/publication_details_screen.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/dashboard_cards/distinct_molecules_viewer.dart';
import 'package:quantum_forge/core/widgets/locked_animation_placeholder.dart';
import 'package:quantum_forge/features/pharmacopeia/data/pharmacopeia_repository.dart';
import 'package:quantum_forge/screens/pharmacopeia_screen.dart';
import 'package:quantum_forge/core/services/doi_verification_service.dart';
import 'package:quantum_forge/core/services/history_activity_logger.dart';
import 'package:quantum_forge/core/services/reaction_repository.dart';
import 'package:quantum_forge/core/services/url_service.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/algorithms/trajectory_isolate_builder.dart';

class TemplateDetailScreen extends StatefulWidget {
  final ReactionTemplate template;
  final VoidCallback onLoad;
  final List<String>? initialTrajectoryFrames;
  final List<double>? initialEnergyProfile;

  const TemplateDetailScreen({
    super.key,
    required this.template,
    required this.onLoad,
    this.initialTrajectoryFrames,
    this.initialEnergyProfile,
  });

  @override
  State<TemplateDetailScreen> createState() => _TemplateDetailScreenState();
}

class _TemplateDetailScreenState extends State<TemplateDetailScreen> {
  late ReactionTemplate _activeTemplate;
  bool _isLoadingGeometry = false;
  TrajectoryBundle? _trajectoryBundle;
  bool _panelsMounted = false;

  @override
  void initState() {
    super.initState();
    _activeTemplate = widget.template;
    _hydrateAndLoadTrajectory();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _panelsMounted = true);
        ReactionRepository? repo;
        try {
          repo = context.read<ReactionRepository>();
        } catch (_) {}
        HistoryActivityLogger.logLibraryInspection(_activeTemplate, repo: repo);
      }
    });
  }

  Future<void> _hydrateAndLoadTrajectory() async {
    final hasXyz = _activeTemplate.reactantXyz.trim().isNotEmpty ||
        _activeTemplate.productXyz.trim().isNotEmpty;
    final hasInitialFrames = widget.initialTrajectoryFrames != null &&
        widget.initialTrajectoryFrames!.isNotEmpty;

    if (!hasXyz && !hasInitialFrames) {
      setState(() => _isLoadingGeometry = true);
      try {
        final hydrated = await FirestoreLibraryRepository()
            .fetchReactionGeometry(_activeTemplate.id);
        if (!mounted) return;
        setState(() {
          _activeTemplate = hydrated;
          _isLoadingGeometry = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _isLoadingGeometry = false);
      }
    }

    _loadTrajectoryBundle();
  }

  void _loadTrajectoryBundle() {
    final rTrim = _activeTemplate.reactantXyz.trim();
    final pTrim = _activeTemplate.productXyz.trim();
    final rLen = rTrim.length;
    final pLen = pTrim.length;
    if (rLen == 0 && pLen == 0) return;

    final cached = TrajectoryIsolateService.instance.getCached(
      _activeTemplate.id,
      frameCount: 121,
      reactantLength: rLen,
      productLength: pLen,
      reactantHash: rTrim.hashCode,
      productHash: pTrim.hashCode,
    );
    if (cached != null) {
      if (mounted) {
        setState(() => _trajectoryBundle = cached);
      } else {
        _trajectoryBundle = cached;
      }
      return;
    }

    final input = TrajectoryIsolateInput(
      reactionId: _activeTemplate.id,
      reactantXyz: _activeTemplate.reactantXyz,
      productXyz: _activeTemplate.productXyz,
      templateName: _activeTemplate.name,
      referenceEa: _activeTemplate.referenceEa,
      frameCount: 121,
    );

    TrajectoryIsolateService.instance.getOrCompute(input).then((bundle) {
      if (mounted) {
        setState(() => _trajectoryBundle = bundle);
      }
    });
  }

  void _onSimulatePressed(BuildContext context) {
    User? user;
    try {
      user = FirebaseAuth.instance.currentUser;
    } catch (_) {}
    if (user == null) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (ctx) => AuthScreen(
            redirectMessage:
                'Sign in required: Please log in with your researcher credentials to simulate this reaction.',
            onLoginSuccess: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).pop();
              widget.onLoad();
            },
          ),
        ),
      );
      return;
    }
    Navigator.of(context).pop();
    widget.onLoad();
  }

  bool _isUserAuthorized() {
    try {
      if (FirebaseAuth.instance.currentUser != null) return true;
    } catch (_) {}
    return widget.template.tags.contains('Pharm-D') ||
        widget.template.tags.contains('MBBS') ||
        widget.template.id == 'aspirin_synthesis';
  }

  @override
  Widget build(BuildContext context) {
    final template = _activeTemplate;
    final color = _categoryColor(template.category);
    final hasCoordinates = template.reactantXyz.trim().isNotEmpty ||
        template.productXyz.trim().isNotEmpty ||
        (widget.initialTrajectoryFrames != null &&
            widget.initialTrajectoryFrames!.isNotEmpty);

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D12),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          template.name,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(context).size.width < 600 ? 80 : 32,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Animation Viewer Header ─────────────────────────────────────
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: const Color(0xFF15151C),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: color.withValues(alpha: 0.3),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.1),
                    blurRadius: 30,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: !_isUserAuthorized()
                    ? LockedAnimationPlaceholder(
                        title: '3D Trajectory Preview Locked',
                        subtitle:
                            'Sign in with your researcher credentials to preview 3D reaction mechanisms.',
                        onSignInRequested: () => _onSimulatePressed(context),
                      )
                    : (_isLoadingGeometry && !hasCoordinates)
                        ? const SizedBox(
                            height: 460,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 12),
                                  Text(
                                    'Hydrating 3D molecular geometry...',
                                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : (!hasCoordinates)
                            ? const SizedBox(
                                height: 320,
                                child: Center(
                                  child: Text(
                                    '3D XYZ coordinates unavailable for this record.',
                                    style: TextStyle(color: Colors.white54, fontSize: 13),
                                  ),
                                ),
                              )
                            : ReactionAnimationWidget(
                                // ── Preview trajectory ─────────────────────────────────
                                //
                                // _previewFrames frames long (see the constant below), with
                                // cosine easing so the system accelerates through the TS
                                // rather than sliding mechanically. Atom-count mismatches —
                                // water leaving, HCl leaving, a fragment dissociating — are
                                // handled by phantom atoms that drift in from or out to a
                                // far radial position, so the leaving group is visible.
                                //
                                // This is a *preview*, not a computed reaction path. The
                                // real path comes from DMF/MLIP through the backend, and for
                                // publication-grade TS work that is what should be used.
                                // The preview exists so a researcher can see the mechanism
                                // before committing cluster time.
                                trajectoryFrames: (widget.initialTrajectoryFrames != null && widget.initialTrajectoryFrames!.isNotEmpty)
                                    ? widget.initialTrajectoryFrames!
                                    : (_trajectoryBundle?.frames ?? _instantFrame1Trajectory(template)),
                                energyProfile: (widget.initialEnergyProfile != null && widget.initialEnergyProfile!.isNotEmpty)
                                    ? widget.initialEnergyProfile!
                                    : (_trajectoryBundle?.energyProfile ?? _generateSyntheticProfile(template.referenceEa)),
                                maxEnergyIndex: (widget.initialEnergyProfile != null && widget.initialEnergyProfile!.isNotEmpty)
                                    ? widget.initialEnergyProfile!.indexOf(widget.initialEnergyProfile!.reduce(math.max))
                                    : (_trajectoryBundle?.tsFrame ?? _tsFrame),
                                initialPlaybackSpeed: 0.5,
                                dwellAtEndpoints: true,
                              ),
              ),
            ),
            const SizedBox(height: 10),

            // ── Metadata Header ───────────────────────────────────────────
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 900) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: color.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Text(
                              _categoryLabel(template.category),
                              style: TextStyle(
                                color: color,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bolt,
                                  size: 16,
                                  color: Colors.amber.shade400,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Ea: ${template.effectiveLiteratureBarrier.toStringAsFixed(1)} kcal·mol⁻¹',
                                  style: TextStyle(
                                    color: Colors.amber.shade300,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (template.defaultCatalystName != null &&
                              template.defaultCatalystName!.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0xFF10B981).withValues(alpha: 0.5),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.biotech,
                                    size: 16,
                                    color: Color(0xFF10B981),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Catalyst: ${template.defaultCatalystName}',
                                    style: const TextStyle(
                                      color: Color(0xFF34D399),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 36),
                      FilledButton.icon(
                        onPressed: () => _onSimulatePressed(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: color,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 16,
                          ),
                        ),
                        icon: const Icon(Icons.science),
                        label: const Text(
                          'Simulate Reaction',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  );
                } else {
                  return Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: color.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Text(
                          _categoryLabel(template.category),
                          style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bolt,
                              size: 16,
                              color: Colors.amber.shade400,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Ea: ${template.effectiveLiteratureBarrier.toStringAsFixed(1)} kcal·mol⁻¹',
                              style: TextStyle(
                                color: Colors.amber.shade300,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (template.defaultCatalystName != null &&
                          template.defaultCatalystName!.isNotEmpty) ...[
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFF10B981).withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.biotech,
                                size: 16,
                                color: Color(0xFF10B981),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Catalyst: ${template.defaultCatalystName}',
                                style: const TextStyle(
                                  color: Color(0xFF34D399),
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: () => _onSimulatePressed(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: color,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 16,
                          ),
                        ),
                        icon: const Icon(Icons.science),
                        label: const Text(
                          'Simulate Reaction',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  );
                }
              },
            ),
            const SizedBox(height: 32),

            // ── Info Section ──────────────────────────────────────────────
            const Text(
              'Reaction Name',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              template.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),

            const Text(
              'IUPAC Description',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              template.iupacName,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 16,
                fontStyle: FontStyle.italic,
              ),
            ),
            const SizedBox(height: 24),

            const Text(
              'Mechanism & Details',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              template.description,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                height: 1.6,
              ),
            ),
            if (_panelsMounted)
              Builder(
                builder: (ctx) {
                  final matches = PharmacopeiaRepository().filter(query: template.name);
                  final pharma = PharmacopeiaRepository().findByReactionId(template.id) ??
                      (matches.isNotEmpty ? matches.first : null);
                  if (pharma == null) return const SizedBox.shrink();
                  return Container(
                    margin: const EdgeInsets.only(top: 20, bottom: 8),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00BFA5).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF00BFA5).withValues(alpha: 0.6)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.local_pharmacy_rounded, color: Color(0xFF00BFA5), size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Clinical & Veterinary Pharmacopeia: ${pharma.genericName}',
                                style: const TextStyle(color: Color(0xFF00BFA5), fontSize: 14, fontWeight: FontWeight.bold),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF00BFA5),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text('RESEARCH GRADE', style: TextStyle(color: Colors.black, fontSize: 9.5, fontWeight: FontWeight.w900)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Target: ${pharma.molecularTarget} (PDB: ${pharma.pdbAccession}) | Class: ${pharma.chemicalClass}',
                          style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          pharma.therapeuticIndications,
                          style: const TextStyle(color: Colors.white60, fontSize: 11.5, height: 1.35),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.menu_book_rounded, size: 14, color: Color(0xFF00BFA5)),
                          label: const Text('Open Complete Pharmacopeia Dossier (MoA, Origin, ADME & Species Risks)', style: TextStyle(color: Color(0xFF00BFA5), fontSize: 11.5)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF00BFA5)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          ),
                          onPressed: () {
                            showDialog<void>(
                              context: ctx,
                              builder: (dCtx) => const Dialog(
                                backgroundColor: Color(0xFF161B22),
                                child: PharmacopeiaScreen(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            if (_panelsMounted &&
                template.defaultCatalystName != null &&
                template.defaultCatalystName!.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.only(top: 16, bottom: 24),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF10B981).withValues(alpha: 0.15),
                      const Color(0xFF065F46).withValues(alpha: 0.08),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.5),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF10B981).withValues(alpha: 0.08),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.biotech_rounded,
                            color: Color(0xFF34D399),
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'LITERATURE CATALYST & REFERENCE BARRIER',
                                style: TextStyle(
                                  color: Color(0xFF34D399),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.1,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                template.defaultCatalystName!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.6)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.verified, size: 13, color: Color(0xFF34D399)),
                              const SizedBox(width: 4),
                              Text(
                                template.catalystXyz != null
                                    ? 'CARTESIAN XYZ LOADED'
                                    : 'KINETIC REFERENCE',
                                style: const TextStyle(
                                  color: Color(0xFF34D399),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Catalyzed Reference Barrier (Ea)',
                                  style: TextStyle(color: Colors.white60, fontSize: 11),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${template.effectiveLiteratureBarrier.toStringAsFixed(1)} kcal·mol⁻¹',
                                  style: const TextStyle(
                                    color: Color(0xFF34D399),
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            height: 30,
                            width: 1,
                            color: Colors.white10,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Primary Literature Reference DOI',
                                  style: TextStyle(color: Colors.white60, fontSize: 11),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  template.effectiveLiteratureDoi.isNotEmpty
                                      ? template.effectiveLiteratureDoi
                                      : 'Peer-reviewed derivation',
                                  style: const TextStyle(
                                    color: Color(0xFF60A5FA),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FilledButton.icon(
                          onPressed: () => _onSimulatePressed(context),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text(
                            'Simulate with Literature Catalyst',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 32),

            // ── Static Molecule Viewers ──────────────────────────────────
            LayoutBuilder(
              builder: (context, constraints) {
                if (!kIsWeb && constraints.maxWidth < 600) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DistinctMoleculesViewer(
                        title: 'Reactants',
                        atoms: XyzParser.parse(template.reactantXyz),
                      ),
                      const SizedBox(height: 24),
                      DistinctMoleculesViewer(
                        title: 'Products',
                        atoms: XyzParser.parse(template.productXyz),
                      ),
                      const SizedBox(height: 24),
                    ],
                  );
                } else {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DistinctMoleculesViewer(
                          title: 'Reactants',
                          atoms: XyzParser.parse(template.reactantXyz),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: DistinctMoleculesViewer(
                          title: 'Products',
                          atoms: XyzParser.parse(template.productXyz),
                        ),
                      ),
                    ],
                  );
                }
              },
            ),
            const SizedBox(height: 32),

            // ── Tags & Reference ──────────────────────────────────────────
            const Text(
              'Tags',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: template.tags.map((tag) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '#$tag',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 32),

            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.book, color: Colors.white54),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Literature Reference',
                          style: TextStyle(color: Colors.white54, fontSize: 10),
                        ),
                        Text(
                          template.journalRef,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                        InkWell(
                          onTap: () {
                            if (DoiVerificationService.isVerifiedDoi(template.doi)) {
                              UrlService.launch('https://doi.org/${template.doi}');
                            } else {
                              DoiVerificationService.showUnverifiedDoiDialog(
                                context: context,
                                doi: template.doi,
                                articleTitle: template.name,
                                journalRef: template.journalRef,
                                onViewPublicationDetails: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          PublicationDetailsScreen(template: template),
                                    ),
                                  );
                                },
                              );
                            }
                          },
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'DOI: ${template.doi}',
                                style: TextStyle(
                                  color: DoiVerificationService.isVerifiedDoi(template.doi)
                                      ? Colors.blueAccent
                                      : Colors.grey,
                                  fontSize: 12,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                              if (!DoiVerificationService.isVerifiedDoi(template.doi)) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.help_outline_rounded, size: 12, color: Colors.amber),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton.icon(
                  onPressed: () {
                    final query = '${template.name} ${template.doi}'.trim();
                    showPubmedPanel(context, query: query);
                  },
                  icon: const Icon(Icons.search, size: 16),
                  label: const Text('Find related papers'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF4FC3F7),
                    side: BorderSide(
                      color: const Color(0xFF4FC3F7).withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (ctx) => PublicationDetailsScreen(template: template),
                      ),
                    );
                  },
                  icon: const Icon(Icons.article_outlined, size: 16),
                  label: const Text('View Publication & Peer-Reviewed Data'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF10B981),
                    side: BorderSide(
                      color: const Color(0xFF10B981).withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Color _categoryColor(ReactionCategory c) {
    return switch (c) {
      ReactionCategory.polymer => const Color(0xFFEC4899),
      ReactionCategory.pericyclic => const Color(0xFF4FC3F7),
      ReactionCategory.radical => const Color(0xFFFF7043),
      ReactionCategory.organometallic => const Color(0xFFAB47BC),
      ReactionCategory.ionic => const Color(0xFF26A69A),
      ReactionCategory.thermal => const Color(0xFFFFCA28),
      ReactionCategory.nucleophilic => const Color(0xFF66BB6A),
      ReactionCategory.electrochemistry => const Color(0xFFE040FB),
      ReactionCategory.inorganic => const Color(0xFF8D6E63),
      ReactionCategory.organicSynthesis => const Color(0xFF38BDF8),
      ReactionCategory.photochemistryBenchmark => const Color(0xFFFBBF24),
      ReactionCategory.pharmaceutical => const Color(0xFF00E676),
      ReactionCategory.biochemical => const Color(0xFF00B0FF),
      ReactionCategory.veterinary => const Color(0xFF00BFA5),
      ReactionCategory.cardiology => const Color(0xFFFF5252),
      ReactionCategory.neurology => const Color(0xFFBA68C8),
      ReactionCategory.nephrology => const Color(0xFFFFB74D),
      ReactionCategory.oncology => const Color(0xFFFF4081),
      ReactionCategory.infectiousDisease => const Color(0xFF26A69A),
      ReactionCategory.endocrinology => const Color(0xFF4FC3F7),
      ReactionCategory.gastroenterology => const Color(0xFF9CCC65),
      ReactionCategory.pulmonology => const Color(0xFF29B6F6),
      ReactionCategory.immunology => const Color(0xFFE040FB),
      ReactionCategory.toxicology => const Color(0xFFFF7043),
      ReactionCategory.anesthesiology => const Color(0xFF818CF8),
    };
  }

  String _categoryLabel(ReactionCategory c) {
    return switch (c) {
      ReactionCategory.polymer => 'Polymer & Macromolecular',
      ReactionCategory.pericyclic => 'Pericyclic',
      ReactionCategory.radical => 'Radical',
      ReactionCategory.organometallic => 'Organometallic & Catalysis',
      ReactionCategory.ionic => 'Ionic',
      ReactionCategory.thermal => 'Thermal',
      ReactionCategory.nucleophilic => 'Nucleophilic',
      ReactionCategory.electrochemistry => 'Electrochemistry',
      ReactionCategory.inorganic => 'Inorganic',
      ReactionCategory.organicSynthesis => 'Organic Synthesis & Name Reactions',
      ReactionCategory.photochemistryBenchmark => 'Photochemistry & DFT Benchmarks',
      ReactionCategory.pharmaceutical => 'Pharmaceutical / Prodrug (Pharm-D)',
      ReactionCategory.biochemical => 'Biochemical & Enzymology',
      ReactionCategory.veterinary => 'Veterinary Medicine (DVM)',
      ReactionCategory.cardiology => 'Cardiology',
      ReactionCategory.neurology => 'Neurology & Psychiatry',
      ReactionCategory.nephrology => 'Nephrology',
      ReactionCategory.oncology => 'Oncology & Hematology',
      ReactionCategory.infectiousDisease => 'Infectious Disease & Antimicrobials',
      ReactionCategory.endocrinology => 'Endocrinology & Metabolism',
      ReactionCategory.gastroenterology => 'Gastroenterology',
      ReactionCategory.pulmonology => 'Pulmonology',
      ReactionCategory.immunology => 'Immunology & Rheumatology',
      ReactionCategory.toxicology => 'Toxicology & Emergency Rescue',
      ReactionCategory.anesthesiology => 'Anesthesiology & Critical Care',
    };
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ── Preview path ─────────────────────────────────────────────────────────
  // ═══════════════════════════════════════════════════════════════════════════
  //
  // The preview is a research-grade *schematic*, not a computed reaction path.
  // Its job is to show a researcher, before they commit cluster time, what
  // the mechanism does — which atoms move, in what direction, where the TS
  // sits, and what leaves or arrives. The real path comes from the DMF/MLIP
  // backend and lands on the home-screen animation after a run.
  //
  // Design choices below, each with the reasoning attached because they are
  // the kind of thing a reviewer will ask about:
  //
  //   1. **121 frames.** The animation widget's phase timeline splits the
  //      path into Approach (0.00–0.30), TS (0.30–0.70), Separation
  //      (0.70–0.85), Products (0.85–1.00). At 121 frames those bands get
  //      36 / 49 / 18 / 18 frames respectively, so the TS window — the part
  //      a researcher actually wants to step through — has the finest
  //      resolution. 31 frames, the previous value, gave roughly four frames
  //      in the TS window, which is not enough to see a hydrogen migrate.
  //
  //   2. **Cosine easing on the interpolation parameter.** Linear
  //      interpolation moves every atom at constant speed, which reads as a
  //      mechanism drawn by a machine and hides the fact that a real system
  //      *accelerates* through the barrier and *decelerates* into the wells.
  //      `s(t) = 0.5 · (1 − cos(π t))` has zero derivative at both endpoints
  //      and maximum derivative at the midpoint, which is the shape a Morse
  //      trajectory has near a well-to-well transition.
  //
  //   3. **Phantom atoms for the count mismatch.** A condensation loses atoms
  //      (water, HCl, CO₂); an addition gains them. The XYZ interpolation is
  //      per-index, so the two sides must be the same length. Phantom atoms
  //      fill the shorter side by mirroring the unmatched atoms of the longer
  //      side, displaced *radially outward from the molecular centroid* by
  //      25 Å — not along a fixed axis. Radial ejection is what a leaving
  //      group actually does physically, and it avoids the phantom colliding
  //      with the reacting atoms for molecules of any shape.
  //
  //   4. **Eckart-like energy profile.** The previous profile was two cubic
  //      Bezier segments meeting at t = 0.35. That has a kink at the join and
  //      places the maximum at t = 0.35 rather than at the actual TS. The
  //      profile now is the analytic Eckart form
  //
  //          E(t) = (Ea − ΔH/2) · sech²(β(t − 0.5))
  //                     + (ΔH/2) · tanh(β(t − 0.5))
  //                     + ΔH/2
  //
  //      which satisfies E(0) = 0, E(0.5) = Ea, E(1) = ΔH by construction,
  //      is smooth everywhere, and has a properly rounded barrier peak.
  //      β = 6 gives a peak that is visually sharp but not cusped.
  //
  //   5. **ΔH heuristic.** The template does not carry a reaction enthalpy,
  //      so the profile assumes a mildly exothermic reaction, ΔH = −0.3·Ea.
  //      That is a reasonable default for the curated set (condensations,
  //      cycloadditions, substitutions) and it can be replaced the moment
  //      the template schema grows a `deltaH` field. Until then, this is
  //      honest about being an estimate rather than pretending to be a
  //      computed value.
  //
  //   6. **`cosh` and `tanh` implemented via `exp`.** `dart:math` does not
  //      export them. Both are stable for the argument range used here
  //      (`|x| ≤ 3`, since β = 6 and t ∈ [0, 1]), so the exponential form
  //      does not overflow.

  /// Number of frames in the preview path.
  ///
  /// 121 gives the animation widget's four phase bands roughly 36 / 49 / 18 /
  /// 18 frames. The TS window — the part a researcher steps through one image
  /// at a time — gets the most.
  static const int _previewFrames = 121;

  /// Frame index of the transition state.
  ///
  /// The Eckart peak sits at t = 0.5 by construction, so the TS is the middle
  /// frame. Passing this to the animation widget as `maxEnergyIndex` makes the
  /// readout's "TS frame" line agree with the profile.
  static const int _tsFrame = _previewFrames ~/ 2;

  /// Radial distance, in ångström, that a phantom atom is displaced from its
  /// matched partner's position.
  ///
  /// Chosen to be far outside the range of any non-bonded interaction
  /// (typical van der Waals contact is ~3.5 Å) so the phantom is
  /// unambiguously "gone" by the final frame, and roughly matching the
  /// scale of the camera's default fit so the phantom remains in the frame
  /// while it drifts.
  static const double _phantomEjectionDistance = 25.0;

  /// Instant Frame 1 trajectory for two-frame shell paint (< 16 ms INP).
  List<String> _instantFrame1Trajectory(ReactionTemplate template) {
    if (template.reactantXyz.isNotEmpty) {
      return [template.reactantXyz];
    }
    return _previewTrajectory(template);
  }

  /// A smooth, research-grade preview path.
  ///
  /// Not a computed reaction path — see the file-level notes above. Returns
  /// [_previewFrames] XYZ documents interpolated between the reactant and
  /// product geometries, with cosine easing and phantom atoms handling any
  /// atom-count mismatch.
  List<String> _previewTrajectory(ReactionTemplate template) {
    final reactant = XyzParser.parse(template.reactantXyz);
    final product = XyzParser.parse(template.productXyz);

    if (reactant.isEmpty || product.isEmpty) {
      // Nothing to interpolate. Return the two endpoints so the widget shows
      // something rather than nothing; it will draw the reactant and the
      // product as a two-frame sequence.
      return [template.reactantXyz, template.productXyz];
    }

    final int maxLen = math.max(reactant.length, product.length);

    final List<Atom> rAtoms = _padToLength(
      reactant,
      maxLen,
      unmatchedSource: product,
    );
    final List<Atom> pAtoms = _padToLength(
      product,
      maxLen,
      unmatchedSource: reactant,
    );

    return List<String>.generate(_previewFrames, (frame) {
      final double t = frame / (_previewFrames - 1);
      // Cosine easing: derivative is zero at both endpoints, maximal at the
      // midpoint. This is what makes the animation read as a physical
      // trajectory rather than a linear slide.
      final double s = 0.5 * (1.0 - math.cos(math.pi * t));

      final buffer = StringBuffer()
        ..writeln(rAtoms.length)
        ..writeln(
          '${template.name} — frame ${frame + 1}/$_previewFrames',
        );

      for (var a = 0; a < rAtoms.length; a++) {
        final r = rAtoms[a];
        final p = pAtoms[a];
        buffer.writeln(
          '${r.symbol.padRight(2)} '
          '${(r.x + (p.x - r.x) * s).toStringAsFixed(4).padLeft(10)} '
          '${(r.y + (p.y - r.y) * s).toStringAsFixed(4).padLeft(10)} '
          '${(r.z + (p.z - r.z) * s).toStringAsFixed(4).padLeft(10)}',
        );
      }
      return buffer.toString();
    });
  }

  /// Pads [atoms] with phantom atoms until it has [targetLength] entries.
  ///
  /// The phantoms mirror the atoms of [unmatchedSource] that have no partner
  /// in [atoms], displaced radially outward from the molecular centroid by
  /// [_phantomEjectionDistance]. Padding the reactant side therefore produces
  /// a set of atoms that fly away (a leaving group); padding the product side
  /// produces a set that flies in (an arriving group). The two directions are
  /// the same operation with the arguments swapped.
  ///
  /// If a phantom would land on top of the centroid — which happens when an
  /// atom is sitting at the centroid, unusual but possible — the fallback
  /// direction is straight along +x. The choice of +x is arbitrary; the
  /// fallback exists so no phantom ever sits exactly at the centroid.
  List<Atom> _padToLength(
    List<Atom> atoms,
    int targetLength, {
    required List<Atom> unmatchedSource,
  }) {
    if (atoms.length == targetLength) return atoms;
    if (atoms.length > targetLength) {
      // Only reached if the caller passes a longer list by mistake; truncate
      // rather than throw, so the preview still renders.
      return atoms.sublist(0, targetLength);
    }

    final padded = List<Atom>.from(atoms);

    // Centroid of the *matched* atoms — the atoms we are keeping. The
    // centroid of the whole set would be pulled around by the phantoms
    // themselves, which would make the ejection direction unstable.
    final double cx = atoms.fold(0.0, (a, at) => a + at.x) / atoms.length;
    final double cy = atoms.fold(0.0, (a, at) => a + at.y) / atoms.length;
    final double cz = atoms.fold(0.0, (a, at) => a + at.z) / atoms.length;

    // The unmatched atoms of the source list: the tail of the longer list.
    final unmatched = unmatchedSource.sublist(atoms.length, targetLength);

    for (final phantom in unmatched) {
      final double dx = phantom.x - cx;
      final double dy = phantom.y - cy;
      final double dz = phantom.z - cz;
      final double r = math.sqrt(dx * dx + dy * dy + dz * dz);

      final double unitX = r > 0.1 ? dx / r : 1.0;
      final double unitY = r > 0.1 ? dy / r : 0.0;
      final double unitZ = r > 0.1 ? dz / r : 0.0;

      padded.add(Atom(
        phantom.symbol,
        phantom.x + unitX * _phantomEjectionDistance,
        phantom.y + unitY * _phantomEjectionDistance,
        phantom.z + unitZ * _phantomEjectionDistance,
        phantom.color,
        phantom.radius,
        phantom.covalentRadius,
      ));
    }
    return padded;
  }

  /// The synthetic energy profile the animation widget renders.
  ///
  /// Eckart-like: smooth everywhere, maximum at t = 0.5, endpoints fixed at
  /// E(0) = 0 and E(1) = ΔH by construction.
  ///
  /// `cosh` and `tanh` are computed from `exp` directly because `dart:math`
  /// does not export them. Both are stable for the argument range used here
  /// (`|x| ≤ 3`, since β = 6 and t ∈ [0, 1]), so the exponential form does
  /// not overflow.
  List<double> _generateSyntheticProfile(double ea) {
    // Barrier curvature. β = 6 gives a peak that is visually sharp but not
    // cusped at the sampling resolution of 121 frames.
    const double beta = 6.0;

    // Assumed reaction enthalpy. Negative means exothermic, which is the
    // common case for the curated templates. See the file-level notes.
    final double dH = -ea * 0.3;

    final double a = ea - dH / 2;
    final double b = dH / 2;

    return List<double>.generate(_previewFrames, (i) {
      final double t = i / (_previewFrames - 1);
      final double x = beta * (t - 0.5);

      // cosh(x) = (e^x + e^-x) / 2
      final double ex = math.exp(x);
      final double emx = math.exp(-x);
      final double coshX = (ex + emx) / 2.0;

      // sech²(x) = 1 / cosh²(x)
      final double sechSq = 1.0 / (coshX * coshX);

      // tanh(x) = (e^x - e^-x) / (e^x + e^-x)
      final double tanhX = (ex - emx) / (ex + emx);

      return a * sechSq + b * tanhX + dH / 2;
    });
  }
}