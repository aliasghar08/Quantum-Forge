// ============================================================================
// Reaction Card Widget — displays a template in the library browser
// Overflow-safe: no Expanded inside unbounded Column. All text is clamped.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:quantum_forge/screens/auth_screen.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/screens/template_detail_screen.dart';
import 'package:quantum_forge/core/widgets/glass_container.dart';
import 'package:quantum_forge/features/reaction_library/data/firestore_library_repository.dart';

class ReactionCardWidget extends StatefulWidget {
  final ReactionTemplate template;
  final VoidCallback onLoad;
  final VoidCallback? onDelete;
  final VoidCallback? onTap;
  final Widget? trailingBadge;
  final List<String>? trajectoryFrames;
  final List<double>? energyProfile;

  const ReactionCardWidget({
    super.key,
    required this.template,
    required this.onLoad,
    this.onDelete,
    this.onTap,
    this.trailingBadge,
    this.trajectoryFrames,
    this.energyProfile,
  });

  static Color categoryColor(ReactionCategory c) {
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

  static String categoryLabel(ReactionCategory c) {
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

  @override
  State<ReactionCardWidget> createState() => _ReactionCardWidgetState();
}

class _ReactionCardWidgetState extends State<ReactionCardWidget> {
  bool _isHovered = false;

  void _prefetchGeometry() {
    if (widget.template.reactantXyz.isEmpty) {
      FirestoreLibraryRepository().fetchReactionGeometry(widget.template.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final template = widget.template;
    final color = ReactionCardWidget.categoryColor(template.category);

    final isMobile = MediaQuery.sizeOf(context).width < 600;

    return MouseRegion(
      onEnter: (_) {
        _prefetchGeometry();
        setState(() => _isHovered = true);
      },
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _isHovered ? -8.0 : 0, 0),
        child: GlassContainer(
          color: color,
          opacity: _isHovered ? 0.08 : 0.04,
          blur: 16.0,
          border: Border.all(
            color: color.withValues(alpha: _isHovered ? 0.5 : 0.2), 
            width: 1.2
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: _isHovered ? 0.25 : 0.08),
              blurRadius: _isHovered ? 24.0 : 12.0,
              spreadRadius: _isHovered ? 0 : -2,
              offset: Offset(0, _isHovered ? 12 : 6),
            ),
          ],
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTapDown: (_) => _prefetchGeometry(),
              onTap: () {
                if (widget.onTap != null) {
                  widget.onTap!();
                  return;
                }
                User? user;
                try {
                  user = FirebaseAuth.instance.currentUser;
                } catch (_) {}
                if (user == null) {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (ctx) => AuthScreen(
                        redirectMessage:
                            'Sign in required: Please log in with your researcher credentials to access reaction details, 3D coordinates, and simulations.',
                        onLoginSuccess: () {
                          Navigator.of(ctx).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (context) => TemplateDetailScreen(
                                template: template,
                                onLoad: widget.onLoad,
                                initialTrajectoryFrames: widget.trajectoryFrames,
                                initialEnergyProfile: widget.energyProfile,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  );
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => TemplateDetailScreen(
                      template: template,
                      onLoad: widget.onLoad,
                      initialTrajectoryFrames: widget.trajectoryFrames,
                      initialEnergyProfile: widget.energyProfile,
                    ),
                  ),
                );
              },
              hoverColor: color.withValues(alpha: 0.05),
              splashColor: color.withValues(alpha: 0.1),
              highlightColor: Colors.transparent,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isMobile ? 12 : 16,
                  vertical: isMobile ? 8 : 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    // ── Top row: category chip + Ea badge ──────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Category chip
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: color.withValues(alpha: 0.5)),
                            ),
                            child: Text(
                              ReactionCardWidget.categoryLabel(template.category),
                              style: TextStyle(
                                  color: color, fontSize: 10, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Ea badge / trailing badge
                        if (widget.trailingBadge != null)
                          widget.trailingBadge!
                        else if (template.effectiveLiteratureBarrier > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.bolt, size: 12, color: Colors.amber.shade300),
                              const SizedBox(width: 3),
                              Text(
                                '${template.effectiveLiteratureBarrier.toStringAsFixed(1)} kcal·mol⁻¹',
                                style: TextStyle(
                                    color: Colors.amber.shade200,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600),
                              ),
                            ]),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.cloud_outlined, size: 12, color: Colors.blue.shade300),
                              const SizedBox(width: 3),
                              Text(
                                'CLOUD',
                                style: TextStyle(
                                    color: Colors.blue.shade200,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600),
                              ),
                            ]),
                          ),
                      ],
                    ),
                    SizedBox(height: isMobile ? 4 : 12),

                    // ── Reaction name ───────────────────────────────────────────────
                    Text(
                      template.name,
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: isMobile ? 14 : 15,
                          fontWeight: FontWeight.bold),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),

                    // ── IUPAC name ──────────────────────────────────────────────────
                    Text(
                      template.iupacName,
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontSize: 10,
                          fontStyle: FontStyle.italic),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (template.defaultCatalystName != null &&
                        template.defaultCatalystName!.isNotEmpty) ...[
                      SizedBox(height: isMobile ? 3 : 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: const Color(0xFF10B981).withValues(alpha: 0.35),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.biotech, size: 11, color: Color(0xFF10B981)),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                'Cat: ${template.defaultCatalystName}',
                                style: const TextStyle(
                                  color: Color(0xFF34D399),
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    SizedBox(height: isMobile ? 4 : 10),

                    // ── Description (Expanded to push footer down) ───────────────────
                    Expanded(
                      child: Text(
                        template.description,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.68),
                            fontSize: isMobile ? 11 : 12,
                            height: 1.4),
                        maxLines: isMobile ? 2 : 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(height: isMobile ? 6 : 10),

                    // ── Refined Tags: Record Type (Medication vs Reaction) + Subfield + Academic + Mechanism ──
                    Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      children: [
                        // 0. Prominent Leading Record Type Badge (💊 Medication vs ⚗️ Reaction)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: (template.isMedication
                                    ? const Color(0xFF00E676)
                                    : const Color(0xFF00E5FF))
                                .withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: (template.isMedication
                                      ? const Color(0xFF00E676)
                                      : const Color(0xFF00E5FF))
                                  .withValues(alpha: 0.5),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                template.isMedication ? '💊' : '⚗️',
                                style: const TextStyle(fontSize: 8),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                template.recordTypeLabel,
                                style: TextStyle(
                                  color: template.isMedication
                                      ? const Color(0xFF00E676)
                                      : const Color(0xFF00E5FF),
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // 1. Primary Subfield Tag (Cardiology, Neurology, Nephrology, etc.)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: template.subfieldColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: template.subfieldColor.withValues(alpha: 0.45),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            template.subfieldWithIcon,
                            style: TextStyle(
                              color: template.subfieldColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),

                        // 2. Academic Curriculum Badges (MBBS, Pharm-D, DVM)
                        ...template.academicTrackBadges.map((badge) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: badge.color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: badge.color.withValues(alpha: 0.35),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(badge.icon, style: const TextStyle(fontSize: 8)),
                                const SizedBox(width: 3),
                                Text(
                                  badge.label,
                                  style: TextStyle(
                                    color: badge.color,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),

                        // 3. Clean Target & Mechanism Specific Tags
                        ...template.cleanTags.take(2).map((tag) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.white12, width: 0.6),
                            ),
                            child: Text(
                              '#$tag',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.70),
                                fontSize: 9,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                    SizedBox(height: isMobile ? 8 : 12),

                    // ── Footer: DOI + Load button ───────────────────────────────────
                    Row(
                      children: [
                        if (template.effectiveLiteratureDoi.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: color.withValues(alpha: 0.5)),
                              ),
                              child: Text(
                                'DOI',
                                style: TextStyle(
                                  color: color,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            template.journalRef,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.3),
                                fontSize: 9),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (widget.onDelete != null) ...[
                          IconButton(
                            tooltip: 'Delete run',
                            icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white38),
                            hoverColor: Colors.redAccent.withValues(alpha: 0.2),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            onPressed: widget.onDelete,
                          ),
                          const SizedBox(width: 4),
                        ],
                        FilledButton.icon(
                          onPressed: widget.onLoad,
                          style: FilledButton.styleFrom(
                            backgroundColor: color,
                            foregroundColor: Colors.black87,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.science, size: 14),
                          label: const Text('Load',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
