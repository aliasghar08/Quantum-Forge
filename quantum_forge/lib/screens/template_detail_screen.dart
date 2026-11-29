import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/utils/xyz_parser.dart';
import 'package:quantum_forge/core/simulations/reaction_md_simulation_view.dart';
import 'package:quantum_forge/screens/auth_screen.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/presentation/widgets/pubmed_panel.dart';
import 'package:quantum_forge/screens/publication_details_screen.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/dashboard_cards/distinct_molecules_viewer.dart';
import 'package:quantum_forge/features/pharmacopeia/data/pharmacopeia_repository.dart';
import 'package:quantum_forge/screens/pharmacopeia_screen.dart';
import 'package:quantum_forge/core/services/doi_verification_service.dart';
import 'package:quantum_forge/core/services/url_service.dart';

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
  bool _panelsMounted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _panelsMounted = true);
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
    final template = widget.template;
    final color = _categoryColor(template.category);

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
          MediaQuery.sizeOf(context).width < 600 ? 80 : 32,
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
              child: ReactionMdSimulationView.fromTemplate(
                template: template,
                isUserSignedIn: _isUserAuthorized(),
                onSignInRequested: () => _onSimulatePressed(context),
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
      ReactionCategory.pharmaceutical => const Color(0xFF00E676),
      ReactionCategory.biochemical => const Color(0xFF00B0FF),
      ReactionCategory.veterinary => const Color(0xFF00BFA5),
    };
  }

  String _categoryLabel(ReactionCategory c) {
    return switch (c) {
      ReactionCategory.polymer => 'Polymer Chemistry',
      ReactionCategory.pericyclic => 'Pericyclic',
      ReactionCategory.radical => 'Radical',
      ReactionCategory.organometallic => 'Organometallic',
      ReactionCategory.ionic => 'Ionic',
      ReactionCategory.thermal => 'Thermal',
      ReactionCategory.nucleophilic => 'Nucleophilic',
      ReactionCategory.electrochemistry => 'Electrochemistry',
      ReactionCategory.inorganic => 'Inorganic',
      ReactionCategory.pharmaceutical => 'Pharmaceutical (Pharm-D)',
      ReactionCategory.biochemical => 'Biochemical (MBBS)',
      ReactionCategory.veterinary => 'Veterinary Medicine (DVM)',
    };
  }
}