// ============================================================================
// AnalyticsScreen — Advanced Analytics dashboard
// ----------------------------------------------------------------------------
// Uses MdSimulationViewController for all physics / scaling / status
// resolution, and ReactionEnergyChart (with its internal EnergyChartController)
// for the energy profile view. The screen itself is pure presentation:
//   • no physics formulas
//   • no duplicated memo state
//   • no template-preview generation
//   • no chart-internal caching
// Only layout, chart wiring, and card rendering remain here.
// ============================================================================

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';
import 'package:quantum_forge/state/reaction_provider.dart';
import 'package:quantum_forge/state/settings_provider.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/controllers/md_simulation_view_controller.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/dashboard_cards/reaction_animation_card.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/reaction_energy_chart.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  // ── Phase-1 QA counter (instance — no cross-screen accumulation) ─────
  int _buildCount = 0;

  // ── Single controller instance — survives every rebuild ──────────────
  final MdSimulationViewController _md = MdSimulationViewController();

  @override
  Widget build(BuildContext context) {
    _buildCount++;
    if (kDebugMode) {
      debugPrint(
        '[QA] AnalyticsScreen.build #$_buildCount '
        '(computeCount=#${_md.computeCount})',
      );
    }
    return ValueListenableBuilder<QuantumSettings>(
      valueListenable: context.read<QuantumSettingsNotifier>(),
      builder: (context, settings, _) {
        return ValueListenableBuilder<ReactionStatusResponse?>(
          valueListenable: context.read<ReactionNotifier>(),
          builder: (context, reactionStatus, _) {
            // 1. Recompute (memoised — cheap if unchanged)
            _md.recomputeIfNeeded(settings, reactionStatus);

            // 2. Resolve effective status (live or cached preview).
            //    MUST come after recomputeIfNeeded — the preview status
            //    reuses _md.scaledProfile for its energyProfile.
            final effectiveStatus = _md.resolveEffectiveStatus(reactionStatus);

            return LayoutBuilder(
              builder: (context, constraints) {
                // Desktop 4-column layout on kIsWeb; responsive elsewhere.
                final int crossAxisCount =
                    (kIsWeb || constraints.maxWidth >= 800)
                    ? 4
                    : (constraints.maxWidth < 500 ? 1 : 2);

                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Header ──────────────────────────────────
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Advanced Analytics',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 16),
                          FilledButton.icon(
                            onPressed: () {},
                            icon: const Icon(Icons.download),
                            label: const Text('Export CSV'),
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white12,
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // ── 3D MD Simulation ────────────────────────
                      ReactionAnimationCard(
                        status: effectiveStatus,
                        isUserSignedIn:
                            MdSimulationViewController.isUserSignedIn,
                        onSignInSuccess: () {
                          if (mounted) setState(() {});
                        },
                      ),
                      const SizedBox(height: 24),

                      // ── Reaction Energy Chart ───────────────────
                      // The chart owns its own EnergyChartController
                      // (spline cache, Savitzky-Golay derivatives, TS
                      // classification, Eyring fit). We only feed it the
                      // profile that comes out of MdSimulationViewController
                      // so the numbers stay consistent with the MD view.
                      Container(
                        height: 500,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                        padding: const EdgeInsets.all(24),
                        child: ReactionEnergyChart(
                          energyProfile: _md.scaledProfile,
                          energyProfileEv: effectiveStatus.energyProfileEv,
                          // Live status carries the backend-authoritative
                          // TS index. In preview mode this is null and the
                          // chart falls back to argmax on the scaled mock
                          // profile (which peaks at index 10 — correct),
                          // instead of the synthetic status's 61 ~/ 2 = 30
                          // which is out of bounds for a 20-element mock.
                          maxEnergyIndex: reactionStatus?.maxEnergyIndex,
                          referenceEa: _md.referenceEa,
                          height: 452, // 500 − 2×24 padding
                          title: 'Multi-Path Energy Profile',
                          temperatureK: settings.temperatureK,
                          solventName: settings.solventModel,
                          onFrameScrubbed: (idx) {
                            // Hooked up but no-op for now — will wire to
                            // the animation card's playback index once the
                            // card exposes onFrameChanged.
                          },
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Thermodynamics grid ─────────────────────
                      Wrap(
                        spacing: 16,
                        runSpacing: 16,
                        children: _md.metrics.map((m) {
                          double w = constraints.maxWidth;
                          if (crossAxisCount > 1) {
                            w =
                                (constraints.maxWidth -
                                    (crossAxisCount - 1) * 16) /
                                crossAxisCount;
                          } else {
                            // Subtract the 24 px horizontal padding on
                            // each side of the SingleChildScrollView —
                            // otherwise the card overflows by 48 px in
                            // single-column (mobile) layout.
                            w = constraints.maxWidth - 48.0;
                          }
                          return SizedBox(
                            width: w,
                            child: IntrinsicHeight(
                              child: _buildThermoCard(m.title, m.value, m.icon),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildThermoCard(String title, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF4FC3F7), size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 11,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
