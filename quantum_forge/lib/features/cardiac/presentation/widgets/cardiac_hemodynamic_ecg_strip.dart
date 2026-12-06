// ============================================================================
// Multi-Parameter Bedside Hospital Oscilloscope & Telemetry Workstation
// ----------------------------------------------------------------------------
// Modeled after Philips IntelliVue MX800 / GE CARESCAPE B850 ICU & Cath Lab Monitors.
// Features:
// 1. 5-Channel Synchronized Hospital Oscilloscope:
//    - Ch 1: ECG Lead II (or selected active territory lead) — Phosphor Green (#00E676)
//    - Ch 2: ECG V1 Precordial Lead — Lime Green (#69F0AE)
//    - Ch 3: Invasive ABP Pa (Crimson #FF5252) + Distal Pd (Yellow #FFD740)
//    - Ch 4: Plethysmograph SpO₂ — Cyan (#00E5FF) with ~150 ms systolic delay
//    - Ch 5: Capnography EtCO₂ — Amber (#FFAB40) alveolar plateau (0-50 mmHg)
// 2. 14 Real-Time Arrhythmias & Conduction States:
//    - Sinus: NSR, Sinus Bradycardia, Sinus Tachycardia
//    - Atrial: Atrial Fibrillation (RVR), Atrial Flutter (2:1), SVT (AVNRT)
//    - AV Blocks: 1° AV Block, 2° Mobitz I (Wenckebach), 2° Mobitz II, 3° Complete AV Block
//    - Ventricular / Arrest: Monomorphic VT, Torsades de Pointes, VFib, Asystole
// 3. Electronic Oscilloscope Calipers & Freeze-Frame Mode:
//    - Draggable vertical calipers (C1, C2) computing delta t (ms) and rate (bpm)
// 4. Bedside Resuscitation Console:
//    - Defibrillator (200J Biphasic Shock) delivering shock artifact and ROSC surge
//    - Transcutaneous Pacing (TCP) with pacing spikes and 70 bpm capture
// 5. Right-Hand Hospital Numeric Parameter Readout Tiles:
//    - Stacked color-coded tiles: HR, ABP SYS/DIA (MAP), SpO₂ %, EtCO₂ / RR, PR/QRS/QTc
// 6. SaMD 7-Pillar Legal Shield Banner: Educational Simulation Only
// ============================================================================

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/performance/adaptive_quality_governor.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import '../../data/cardiac_pathology_models.dart';
import '../../data/coronary_hemodynamics_engine.dart';
import '../../data/cardiac_master_vitals_state.dart';
import 'cardiac_clinical_info_system.dart';
import 'package:quantum_forge/features/education/presentation/widgets/study_card_export_dialog.dart';

/// Signal generation realism mode: physiological artifacts vs idealized textbook geometry.
enum OscilloscopeSignalMode {
  realBedside('Real Bedside Signal', 'Full physiological wander, EMG micro-jitter, HRV & catheter ringing'),
  cleanTextbook('Clean Textbook', 'Zero-noise idealized mathematical teaching curves');

  final String label;
  final String description;
  const OscilloscopeSignalMode(this.label, this.description);
}

/// Visual display theme: dark phosphor monitor vs authentic hospital thermal paper printout.
enum OscilloscopeDisplayTheme {
  icuPhosphor('ICU Phosphor CRT', 'Classic dark cath lab monitor with luminous phosphor traces'),
  thermalPaper('Hospital Thermal Paper', 'Authentic pink/red 1mm/5mm grid with dark ink needle recording');

  final String label;
  final String description;
  const OscilloscopeDisplayTheme(this.label, this.description);
}

/// Display mode: 5-Channel hospital oscilloscope vs 12-Lead ECG atlas
enum EcgStripViewMode {
  fiveChannelMonitor('5-Channel ICU Monitor'),
  twelveLeadAtlas('12-Lead ECG Atlas');

  final String label;
  const EcgStripViewMode(this.label);
}

/// Wave focus intervals for interactive 12-lead ECG atlas examination
enum EcgWaveFocus {
  pWave('P Wave', 'Atrial Depolarization & Contraction (Normal: < 120 ms, < 2.5 mm in II)', Color(0xFF00E676), 0.08, 0.18),
  prInterval('PR Interval', 'AV Nodal Conduction Delay (Normal: 120–200 ms; prolonged in 1° AVB, short in WPW)', Color(0xFFFFB300), 0.12, 0.24),
  qrsComplex('QRS Complex', 'Ventricular Depolarization & Contraction (Normal: 80–120 ms; widened in BBB / VT)', Color(0xFFFF5252), 0.24, 0.34),
  stSegment('ST Segment', 'Isoelectric Plateau / Early Repolarization (STEMI: contiguous elevation, NSTEMI: depression)', Color(0xFF94A3B8), 0.34, 0.44),
  tWave('T Wave', 'Rapid Ventricular Repolarization (Normal: upright asymmetric; peaked in hyperkalemia, inverted in ischemia)', Color(0xFF00E5FF), 0.44, 0.62);

  final String label;
  final String clinicalSummary;
  final Color color;
  final double startPhase;
  final double endPhase;

  const EcgWaveFocus(this.label, this.clinicalSummary, this.color, this.startPhase, this.endPhase);
}

class CardiacHemodynamicEcgStrip extends StatefulWidget {
  final CardiacPathologyScenario scenario;
  final double cardiacPhase; // 0.0 to 1.0 (repeating cycle)
  final double bpm;
  final ValueChanged<double> onBpmChanged;
  final EcgTerritoryLead activeTerritory;
  final ValueChanged<EcgTerritoryLead>? onTerritoryChanged;
  final bool isRevascularized;
  final InterventionalWireType wireType;
  final GuideCatheterType catheterType;
  final AcuteComplicationState complication;
  final bool iabpActive;
  final double? ffrValue;
  final double? ifrValue;
  final double? wssDynes;

  // Next-Gen Multi-Parameter Oscilloscope props
  final OscilloscopeRhythmType initialRhythm;
  final ValueChanged<OscilloscopeRhythmType>? onRhythmChanged;
  final VoidCallback? onDefibrillated;

  // Realistic Signal & Theme Options
  final OscilloscopeSignalMode initialSignalMode;
  final OscilloscopeDisplayTheme initialDisplayTheme;
  final bool initialMainsHum;

  // Master Patient Vitals State (Cross-Workstation Sync)
  final CardiacMasterVitalsState? masterVitals;

  const CardiacHemodynamicEcgStrip({
    super.key,
    required this.scenario,
    required this.cardiacPhase,
    required this.bpm,
    required this.onBpmChanged,
    this.activeTerritory = EcgTerritoryLead.leadII,
    this.onTerritoryChanged,
    this.isRevascularized = false,
    this.wireType = InterventionalWireType.workhorse,
    this.catheterType = GuideCatheterType.jl4,
    this.complication = AcuteComplicationState.none,
    this.iabpActive = false,
    this.ffrValue,
    this.ifrValue,
    this.wssDynes,
    this.initialRhythm = OscilloscopeRhythmType.nsr,
    this.onRhythmChanged,
    this.onDefibrillated,
    this.initialSignalMode = OscilloscopeSignalMode.realBedside,
    this.initialDisplayTheme = OscilloscopeDisplayTheme.icuPhosphor,
    this.initialMainsHum = false,
    this.masterVitals,
  });

  // ───────────────────────────────────────────────────────────────────────────
  // Public Clinical Mathematical Models (Exposed for High-Fidelity Verification)
  // ───────────────────────────────────────────────────────────────────────────

  /// Computes synthetic ECG amplitude (mV) at cardiac cycle phase [phase] in [0.0, 1.0).
  ///
  /// Milestones (25 mm/s, 10 mm/mV):
  /// - P-wave: [0.08, 0.17] -> smooth upright dome, peak +0.15 mV.
  /// - PR-segment: (0.17, 0.23) -> isoelectric 0.00 mV (AV nodal delay).
  /// - QRS-complex: [0.23, 0.31] (< 85 ms narrow duration):
  ///   * Q-wave: [0.230, 0.255] -> nadir -0.15 mV at phi = 0.245.
  ///   * R-wave: [0.255, 0.285] -> razor-sharp triangular spike peaking at +1.25 mV at phi = 0.270.
  ///   * S-wave: [0.285, 0.310] -> sharp nadir -0.28 mV at phi = 0.295, returning to J-point at 0.310.
  /// - ST-segment & T-wave: (0.310, 0.560]:
  ///   * ST deviation: localized elevation/depression decaying from J-point into T-wave.
  ///   * T-wave: upright dome peaking at phi = 0.460 (+0.32 mV), ending by phi = 0.560.
  /// - Diastole (TP interval): (0.560, 1.0] and [0.0, 0.08) -> isoelectric 0.00 mV.
  static double computeSyntheticEcgSample(
    double phase,
    double stElevationMm, {
    OscilloscopeRhythmType rhythm = OscilloscopeRhythmType.nsr,
  }) {
    final phi = phase % 1.0;
    double v = 0.0;

    // 1. Hyperkalemia (K⁺ = 7.2 mEq/L):
    // Tall narrow-based peaked ("tented") T-wave (+0.85 mV), widened QRS (148 ms) with slurred S-wave,
    // flattened/diminished P-wave (+0.04 mV), and prolonged PR interval (215 ms).
    if (rhythm == OscilloscopeRhythmType.hyperkalemia) {
      if (phi >= 0.050 && phi <= 0.140) {
        // Flattened/diminished P-wave (+0.04 mV)
        v = 0.04 * math.sin((phi - 0.050) / 0.090 * math.pi);
      } else if (phi > 0.140 && phi < 0.200) {
        // Prolonged PR interval delay (215 ms)
        v = 0.0;
      } else if (phi >= 0.200 && phi <= 0.225) {
        // Q-wave dip (-0.12 mV)
        v = -0.12 * math.sin((phi - 0.200) / 0.025 * math.pi);
      } else if (phi > 0.225 && phi <= 0.275) {
        // Widened R-wave (+1.10 mV)
        final tau = (phi - 0.225) / 0.050;
        v = 1.10 * math.sin(tau * math.pi);
      } else if (phi > 0.275 && phi <= 0.348) {
        // Widened, slurred S-wave nadir (-0.35 mV) -> total QRS duration = 148 ms (phi 0.200 to 0.348)
        final tau = (phi - 0.275) / 0.073;
        v = -0.35 * math.sin(tau * math.pi);
      } else if (phi >= 0.380 && phi <= 0.540) {
        // Tall, narrow-based, symmetrically peaked ("tented") T-wave (+0.85 mV)
        final tau = (phi - 0.380) / 0.160;
        v = 0.85 * math.pow(math.sin(tau * math.pi), 2.2);
      } else {
        v = 0.0;
      }
      return v;
    }

    // 2. Hypokalemia (K⁺ = 2.4 mEq/L):
    // Flattened / blunted T wave (+0.07 mV), prominent upright U wave (+0.24 mV at phi ~0.62),
    // mild ST-segment depression (-0.08 mV), and prolonged QU / QTc interval (490 ms).
    if (rhythm == OscilloscopeRhythmType.hypokalemia) {
      if (phi >= 0.08 && phi <= 0.17) {
        // Normal/prominent P-wave (+0.18 mV)
        v = 0.18 * math.sin((phi - 0.08) / 0.09 * math.pi);
      } else if (phi > 0.17 && phi < 0.230) {
        v = 0.0;
      } else if (phi >= 0.230 && phi <= 0.255) {
        v = -0.15 * math.sin((phi - 0.230) / 0.025 * math.pi);
      } else if (phi > 0.255 && phi <= 0.285) {
        if (phi <= 0.270) {
          v = 1.25 * ((phi - 0.255) / 0.015);
        } else {
          v = 1.25 * ((0.285 - phi) / 0.015);
        }
      } else if (phi > 0.285 && phi <= 0.310) {
        v = -0.28 * math.sin((phi - 0.285) / 0.025 * math.pi);
      } else if (phi > 0.310 && phi <= 0.490) {
        // Mild ST depression (-0.08 mV) + flattened/blunted T wave (+0.07 mV)
        final stProgress = (phi - 0.310) / 0.180;
        final stDepr = -0.08 * math.sin((1.0 - stProgress) * math.pi * 0.5);
        double tFlat = 0.0;
        if (phi >= 0.350) {
          final tProg = (phi - 0.350) / 0.140;
          tFlat = 0.07 * math.sin(tProg * math.pi);
        }
        v = stDepr + tFlat;
      } else if (phi > 0.490 && phi <= 0.720) {
        // Prominent upright U-wave (+0.24 mV peaking at phi ~0.615)
        final uProg = (phi - 0.490) / 0.230;
        v = 0.24 * math.pow(math.sin(uProg * math.pi), 1.3);
      } else {
        v = 0.0;
      }
      return v;
    }

    // 3. Subendocardial Ischemia (NSTEMI / Angina):
    // Horizontal / downsloping ST-segment depression (-0.25 mV), symmetrical deep T-wave inversion (-0.35 mV).
    if (rhythm == OscilloscopeRhythmType.ischemia) {
      if (phi >= 0.08 && phi <= 0.17) {
        v = 0.15 * math.sin((phi - 0.08) / 0.09 * math.pi);
      } else if (phi > 0.17 && phi < 0.230) {
        v = 0.0;
      } else if (phi >= 0.230 && phi <= 0.255) {
        v = -0.15 * math.sin((phi - 0.230) / 0.025 * math.pi);
      } else if (phi > 0.255 && phi <= 0.285) {
        if (phi <= 0.270) {
          v = 1.25 * ((phi - 0.255) / 0.015);
        } else {
          v = 1.25 * ((0.285 - phi) / 0.015);
        }
      } else if (phi > 0.285 && phi <= 0.310) {
        v = -0.28 * math.sin((phi - 0.285) / 0.025 * math.pi);
      } else if (phi > 0.310 && phi <= 0.420) {
        // Horizontal / downsloping ST-segment depression (-0.25 mV to -0.30 mV)
        final tau = (phi - 0.310) / 0.110;
        v = -0.25 - 0.05 * tau;
      } else if (phi > 0.420 && phi <= 0.580) {
        // Symmetrical deep T-wave inversion (-0.35 mV)
        final tProg = (phi - 0.420) / 0.160;
        v = -0.35 * math.sin(tProg * math.pi);
      } else {
        v = 0.0;
      }
      return v;
    }

    // 3b. Left Bundle Branch Block (LBBB):
    // Broad, notched monophasic R wave (>140 ms: phi 0.210 to 0.350) with secondary discordant ST-T shifts
    if (rhythm == OscilloscopeRhythmType.lbbb) {
      if (phi >= 0.08 && phi <= 0.17) {
        v = 0.14 * math.sin((phi - 0.08) / 0.09 * math.pi); // Normal P wave
      } else if (phi > 0.17 && phi < 0.210) {
        v = 0.0;
      } else if (phi >= 0.210 && phi <= 0.350) {
        // Broad notched R wave (M-shaped notch at phi 0.275)
        final tau = (phi - 0.210) / 0.140;
        final baseR = 1.15 * math.sin(tau * math.pi);
        final notch = 0.18 * math.exp(-math.pow(tau - 0.48, 2) / 0.015);
        v = baseR - notch;
      } else if (phi > 0.350 && phi <= 0.450) {
        // Secondary discordant ST depression (-0.16 mV)
        final tau = (phi - 0.350) / 0.100;
        v = -0.16 * math.sin((1.0 - tau) * math.pi * 0.5);
      } else if (phi > 0.450 && phi <= 0.620) {
        // Asymmetric discordant T-wave inversion (-0.30 mV)
        final tau = (phi - 0.450) / 0.170;
        v = -0.30 * math.sin(tau * math.pi);
      } else {
        v = 0.0;
      }
      return v;
    }

    // 4. Acute Myocardial Infarction (STEMI with Pathological Q-Waves):
    // Pathological deep, wide Q waves (-0.38 mV, >40 ms width: phi 0.210 to 0.255) + coved ST elevation (+0.45 mV).
    if (rhythm == OscilloscopeRhythmType.stemi) {
      if (phi >= 0.08 && phi <= 0.17) {
        v = 0.14 * math.sin((phi - 0.08) / 0.09 * math.pi);
      } else if (phi > 0.17 && phi < 0.210) {
        v = 0.0;
      } else if (phi >= 0.210 && phi <= 0.255) {
        // Pathological deep, wide Q-wave (-0.38 mV, 45 ms duration)
        final tau = (phi - 0.210) / 0.045;
        v = -0.38 * math.sin(tau * math.pi);
      } else if (phi > 0.255 && phi <= 0.285) {
        // Preserved/diminished R-wave spike (+1.05 mV)
        if (phi <= 0.270) {
          v = 1.05 * ((phi - 0.255) / 0.015);
        } else {
          v = 1.05 * ((0.285 - phi) / 0.015);
        }
      } else if (phi > 0.285 && phi <= 0.305) {
        v = -0.10 * math.sin((phi - 0.285) / 0.020 * math.pi);
      } else if (phi > 0.305 && phi <= 0.580) {
        // Coved "Tombstone" ST-segment elevation (+0.45 mV or scaled by stElevationMm)
        final stMv = stElevationMm > 0 ? (stElevationMm / 10.0).clamp(0.40, 0.70) : 0.45;
        final tau = (phi - 0.305) / 0.275;
        v = stMv * math.pow(math.sin(tau * math.pi * 0.75 + 0.25), 0.85) + 0.15 * math.sin(tau * math.pi);
      } else {
        v = 0.0;
      }
      return v;
    }

    // 5. Default Normal Sinus Rhythm & standard conduction with optional ST shift
    if (phi >= 0.08 && phi <= 0.17) {
      // P-Wave (Atrial Depolarization)
      v = 0.15 * math.sin((phi - 0.08) / 0.09 * math.pi);
    } else if (phi > 0.17 && phi < 0.230) {
      // PR Segment (AV Nodal Delay)
      v = 0.0;
    } else if (phi >= 0.230 && phi <= 0.255) {
      // Q-Wave Dip (Nadir -0.15 mV at phi = 0.245)
      v = -0.15 * math.sin((phi - 0.230) / 0.025 * math.pi);
    } else if (phi > 0.255 && phi <= 0.285) {
      // R-Wave Razor-Sharp Spike (Peak +1.25 mV at phi = 0.270)
      if (phi <= 0.270) {
        v = 1.25 * ((phi - 0.255) / 0.015);
      } else {
        v = 1.25 * ((0.285 - phi) / 0.015);
      }
    } else if (phi > 0.285 && phi <= 0.310) {
      // S-Wave Nadir (-0.28 mV at phi = 0.295)
      v = -0.28 * math.sin((phi - 0.285) / 0.025 * math.pi);
    } else if (phi > 0.310 && phi <= 0.560) {
      // ST Segment & Asymmetric T-Wave (Repolarization)
      final stMv = (stElevationMm / 10.0);
      final stProgress = (phi - 0.310) / 0.250;
      final stOffset = stMv * math.cos(stProgress * math.pi * 0.5);

      double tWave = 0.0;
      if (phi >= 0.340) {
        final tProg = (phi - 0.340) / 0.220;
        tWave = 0.32 * math.pow(math.sin(tProg * math.pi), 1.2);
      }
      v = stOffset + tWave;
    } else {
      // Isoelectric baseline during diastole
      v = 0.0;
    }

    return v;
  }

  /// Computes physiological Aortic Pressure Pa (mmHg) at cardiac cycle phase [phase].
  static double computeAorticPressure(
    double phase,
    bool damped,
    bool iabp, {
    double systolicBp = 120.0,
    double diastolicBp = 80.0,
  }) {
    final phi = phase % 1.0;

    if (damped) {
      // Catheter wedged into ostium / LM ventricularization
      if (phi >= 0.28 && phi <= 0.48) {
        final tau = (phi - 0.28) / 0.20;
        return 20.0 + (systolicBp * 0.55) * math.sin(tau * math.pi);
      } else {
        return 18.0;
      }
    }

    double p;
    if (phi >= 0.330 && phi <= 0.440) {
      // Rapid Systolic Ejection Upstroke
      final tau = (phi - 0.330) / 0.110;
      p = diastolicBp + (systolicBp - diastolicBp) * math.pow(math.sin(tau * math.pi * 0.5), 1.15);
    } else if (phi > 0.440 && phi <= 0.560) {
      // Reduced Ejection
      final tau = (phi - 0.440) / 0.120;
      p = systolicBp - (systolicBp - 91.0) * math.sin(tau * math.pi * 0.5);
    } else if (phi > 0.560 && phi <= 0.600) {
      // Dicrotic Notch Incisura & Rebound (Aortic Valve Closure at phi = 0.570)
      final tau = (phi - 0.560) / 0.040;
      p = 91.0 - 2.0 * math.sin(tau * 2.0 * math.pi) + 3.0 * tau;
    } else if (phi >= 0.260 && phi < 0.330) {
      // End-Diastolic Plateau & Isovolumetric Contraction (Aortic Valve Closed)
      p = diastolicBp;
    } else {
      // Diastolic Windkessel Runoff (Exponential Decay towards Diastolic BP)
      final tRun = phi > 0.600 ? (phi - 0.600) / 0.660 : (phi + 0.400) / 0.660;
      p = diastolicBp + (94.0 - diastolicBp) * math.exp(-3.0 * tRun);
    }

    // Intra-Aortic Balloon Pump (IABP) 1:1 Counterpulsation Augmentation
    if (iabp) {
      if (phi >= 0.570 && phi <= 0.880) {
        // Balloon inflation at dicrotic notch provides diastolic coronary augmentation
        final iabpTau = (phi - 0.570) / 0.310;
        p += 36.0 * math.sin(iabpTau * math.pi);
      } else if (phi > 0.880) {
        // Presystolic balloon deflation unloads left ventricle afterload
        p -= 10.0;
      }
    }

    return p;
  }

  /// Synthesizes Precordial Lead V1 sample (mV)
  static double computePrecordialV1Sample(
    double phase,
    OscilloscopeRhythmType rhythm, {
    double stShiftMm = 0.0,
  }) {
    final phi = phase % 1.0;
    if (rhythm == OscilloscopeRhythmType.vfib) {
      return 0.30 * math.sin(phi * 28.0) + 0.22 * math.sin(phi * 44.0 + 1.2);
    }
    if (rhythm == OscilloscopeRhythmType.asystole) {
      return 0.01 * math.sin(phi * 4.0);
    }
    if (rhythm == OscilloscopeRhythmType.vtach) {
      // Negative concordance wide QRS in V1
      if (phi >= 0.20 && phi <= 0.38) {
        final tau = (phi - 0.20) / 0.18;
        return -1.3 * math.sin(tau * math.pi);
      }
      return 0.15 * math.sin(phi * 6.0);
    }
    if (rhythm == OscilloscopeRhythmType.torsades) {
      final tau = (phi - 0.20) / 0.18;
      if (phi >= 0.20 && phi <= 0.38) {
        return 1.1 * math.sin(tau * math.pi) * math.cos(phase * 4.0);
      }
      return 0.0;
    }
    if (rhythm == OscilloscopeRhythmType.hyperkalemia) {
      if (phi >= 0.20 && phi <= 0.348) {
        final tau = (phi - 0.20) / 0.148;
        return -0.95 * math.sin(tau * math.pi);
      } else if (phi >= 0.380 && phi <= 0.540) {
        final tau = (phi - 0.380) / 0.160;
        return 0.75 * math.pow(math.sin(tau * math.pi), 2.0);
      }
      return 0.0;
    }
    if (rhythm == OscilloscopeRhythmType.hypokalemia) {
      if (phi >= 0.250 && phi <= 0.270) {
        return 0.22 * math.sin((phi - 0.250) / 0.020 * math.pi);
      } else if (phi > 0.270 && phi <= 0.315) {
        return -0.95 * math.sin((phi - 0.270) / 0.045 * math.pi);
      } else if (phi > 0.340 && phi <= 0.480) {
        return 0.05 * math.sin((phi - 0.340) / 0.140 * math.pi);
      } else if (phi > 0.490 && phi <= 0.700) {
        final tau = (phi - 0.490) / 0.210;
        return 0.22 * math.pow(math.sin(tau * math.pi), 1.2);
      }
      return 0.0;
    }
    if (rhythm == OscilloscopeRhythmType.ischemia) {
      if (phi >= 0.250 && phi <= 0.270) {
        return 0.20 * math.sin((phi - 0.250) / 0.020 * math.pi);
      } else if (phi > 0.270 && phi <= 0.315) {
        return -0.95 * math.sin((phi - 0.270) / 0.045 * math.pi);
      } else if (phi > 0.315 && phi <= 0.420) {
        return -0.18;
      } else if (phi > 0.420 && phi <= 0.580) {
        final tau = (phi - 0.420) / 0.160;
        return -0.28 * math.sin(tau * math.pi);
      }
      return 0.0;
    }
    if (rhythm == OscilloscopeRhythmType.stemi) {
      if (phi >= 0.210 && phi <= 0.255) {
        final tau = (phi - 0.210) / 0.045;
        return -0.32 * math.sin(tau * math.pi);
      } else if (phi > 0.255 && phi <= 0.285) {
        return 0.35 * math.sin((phi - 0.255) / 0.030 * math.pi);
      } else if (phi > 0.285 && phi <= 0.560) {
        final tau = (phi - 0.285) / 0.275;
        return 0.52 * math.sin(tau * math.pi);
      }
      return 0.0;
    }
    // Normal V1 morphology: small r +0.2 mV, deep S -0.9 mV
    double v1 = 0.0;
    if (phi >= 0.250 && phi <= 0.270) {
      final tau = (phi - 0.250) / 0.020;
      v1 = 0.22 * math.sin(tau * math.pi);
    } else if (phi > 0.270 && phi <= 0.315) {
      final tau = (phi - 0.270) / 0.045;
      v1 = -0.95 * math.sin(tau * math.pi);
    } else if (phi > 0.340 && phi <= 0.540) {
      final tau = (phi - 0.340) / 0.200;
      v1 = 0.16 * math.sin(tau * math.pi);
    }
    if (phi >= 0.30 && phi <= 0.56 && stShiftMm.abs() > 0.05) {
      final stTau = (phi - 0.30) / 0.26;
      v1 += (stShiftMm * 0.14) * math.sin(stTau * math.pi * 0.85);
    }
    return v1;
  }

  /// Synthesizes sample for any of the 12 standard clinical diagnostic ECG leads.
  static double computeLeadSample(
    String lead,
    double phase,
    double stElevationMm,
    CardiacPathologyScenario scenario, {
    OscilloscopeRhythmType rhythm = OscilloscopeRhythmType.nsr,
  }) {
    final phi = phase % 1.0;
    final base = computeSyntheticEcgSample(phi, stElevationMm, rhythm: rhythm);

    // Lead-specific baseline amplitude scaling & inversion
    double scale = 1.0;
    switch (lead) {
      case 'I': scale = 0.65; break;
      case 'II': scale = 1.00; break;
      case 'III': scale = 0.60; break;
      case 'aVR': scale = -0.75; break; // Inverted
      case 'aVL': scale = 0.45; break;
      case 'aVF': scale = 0.85; break;
      case 'V1':
        if (phi >= 0.23 && phi <= 0.31) {
          return computePrecordialV1Sample(phi, rhythm);
        }
        scale = 0.35;
        break;
      case 'V2':
        scale = 0.55;
        if (phi >= 0.23 && phi <= 0.31 &&
            rhythm != OscilloscopeRhythmType.vfib &&
            rhythm != OscilloscopeRhythmType.asystole &&
            rhythm != OscilloscopeRhythmType.vtach &&
            rhythm != OscilloscopeRhythmType.torsades &&
            rhythm != OscilloscopeRhythmType.hyperkalemia) {
          final tau = (phi - 0.23) / 0.08;
          return 0.45 * math.sin(tau * math.pi * 0.5) - 1.10 * math.pow(math.sin(tau * math.pi), 1.5);
        }
        break;
      case 'V3': scale = 0.80; break;
      case 'V4': scale = 1.15; break;
      case 'V5': scale = 1.35; break;
      case 'V6': scale = 1.10; break;
    }

    double sample = base * scale;

    // Pathology ST-segment localized deviation
    double leadStMm = 0.0;
    final isAnterior = scenario.id.contains('anterior_mi') || scenario.id.contains('anterior_stemi');
    final isInferior = scenario.id.contains('inferior_mi');
    final isLm = scenario.id.contains('critical_lm') || scenario.id.contains('lm_stenosis');

    if (isAnterior) {
      if (lead == 'V1') {
        leadStMm = 2.5;
      } else if (lead == 'V2') {
        leadStMm = 4.8;
      } else if (lead == 'V3') {
        leadStMm = 5.2;
      } else if (lead == 'V4') {
        leadStMm = 3.6;
      } else if (lead == 'V5') {
        leadStMm = 1.2;
      } else if (lead == 'II') {
        leadStMm = -1.2; // True reciprocal ST depression in inferior Lead II
      } else if (lead == 'III') {
        leadStMm = -1.8; // Reciprocal ST depression in inferior Lead III
      } else if (lead == 'aVF') {
        leadStMm = -1.5; // Reciprocal ST depression in inferior Lead aVF
      } else if (lead == 'I' || lead == 'aVL') {
        leadStMm = 0.8;
      }
    } else if (isInferior) {
      if (lead == 'II') {
        leadStMm = 3.2;
      } else if (lead == 'III') {
        leadStMm = 4.5; // Lead III > Lead II indicates RCA culprit lesion
      } else if (lead == 'aVF') {
        leadStMm = 3.8;
      } else if (lead == 'I') {
        leadStMm = -2.2; // High lateral reciprocal ST depression
      } else if (lead == 'aVL') {
        leadStMm = -2.5; // High lateral reciprocal ST depression (earliest sign)
      } else if (lead == 'V4R') {
        leadStMm = 1.8; // Concomitant right ventricular infarction (proximal RCA occlusion)
      }
    } else if (isLm) {
      if (lead == 'aVR') {
        leadStMm = 2.2;
      } else if (lead == 'V1') {
        leadStMm = 1.0;
      } else {
        leadStMm = -2.0;
      }
    } else if (rhythm == OscilloscopeRhythmType.lbbb) {
      // Sgarbossa criteria baseline discordance:
      // Positive QRS leads (I, aVL, V5, V6) show discordant ST depression (-1.5 mm)
      // Negative QRS leads (V1, V2, V3) show discordant ST elevation (+2.0 mm)
      if (lead == 'I' || lead == 'aVL' || lead == 'V5' || lead == 'V6') {
        leadStMm = -1.5;
      } else if (lead == 'V1' || lead == 'V2' || lead == 'V3') {
        leadStMm = 2.0;
      }
    }

    if (phi > 0.310 && phi <= 0.560 && leadStMm != 0.0) {
      final tau = (phi - 0.310) / 0.250;
      final stDecay = math.exp(-3.5 * tau);
      sample += (leadStMm / 10.0) * stDecay;
    }

    return sample;
  }

  /// Synthesizes Photoplethysmogram SpO2 Pleth sample (0.0 to 1.0)
  static double computePlethSample(double phase, OscilloscopeRhythmType rhythm, double spo2Pct) {
    if (rhythm == OscilloscopeRhythmType.vfib || rhythm == OscilloscopeRhythmType.asystole) {
      return 0.04 + 0.01 * math.sin(phase * 12.0); // Flatline/no pulse
    }
    final phi = phase % 1.0;
    final amp = (rhythm == OscilloscopeRhythmType.vtach || rhythm == OscilloscopeRhythmType.torsades)
        ? 0.30
        : (spo2Pct / 100.0);

    // Delayed pulse arriving ~140 ms post-QRS (phi ~0.40 to 0.85)
    if (phi >= 0.38 && phi <= 0.54) {
      final tau = (phi - 0.38) / 0.16;
      return 0.05 + amp * 0.95 * math.sin(tau * math.pi * 0.5);
    } else if (phi > 0.54 && phi <= 0.68) {
      final tau = (phi - 0.54) / 0.14;
      return 0.05 + amp * (0.95 - 0.32 * tau);
    } else if (phi > 0.68 && phi <= 0.76) {
      // Dicrotic reflection
      final tau = (phi - 0.68) / 0.08;
      return 0.05 + amp * (0.63 + 0.10 * math.sin(tau * math.pi));
    } else if (phi > 0.76 && phi <= 0.98) {
      final tau = (phi - 0.76) / 0.22;
      return 0.05 + amp * 0.63 * math.exp(-3.0 * tau);
    }
    return 0.05;
  }

  /// Synthesizes Alveolar Capnogram EtCO2 sample (0 to 50 mmHg)
  static double computeEtco2Sample(double phase, OscilloscopeRhythmType rhythm, double etco2MmHg) {
    if (rhythm == OscilloscopeRhythmType.vfib || rhythm == OscilloscopeRhythmType.asystole) {
      return math.min(etco2MmHg, 8.0); // Severe low-flow arrest capnography (< 10 mmHg)
    }
    final phi = phase % 1.0;
    // Expiration: 0.10 to 0.50 | Inspiration: 0.50 to 1.0
    if (phi < 0.10) {
      return 0.0; // Phase I
    } else if (phi >= 0.10 && phi <= 0.18) {
      // Phase II upstroke
      final tau = (phi - 0.10) / 0.08;
      return (etco2MmHg * 0.85) * (1.0 / (1.0 + math.exp(-10.0 * (tau - 0.5))));
    } else if (phi > 0.18 && phi <= 0.48) {
      // Phase III alveolar plateau
      final tau = (phi - 0.18) / 0.30;
      return etco2MmHg * 0.85 + (etco2MmHg * 0.15) * tau;
    } else if (phi > 0.48 && phi <= 0.53) {
      // Phase IV inspiratory downstroke
      final tau = (phi - 0.48) / 0.05;
      return etco2MmHg * (1.0 - tau);
    }
    return 0.0;
  }

  @override
  State<CardiacHemodynamicEcgStrip> createState() => _CardiacHemodynamicEcgStripState();
}

class _CardiacHemodynamicEcgStripState extends State<CardiacHemodynamicEcgStrip>
    with SingleTickerProviderStateMixin {
  late AnimationController _sweepController;
  int _beatParity = 0;
  double _lastPhase = 0.0;

  // Multi-parameter Monitor State
  late OscilloscopeRhythmType _currentRhythm;
  late OscilloscopeSignalMode _signalMode;
  late OscilloscopeDisplayTheme _displayTheme;
  late bool _mainsHum;
  bool _isFrozen = false;
  EcgStripViewMode _viewMode = EcgStripViewMode.fiveChannelMonitor;
  EcgWaveFocus? _selectedWaveFocus;
  String _selectedAtlasLead = 'II';
  double _caliper1X = 0.30; // 0.0 to 1.0
  double _caliper2X = 0.55; // 0.0 to 1.0
  int _sweepSpeedMmS = 25;  // 25 mm/s vs 50 mm/s
  int _ecgGainMmMv = 10;    // 5, 10, 20 mm/mV
  bool _tcpActive = false;  // Transcutaneous pacing
  bool _showShockFlash = false;
  String? _alertBannerText;
  Color _alertBannerColor = const Color(0xFFFF1744);

  // Live IV Emergency Medication Pump State
  bool _isIvDrawerOpen = false;
  IvEmergencyMedication? _activeIvDrug;
  double? _drugOverrideSys;
  double? _drugOverrideDia;
  double? _drugOverrideSt;

  // Blind Diagnosis ECG Board Trainer State
  bool _isBlindMode = false;
  int _blindCaseIndex = 0;
  int? _blindSelectedOption;
  bool _blindSubmitted = false;
  int _blindScoreCorrect = 0;
  int _blindScoreTotal = 0;
  List<OscilloscopeRhythmType> _blindOptions = [];

  static const List<OscilloscopeRhythmType> _blindRotationRhythms = [
    OscilloscopeRhythmType.nsr,
    OscilloscopeRhythmType.hyperkalemia,
    OscilloscopeRhythmType.hypokalemia,
    OscilloscopeRhythmType.stemi,
    OscilloscopeRhythmType.ischemia,
    OscilloscopeRhythmType.afib,
    OscilloscopeRhythmType.vtach,
    OscilloscopeRhythmType.vfib,
    OscilloscopeRhythmType.avb2Mobitz2,
    OscilloscopeRhythmType.torsades,
    OscilloscopeRhythmType.svt,
    OscilloscopeRhythmType.avb3Complete,
    OscilloscopeRhythmType.sinusBrady,
  ];

  @override
  void initState() {
    super.initState();
    _currentRhythm = widget.initialRhythm;
    _signalMode = widget.initialSignalMode;
    _displayTheme = widget.initialDisplayTheme;
    _mainsHum = widget.initialMainsHum;
    _generateBlindOptions();
    _updateAlertBanner();

    widget.masterVitals?.addListener(_onMasterVitalsChanged);
    AdaptiveQualityGovernor.instance.budgetNotifier.addListener(_onQualityBudgetChanged);

    final sweepSec = _sweepSpeedMmS == 50 ? 5 : 10;
    _sweepController = AnimationController(
      vsync: this,
      duration: Duration(seconds: sweepSec),
    )..repeat();
  }

  @override
  void dispose() {
    AdaptiveQualityGovernor.instance.budgetNotifier.removeListener(_onQualityBudgetChanged);
    widget.masterVitals?.removeListener(_onMasterVitalsChanged);
    _sweepController.dispose();
    super.dispose();
  }

  void _onQualityBudgetChanged() {
    if (mounted) setState(() {});
  }

  void _onMasterVitalsChanged() {
    if (!mounted) return;
    final mv = widget.masterVitals;
    if (mv != null) {
      if (mv.targetRhythm != _currentRhythm) {
        setState(() {
          _currentRhythm = mv.targetRhythm;
          _updateAlertBanner();
        });
        widget.onRhythmChanged?.call(_currentRhythm);
      } else {
        setState(() {});
      }
    }
  }

  @override
  void didUpdateWidget(covariant CardiacHemodynamicEcgStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.masterVitals != widget.masterVitals) {
      oldWidget.masterVitals?.removeListener(_onMasterVitalsChanged);
      widget.masterVitals?.addListener(_onMasterVitalsChanged);
    }
    if (!_isFrozen) {
      if (widget.cardiacPhase < _lastPhase && (_lastPhase - widget.cardiacPhase) > 0.5) {
        _beatParity = (_beatParity + 1) % 2;
      }
      _lastPhase = widget.cardiacPhase;
    }

    // Auto rhythm adaptation in Sinus mode when HR crosses 60 or 100 bpm
    final currentHr = widget.masterVitals?.heartRateBpm ?? widget.bpm;
    final isSinusFamily = _currentRhythm == OscilloscopeRhythmType.nsr ||
        _currentRhythm == OscilloscopeRhythmType.sinusBrady ||
        _currentRhythm == OscilloscopeRhythmType.sinusTachy;
    if (isSinusFamily) {
      if (currentHr < 60.0 && _currentRhythm != OscilloscopeRhythmType.sinusBrady) {
        _currentRhythm = OscilloscopeRhythmType.sinusBrady;
        _updateAlertBanner();
      } else if (currentHr > 100.0 && _currentRhythm != OscilloscopeRhythmType.sinusTachy) {
        _currentRhythm = OscilloscopeRhythmType.sinusTachy;
        _updateAlertBanner();
      } else if (currentHr >= 60.0 && currentHr <= 100.0 && _currentRhythm != OscilloscopeRhythmType.nsr) {
        _currentRhythm = OscilloscopeRhythmType.nsr;
        _updateAlertBanner();
      }
    }
  }

  void _updateAlertBanner() {
    if (_currentRhythm.isArrest) {
      _alertBannerText = '⚠️ CODE BLUE: PULSELESS ARREST (${_currentRhythm.badge}) — RESUSCITATION PROTOCOL ACTIVE';
      _alertBannerColor = const Color(0xFFFF1744);
    } else if (_currentRhythm == OscilloscopeRhythmType.vtach || _currentRhythm == OscilloscopeRhythmType.torsades) {
      _alertBannerText = '⚠️ TACHYARRHYTHMIA ALERT: ${_currentRhythm.label} — UNSTABLE HEMODYNAMICS';
      _alertBannerColor = const Color(0xFFFF9100);
    } else if (_currentRhythm == OscilloscopeRhythmType.hyperkalemia) {
      _alertBannerText = '⚠️ CRITICAL ELECTROLYTE: HYPERKALEMIA (K⁺ 7.2 mEq/L) — PEAKED T + WIDENED QRS (IV CALCIUM GLUCONATE)';
      _alertBannerColor = const Color(0xFFFF5252);
    } else if (_currentRhythm == OscilloscopeRhythmType.hypokalemia) {
      _alertBannerText = '⚠️ ELECTROLYTE DERANGEMENT: HYPOKALEMIA (K⁺ 2.4 mEq/L) — FLATTENED T + PROMINENT U-WAVE (IV KCl)';
      _alertBannerColor = const Color(0xFFFFB74D);
    } else if (_currentRhythm == OscilloscopeRhythmType.stemi) {
      _alertBannerText = '⚠️ CODE STEMI: ACUTE TRANSMURAL MI — PATHOLOGICAL Q + COVED ST ELEVATION (EMERGENCY CATH)';
      _alertBannerColor = const Color(0xFFFF1744);
    } else if (_currentRhythm == OscilloscopeRhythmType.ischemia) {
      _alertBannerText = '⚠️ ACUTE CORONARY SYNDROME: SUBENDOCARDIAL ISCHEMIA — ST DEPRESSION + T-INVERSION';
      _alertBannerColor = const Color(0xFFFF9100);
    } else if (_currentRhythm == OscilloscopeRhythmType.avb3Complete) {
      _alertBannerText = '⚠️ CRITICAL CONDUCTION BLOCK: 3° COMPLETE HEART BLOCK — PACEMAKER INDICATED';
      _alertBannerColor = const Color(0xFFFF5252);
    } else {
      _alertBannerText = null;
    }
  }

  void _switchRhythm(OscilloscopeRhythmType rhythm) {
    setState(() {
      _currentRhythm = rhythm;
      _updateAlertBanner();
      // Adjust heart rate to match rhythm
      if (rhythm.defaultHr > 0) {
        widget.onBpmChanged(rhythm.defaultHr.toDouble());
      }
    });
    widget.masterVitals?.applyRhythmOverride(rhythm);
    widget.onRhythmChanged?.call(rhythm);
  }

  void _deliver200JDefib() {
    setState(() {
      _showShockFlash = true;
    });

    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _showShockFlash = false;
          if (_currentRhythm.isShockable) {
            // Achieve ROSC back to NSR
            _currentRhythm = OscilloscopeRhythmType.nsr;
            widget.onBpmChanged(85.0);
            widget.masterVitals?.setHeartRate(85.0);
            widget.masterVitals?.setBloodPressure(120.0, 78.0);
            widget.masterVitals?.setSpo2(98.0);
            widget.masterVitals?.setRespiration(16.0, 42.0);
            _alertBannerText = '⚡ 200J BIPHASIC DELIVERED — ROSC ACHIEVED (NSR 85 BPM, EtCO₂ SURGED > 40 mmHg)';
            _alertBannerColor = const Color(0xFF00E676);
            widget.onDefibrillated?.call();
            widget.onRhythmChanged?.call(_currentRhythm);
          } else if (_currentRhythm == OscilloscopeRhythmType.asystole) {
            // Non-shockable arrest rhythm guard
            _alertBannerText = '⚠️ CRITICAL: ASYSTOLE IS NON-SHOCKABLE! RESUME CPR & EPINEPHRINE 1mg IV';
            _alertBannerColor = const Color(0xFFFF1744);
          } else {
            // Non-shockable organized rhythm guard
            _alertBannerText = '⚠️ NON-SHOCKABLE RHYTHM (${_currentRhythm.badge}) — DEFIBRILLATION WITHHELD';
            _alertBannerColor = const Color(0xFFFF9100);
          }
        });
      }
    });
  }

  void _toggleTcpPacing() {
    setState(() {
      _tcpActive = !_tcpActive;
      if (_tcpActive) {
        widget.onBpmChanged(70.0);
        widget.masterVitals?.setHeartRate(70.0);
        _alertBannerText = '⚡ TRANSCUTANEOUS PACING ACTIVE — VENTRICULAR CAPTURE AT 70 BPM';
        _alertBannerColor = const Color(0xFF69F0AE);
      } else {
        _updateAlertBanner();
      }
    });
  }

  void _generateBlindOptions() {
    final correct = _currentRhythm;
    final others = OscilloscopeRhythmType.values
        .where((r) => r != correct)
        .toList();
    others.shuffle(math.Random(_blindCaseIndex + 42));
    final choices = [correct, ...others.take(3)];
    final shift = (_blindCaseIndex * 2) % 4;
    _blindOptions = [
      ...choices.sublist(shift),
      ...choices.sublist(0, shift),
    ];
  }

  void _toggleBlindMode() {
    setState(() {
      _isBlindMode = !_isBlindMode;
      _blindSelectedOption = null;
      _blindSubmitted = false;
      if (_isBlindMode) {
        _generateBlindOptions();
      }
    });
  }

  void _selectBlindOption(int index) {
    if (_blindSubmitted) return;
    setState(() {
      _blindSelectedOption = index;
      _blindSubmitted = true;
      _blindScoreTotal++;
      if (_blindOptions[index] == _currentRhythm) {
        _blindScoreCorrect++;
      }
    });
  }

  void _nextBlindRhythm() {
    setState(() {
      _blindCaseIndex++;
      final nextRhythm =
          _blindRotationRhythms[_blindCaseIndex % _blindRotationRhythms.length];
      _currentRhythm = nextRhythm;
      if (nextRhythm.defaultHr > 0) {
        widget.onBpmChanged(nextRhythm.defaultHr.toDouble());
      }
      _blindSelectedOption = null;
      _blindSubmitted = false;
      _generateBlindOptions();
      _updateAlertBanner();
    });
    widget.onRhythmChanged?.call(_currentRhythm);
  }

  void _administerIvMedication(IvEmergencyMedication drug) {
    setState(() {
      _activeIvDrug = drug;
    });

    widget.masterVitals?.applyIvDrugEffect(drug);

    switch (drug) {
      case IvEmergencyMedication.adenosine:
        setState(() {
          _alertBannerText =
              '⚡ ADENOSINE 6 mg RAPID IV PUSH GIVEN — TRANSIENT AV NODAL BLOCK (2.5s ASYSTOLIC PAUSE)';
          _alertBannerColor = const Color(0xFFFFD600);
        });
        Future.delayed(const Duration(milliseconds: 1800), () {
          if (mounted) {
            setState(() {
              _currentRhythm = OscilloscopeRhythmType.nsr;
              widget.onBpmChanged(76.0);
              _alertBannerText =
                  '✅ ADENOSINE: AV NODAL RE-ENTRY BROKEN → NORMAL SINUS RHYTHM RESTORED (76 BPM)';
              _alertBannerColor = const Color(0xFF00E676);
              _drugOverrideSys = null;
              _drugOverrideDia = null;
              _drugOverrideSt = null;
            });
            widget.onRhythmChanged?.call(_currentRhythm);
          }
        });
        break;

      case IvEmergencyMedication.atropine:
        setState(() {
          widget.onBpmChanged(85.0);
          _alertBannerText =
              '✅ ATROPINE 1 mg IV PUSH — M2 MUSCARINIC ANTAGONIST: RATE ACCELERATED TO 85 BPM';
          _alertBannerColor = const Color(0xFF00E676);
          if (_currentRhythm == OscilloscopeRhythmType.sinusBrady) {
            _currentRhythm = OscilloscopeRhythmType.nsr;
            widget.onRhythmChanged?.call(_currentRhythm);
          }
        });
        break;

      case IvEmergencyMedication.norepinephrine:
        setState(() {
          _drugOverrideSys = 125.0;
          _drugOverrideDia = 82.0;
          _alertBannerText =
              '✅ NOREPINEPHRINE 4 mcg/min INFUSION — α1 VASOCONSTRICTION & β1 INOTROPY: ABP RESTORED TO 125/82 (MAP 96 mmHg)';
          _alertBannerColor = const Color(0xFF00E5FF);
        });
        break;

      case IvEmergencyMedication.nitroglycerin:
        final isRvInfarct = widget.scenario.id.contains('inferior_mi') ||
            widget.activeTerritory == EcgTerritoryLead.inferiorLeads;
        if (isRvInfarct) {
          setState(() {
            _drugOverrideSys = 72.0;
            _drugOverrideDia = 42.0;
            _alertBannerText =
                '⚠️ PRELOAD COLLAPSE: NITRATES CONTRAINDICATED IN RV INFARCTION! (ABP DROPPED TO 72/42 mmHg, MAP 52 mmHg)';
            _alertBannerColor = const Color(0xFFFF1744);
          });
        } else {
          setState(() {
            _drugOverrideSt = 0.4;
            _alertBannerText =
                '✅ NITROGLYCERIN 10 mcg/min — VENODILATION & PRELOAD REDUCTION (ST ELEVATION BLUNTED)';
            _alertBannerColor = const Color(0xFF00E5FF);
          });
        }
        break;

      case IvEmergencyMedication.amiodaroneHerg:
        setState(() {
          _currentRhythm = OscilloscopeRhythmType.torsades;
          widget.onBpmChanged(210.0);
          _drugOverrideSys = 68.0;
          _drugOverrideDia = 38.0;
          _alertBannerText =
              '⚠️ hERG / IKr CHANNEL BLOCKADE: QTc PROLONGED > 540 ms → TORSADES DE POINTES TRIGGERED';
          _alertBannerColor = const Color(0xFFFF9100);
        });
        widget.onRhythmChanged?.call(_currentRhythm);
        break;

      case IvEmergencyMedication.magnesiumSulfate:
        setState(() {
          _currentRhythm = OscilloscopeRhythmType.nsr;
          widget.onBpmChanged(80.0);
          _drugOverrideSys = 120.0;
          _drugOverrideDia = 78.0;
          _alertBannerText =
              '✅ IV MAGNESIUM SULFATE 2 g — MEMBRANE STABILIZATION: TORSADES TERMINATED → NSR (80 BPM)';
          _alertBannerColor = const Color(0xFF00E676);
        });
        widget.onRhythmChanged?.call(_currentRhythm);
        break;
    }
  }

  void _openStudyDossierDialog(BuildContext context, double sys, double dia) {
    showDialog(
      context: context,
      builder: (context) => StudyCardExportDialog.fromOscilloscopeRhythm(
        rhythm: _currentRhythm,
        sys: sys,
        dia: dia,
        bpm: widget.bpm,
        scenarioTitle: widget.scenario.title,
      ),
    );
  }

  double _computeEffectiveStElevation() {
    double baseSt;
    final mv = widget.masterVitals;

    if (mv != null && mv.activeSituation != CardiacClinicalSituation.normal) {
      switch (mv.activeSituation) {
        case CardiacClinicalSituation.anteriorStemi:
          switch (widget.activeTerritory) {
            case EcgTerritoryLead.v1V4Anterior:
              baseSt = 4.5;
              break;
            case EcgTerritoryLead.inferiorLeads:
              baseSt = -2.0;
              break;
            case EcgTerritoryLead.lateralLeads:
              baseSt = 1.2;
              break;
            case EcgTerritoryLead.leadII:
              baseSt = widget.scenario.stElevationMm > 0 ? widget.scenario.stElevationMm : 4.5;
              break;
          }
          break;
        case CardiacClinicalSituation.inferiorRvMi:
          switch (widget.activeTerritory) {
            case EcgTerritoryLead.inferiorLeads:
              baseSt = 3.8;
              break;
            case EcgTerritoryLead.v1V4Anterior:
              baseSt = -2.2;
              break;
            case EcgTerritoryLead.lateralLeads:
              baseSt = -1.5;
              break;
            case EcgTerritoryLead.leadII:
              baseSt = 3.8;
              break;
          }
          break;
        case CardiacClinicalSituation.hypertensiveCrisis:
          baseSt = -1.5;
          break;
        case CardiacClinicalSituation.cardiogenicShock:
          final isInf = widget.scenario.id.contains('inferior_mi');
          final isAnt = widget.scenario.id.contains('anterior_stemi') || widget.scenario.id.contains('anterior_mi');
          final isLmLesion = widget.scenario.id.contains('critical_lm') || widget.scenario.id.contains('lm_stenosis');
          if (isInf) {
            switch (widget.activeTerritory) {
              case EcgTerritoryLead.inferiorLeads:
              case EcgTerritoryLead.leadII:
                baseSt = 3.8;
                break;
              case EcgTerritoryLead.v1V4Anterior:
                baseSt = -2.2;
                break;
              case EcgTerritoryLead.lateralLeads:
                baseSt = -1.5;
                break;
            }
          } else if (isAnt) {
            switch (widget.activeTerritory) {
              case EcgTerritoryLead.v1V4Anterior:
                baseSt = 4.8;
                break;
              case EcgTerritoryLead.inferiorLeads:
                baseSt = -2.0;
                break;
              case EcgTerritoryLead.lateralLeads:
                baseSt = 1.2;
                break;
              case EcgTerritoryLead.leadII:
                baseSt = -1.8; // True reciprocal ST depression in inferior Lead II
                break;
            }
          } else if (isLmLesion) {
            baseSt = -2.0;
          } else {
            baseSt = 2.0;
          }
          break;
        case CardiacClinicalSituation.tamponade:
          baseSt = 1.0;
          break;
        case CardiacClinicalSituation.decompensatedHfref:
          baseSt = -0.5;
          break;
        default:
          baseSt = mv.stElevationMm;
          break;
      }
    } else if (widget.scenario.id.contains('anterior_stemi')) {
      switch (widget.activeTerritory) {
        case EcgTerritoryLead.v1V4Anterior:
          baseSt = 4.5;
          break;
        case EcgTerritoryLead.inferiorLeads:
          baseSt = -2.0;
          break;
        case EcgTerritoryLead.lateralLeads:
          baseSt = 1.2;
          break;
        case EcgTerritoryLead.leadII:
          baseSt = -1.8; // Reciprocal ST depression in Lead II during Anterior STEMI
          break;
      }
    } else if (widget.scenario.id.contains('inferior_mi')) {
      switch (widget.activeTerritory) {
        case EcgTerritoryLead.inferiorLeads:
          baseSt = 3.8;
          break;
        case EcgTerritoryLead.v1V4Anterior:
          baseSt = -2.2;
          break;
        case EcgTerritoryLead.lateralLeads:
          baseSt = -1.5;
          break;
        case EcgTerritoryLead.leadII:
          baseSt = -1.8; // Reciprocal ST depression in Lead II during Anterior STEMI
          break;
      }
    } else {
      baseSt = widget.scenario.stElevationMm;
    }

    if (widget.isRevascularized) {
      return baseSt * 0.25;
    }
    return baseSt;
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThemeNotifier.paletteOf(context);

    // Compute active hemodynamics from master vitals or fallback rhythm defaults
    final mv = widget.masterVitals;
    final isShock = widget.complication == AcuteComplicationState.cardiogenicShock;
    final baseSys = isShock ? 75.0 : (mv?.systolicBp ?? _currentRhythm.defaultSys.toDouble());
    final baseDia = isShock ? 48.0 : (mv?.diastolicBp ?? _currentRhythm.defaultDia.toDouble());
    final rawSys = _tcpActive ? 112.0 : baseSys;
    final rawDia = _tcpActive ? 70.0 : baseDia;
    final sys = _drugOverrideSys ?? rawSys;
    final dia = _drugOverrideDia ?? rawDia;
    final map = dia + (sys - dia) / 3.0;
    final spo2 = _tcpActive ? 97.0 : (mv?.spo2Pct ?? _currentRhythm.defaultSpo2);
    final etco2 = _tcpActive ? 38.0 : (mv?.etco2MmHg ?? _currentRhythm.defaultEtco2);
    final respRate = _tcpActive ? 14.0 : (mv?.respRate ?? 14.0);
    final effectiveSt = _drugOverrideSt ?? _computeEffectiveStElevation();

    final isPressureWire = widget.wireType == InterventionalWireType.pressureWireX;
    final isDamped = widget.scenario.isCatheterDamped ||
        widget.complication == AcuteComplicationState.lmVentricularization ||
        (widget.catheterType == GuideCatheterType.al1 &&
            (widget.scenario.id.contains('critical_lm') || widget.scenario.id.contains('lm_stenosis')));

    final isQrsActive = widget.cardiacPhase >= 0.255 && widget.cardiacPhase <= 0.295;
    final isThermal = _displayTheme == OscilloscopeDisplayTheme.thermalPaper;

    return Container(
      decoration: BoxDecoration(
        color: isThermal ? const Color(0xFFFFF1F1) : const Color(0xFF05080E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _showShockFlash
              ? Colors.white
              : (isThermal ? const Color(0xFFE57373) : palette.border),
          width: _showShockFlash ? 2.0 : 1.0,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Top Oscilloscope Header & Resuscitation Bar ─────────────────
            _buildMonitorHeader(sys, dia, map, effectiveSt, isPressureWire, isDamped, isQrsActive),

            // ── Flashing Code Blue / Tachyarrhythmia Alert Banner ───────────
            if (_alertBannerText != null) _buildAlertBanner(),

            // ── IV Emergency Infusion Pump (Ward Simulator) ──────────────────
            if (_isIvDrawerOpen) _buildIvInfusionDrawer(),

            if (_viewMode == EcgStripViewMode.twelveLeadAtlas)
              _build12LeadAtlasSection(sys, dia, map, effectiveSt, isThermal, respRate)
            else ...[
              // ── 14-Rhythm Hospital Selector Bar or Blind Exam Quiz ───────────
              _isBlindMode ? _buildBlindExamBar() : _buildRhythmSelectorBar(),

              // ── 5-Channel Canvas + Right ICU Parameter Tiles ────────────────
              SizedBox(
                height: 230,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Oscilloscope Waveforms Canvas with Draggable Calipers
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: AnimatedBuilder(
                              animation: _sweepController,
                              builder: (context, _) {
                                final sweepProgress = _isFrozen ? _caliper1X : _sweepController.value;
                                return CustomPaint(
                                  painter: _FiveChannelHospitalOscilloscopePainter(
                                    cardiacPhase: _isFrozen ? _lastPhase : widget.cardiacPhase,
                                    sweepProgress: sweepProgress,
                                    rhythm: _currentRhythm,
                                    stElevationMm: effectiveSt,
                                    isDamped: isDamped,
                                    systolicBp: sys,
                                    diastolicBp: dia,
                                    spo2Pct: spo2,
                                    etco2MmHg: etco2,
                                    leadLabel: widget.activeTerritory.label,
                                    wireType: widget.wireType,
                                    iabpActive: widget.iabpActive,
                                    ffrValue: widget.ffrValue,
                                    sweepSpeedMmS: _sweepSpeedMmS,
                                    gainMmMv: _ecgGainMmMv,
                                    tcpActive: _tcpActive,
                                    signalMode: _signalMode,
                                    displayTheme: _displayTheme,
                                    mainsHum: _mainsHum,
                                    bpm: widget.masterVitals?.heartRateBpm ?? widget.bpm,
                                    respRate: respRate,
                                    scenarioId: widget.scenario.id,
                                    isRevascularized: widget.isRevascularized,
                                  ),
                                );
                              },
                            ),
                          ),

                          // Electronic Calipers Overlay in Freeze Mode
                          if (_isFrozen)
                            Positioned.fill(
                              child: _buildCaliperOverlay(),
                            ),
                        ],
                      ),
                    ),

                    // Right-Hand ICU Numeric Parameter Tiles
                    _buildRightIcuNumericTiles(sys, dia, map, spo2, etco2, isQrsActive),
                  ],
                ),
              ),
            ],

            // ── Bottom Telemetry Secondary Controls Bar ─────────────────────
            _buildBottomControlsBar(sys, dia),
          ],
        ),
      ),
    );
  }

  Widget _modeToggleButton({
    required String label,
    required EcgStripViewMode mode,
    required Key key,
  }) {
    final isSel = _viewMode == mode;
    return InkWell(
      key: key,
      onTap: () => setState(() => _viewMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
        decoration: BoxDecoration(
          color: isSel ? const Color(0xFF00E5FF).withValues(alpha: 0.25) : Colors.transparent,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: isSel ? const Color(0xFF00E5FF) : Colors.transparent,
            width: isSel ? 1.0 : 0.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSel ? const Color(0xFF00E5FF) : Colors.white60,
            fontSize: 8.5,
            fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _build12LeadAtlasSection(
    double sys,
    double dia,
    double map,
    double effectiveSt,
    bool isThermal,
    double respRate,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── 14-Rhythm Selector Bar (also active inside 12-Lead Atlas) ───────
        _isBlindMode ? _buildBlindExamBar() : _buildRhythmSelectorBar(),

        // ── Atlas Callout Bar & Wave Chips ─────────────────────────────────
        _buildAtlasCalloutBar(effectiveSt),

        // ── 12-Lead Standard Grid Canvas ───────────────────────────────────
        SizedBox(
          height: 235,
          child: CustomPaint(
            painter: _TwelveLeadAtlasPainter(
              cardiacPhase: widget.cardiacPhase,
              stElevationMm: effectiveSt,
              scenario: widget.scenario,
              rhythm: _currentRhythm,
              selectedWaveFocus: _selectedWaveFocus,
              selectedLead: _selectedAtlasLead,
              displayTheme: _displayTheme,
              bpm: widget.masterVitals?.heartRateBpm ?? widget.bpm,
            ),
          ),
        ),

        // ── Diagnostic Vector Explanation Card ─────────────────────────────
        _buildAtlasDiagnosticVectorCard(effectiveSt),
      ],
    );
  }

  Widget _buildAtlasCalloutBar(double effectiveSt) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: const Color(0xFF080D14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Wave Focus Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Container(
                  key: const Key('ecg_atlas_active_rhythm_badge'),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: (_currentRhythm == OscilloscopeRhythmType.nsr
                            ? const Color(0xFF00E676)
                            : const Color(0xFFFFB300))
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: _currentRhythm == OscilloscopeRhythmType.nsr
                          ? const Color(0xFF00E676)
                          : const Color(0xFFFFB300),
                      width: 0.9,
                    ),
                  ),
                  child: Text(
                    _currentRhythm.label.toUpperCase(),
                    style: TextStyle(
                      color: _currentRhythm == OscilloscopeRhythmType.nsr
                          ? const Color(0xFF00E676)
                          : const Color(0xFFFFD54F),
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFF334155), width: 0.8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.waves_rounded, color: Color(0xFF00E5FF), size: 11),
                      SizedBox(width: 4),
                      Text(
                        'WAVE FOCUS:',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),

                // All Waves Chip (Resets Focus)
                _waveFocusChip(
                  label: 'All Waves',
                  focus: null,
                  key: const Key('ecg_wave_all'),
                  chipColor: const Color(0xFF94A3B8),
                ),
                const SizedBox(width: 4),

                // P Wave
                _waveFocusChip(
                  label: 'P Wave',
                  focus: EcgWaveFocus.pWave,
                  key: const Key('ecg_wave_p'),
                  chipColor: const Color(0xFF00E676),
                ),
                const SizedBox(width: 4),

                // PR Interval
                _waveFocusChip(
                  label: 'PR Interval',
                  focus: EcgWaveFocus.prInterval,
                  key: const Key('ecg_wave_pr'),
                  chipColor: const Color(0xFFFFB300),
                ),
                const SizedBox(width: 4),

                // QRS Complex
                _waveFocusChip(
                  label: 'QRS Complex',
                  focus: EcgWaveFocus.qrsComplex,
                  key: const Key('ecg_wave_qrs'),
                  chipColor: const Color(0xFFFF5252),
                ),
                const SizedBox(width: 4),

                // ST Segment
                _waveFocusChip(
                  label: 'ST Segment',
                  focus: EcgWaveFocus.stSegment,
                  key: const Key('ecg_wave_st'),
                  chipColor: const Color(0xFF94A3B8),
                ),
                const SizedBox(width: 4),

                // T Wave
                _waveFocusChip(
                  label: 'T Wave',
                  focus: EcgWaveFocus.tWave,
                  key: const Key('ecg_wave_t'),
                  chipColor: const Color(0xFF00E5FF),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),

          // Row 2: 12 Lead Focus Pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text(
                  'INSPECT LEAD:',
                  style: TextStyle(color: Colors.white38, fontSize: 8.0, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 6),
                ...['I', 'II', 'III', 'aVR', 'aVL', 'aVF', 'V1', 'V2', 'V3', 'V4', 'V5', 'V6'].map((lead) {
                  final isSel = lead == _selectedAtlasLead;
                  return Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: InkWell(
                      key: Key('ecg_atlas_lead_$lead'),
                      onTap: () => setState(() => _selectedAtlasLead = lead),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: isSel
                              ? const Color(0xFFFFB300).withValues(alpha: 0.25)
                              : Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(3),
                          border: Border.all(
                            color: isSel ? const Color(0xFFFFB300) : Colors.white24,
                            width: isSel ? 1.2 : 0.6,
                          ),
                        ),
                        child: Text(
                          lead,
                          style: TextStyle(
                            color: isSel ? const Color(0xFFFFB300) : Colors.white70,
                            fontSize: 8.5,
                            fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _waveFocusChip({
    required String label,
    required EcgWaveFocus? focus,
    required Key key,
    required Color chipColor,
  }) {
    final isSel = _selectedWaveFocus == focus;
    return InkWell(
      key: key,
      onTap: () => setState(() => _selectedWaveFocus = focus),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
        decoration: BoxDecoration(
          color: isSel ? chipColor.withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isSel ? chipColor : Colors.white24,
            width: isSel ? 1.4 : 0.7,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSel ? chipColor : Colors.white,
            fontSize: 8.5,
            fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildAtlasDiagnosticVectorCard(double effectiveSt) {
    final leadTerritory = _getLeadTerritory(_selectedAtlasLead);
    final focusDesc = _selectedWaveFocus != null
        ? '${_selectedWaveFocus!.label}: ${_selectedWaveFocus!.clinicalSummary}'
        : 'Full 12-Lead Diagnostic Trace: 25 mm/s · 10 mm/mV · Synchronized 1:1 Phase Playhead';

    String vectorPathology = 'Normal baseline vector: frontal plane axis +58° aligned with Lead II.';
    if (_currentRhythm == OscilloscopeRhythmType.hyperkalemia) {
      vectorPathology = 'Hyperkalemia (K+ > 6.5 mEq/L): Tall peaked tented T waves in V2–V5, flattened P waves, and widened QRS.';
    } else if (_currentRhythm == OscilloscopeRhythmType.hypokalemia) {
      vectorPathology = 'Hypokalemia (K+ < 2.5 mEq/L): Flattened/inverted T waves, ST depression, and prominent U waves in V2–V4.';
    } else if (_currentRhythm == OscilloscopeRhythmType.avb1) {
      vectorPathology = '1st-Degree AV Block: Prolonged PR interval (>200 ms) with 1:1 AV conduction across all 12 leads.';
    } else if (_currentRhythm == OscilloscopeRhythmType.svt) {
      vectorPathology = 'Supraventricular Tachycardia (SVT): Narrow-complex tachycardia >150 bpm with retrograde/buried P waves.';
    } else if (_currentRhythm == OscilloscopeRhythmType.afib) {
      vectorPathology = 'Atrial Fibrillation: Irregularly irregular R-R intervals with absent P waves and fibrillatory baseline.';
    } else if (_currentRhythm == OscilloscopeRhythmType.vtach) {
      vectorPathology = 'Monomorphic Ventricular Tachycardia: Wide QRS (>160 ms) with AV dissociation and concordance in V1–V6.';
    } else if (_currentRhythm == OscilloscopeRhythmType.avb3Complete) {
      vectorPathology = '3rd-Degree Complete Heart Block: Complete AV dissociation with slow ventricular escape rhythm.';
    } else if (widget.scenario.id.contains('anterior_mi')) {
      vectorPathology = 'Anterior STEMI (LAD): ST elevation in V1–V4 with hyperacute T waves; reciprocal depression in III & aVF.';
    } else if (widget.scenario.id.contains('inferior_mi')) {
      vectorPathology = 'Inferior STEMI (RCA): ST elevation in II, III, aVF (III > II); reciprocal ST depression in I & aVL.';
    } else if (widget.scenario.id.contains('critical_lm')) {
      vectorPathology = 'Critical LM Occlusion: aVR ST elevation >= 1.5 mm with diffuse subendocardial ST depression (I, II, V4-V6).';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: const BoxDecoration(
        color: Color(0xFF070B13),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFFFB300).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFFFFB300), width: 0.8),
            ),
            child: Text(
              'LEAD $_selectedAtlasLead · $leadTerritory',
              style: const TextStyle(
                color: Color(0xFFFFD54F),
                fontSize: 8.5,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  focusDesc,
                  style: const TextStyle(
                    color: Color(0xFF00E5FF),
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  vectorPathology,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 8.0,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getLeadTerritory(String lead) {
    switch (lead) {
      case 'I':
      case 'aVL':
        return 'High Lateral (LCx / Diagonal)';
      case 'II':
      case 'III':
      case 'aVF':
        return 'Inferior Wall (RCA / PDA)';
      case 'aVR':
        return 'Right Ventricular Outflow / Basal Septum';
      case 'V1':
      case 'V2':
        return 'Septal Territory (Proximal LAD)';
      case 'V3':
      case 'V4':
        return 'Anterior Wall / Apex (Mid LAD)';
      case 'V5':
      case 'V6':
        return 'Low Lateral Wall (Distal LAD / LCx)';
      default:
        return 'Standard 12-Lead';
    }
  }

  Widget _vitalsBadge({
    required String label,
    required String value,
    required Color color,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 9.5,
            fontFamily: 'monospace',
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _qrsSyncIndicator(bool active) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 60),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF00E676).withValues(alpha: 0.25) : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: active ? const Color(0xFF00E676) : Colors.white12,
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? const Color(0xFF00E676) : const Color(0xFF0B331A),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'QRS',
            style: TextStyle(
              color: active ? const Color(0xFF00E676) : Colors.white30,
              fontSize: 8.5,
              fontWeight: active ? FontWeight.bold : FontWeight.normal,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonitorHeader(
    double sys,
    double dia,
    double map,
    double effectiveSt,
    bool isPressureWire,
    bool isDamped,
    bool isQrsActive,
  ) {
    final isThermal = _displayTheme == OscilloscopeDisplayTheme.thermalPaper;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isThermal ? const Color(0xFFFFEBEE) : const Color(0xFF0C131D),
        border: Border(
          bottom: BorderSide(
            color: isThermal ? const Color(0xFFEF9A9A) : Colors.white12,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Icon(
              Icons.monitor_heart_rounded,
              color: isThermal ? const Color(0xFFB71C1C) : const Color(0xFF00E676),
              size: 16,
            ),
            const SizedBox(width: 6),
            Text(
              'CATH LAB TELEMETRY',
              style: TextStyle(
                color: isThermal ? const Color(0xFFB71C1C) : const Color(0xFF00E676),
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(width: 6),
            const CardiacInfoButton(
              topicId: 'viewport_telemetry',
              customLabel: 'Wiggers & ECG Info',
              size: 11,
            ),
            const SizedBox(width: 8),

            // Mode Selector: 5-Channel ICU Monitor vs. 12-Lead ECG Atlas
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF334155), width: 0.8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _modeToggleButton(
                    label: '5-CH ICU MONITOR',
                    mode: EcgStripViewMode.fiveChannelMonitor,
                    key: const Key('ecg_mode_five_channel'),
                  ),
                  const SizedBox(width: 2),
                  _modeToggleButton(
                    label: '12-LEAD ATLAS',
                    mode: EcgStripViewMode.twelveLeadAtlas,
                    key: const Key('ecg_mode_twelve_lead'),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),

            // Heart Rate with live R-Wave QRS Sync LED
            _vitalsBadge(
              label: 'HR',
              value: '${widget.bpm.round()} bpm',
              color: widget.bpm < 60
                  ? const Color(0xFFFFB300)
                  : (widget.bpm > 100
                      ? const Color(0xFFFF5252)
                      : const Color(0xFF00E676)),
            ),
            const SizedBox(width: 6),
            _qrsSyncIndicator(isQrsActive),
            const SizedBox(width: 10),

            _vitalsBadge(
              label: 'Ao BP',
              value: '${sys.round()}/${dia.round()} mmHg',
              color: isDamped
                  ? const Color(0xFFFF5252)
                  : const Color(0xFF00E5FF),
            ),
            const SizedBox(width: 10),
            _vitalsBadge(
              label: 'MAP',
              value: '${map.round()} mmHg',
              color: map < 65
                  ? const Color(0xFFFF5252)
                  : const Color(0xFF00E5FF),
            ),
            const SizedBox(width: 10),

            // ST-Segment elevation / depression readout
            _vitalsBadge(
              label: 'ST (${widget.activeTerritory.shortLabel})',
              value: '${effectiveSt >= 0 ? "+" : ""}${effectiveSt.toStringAsFixed(1)} mm',
              color: effectiveSt.abs() > 1.0
                  ? (effectiveSt > 0 ? const Color(0xFFFF1744) : const Color(0xFF38BDF8))
                  : const Color(0xFF00E676),
            ),

            // Pressure Wire Metrics (FFR & iFR)
            if (isPressureWire && widget.ffrValue != null) ...[
              const SizedBox(width: 10),
              _vitalsBadge(
                label: 'FFR (Pd/Pa)',
                value: widget.ffrValue!.toStringAsFixed(2),
                color: widget.ffrValue! <= 0.80
                    ? const Color(0xFFFF1744)
                    : const Color(0xFF00E676),
              ),
            ],

            if (isPressureWire && widget.ifrValue != null) ...[
              const SizedBox(width: 10),
              _vitalsBadge(
                label: 'iFR (WFP)',
                value: widget.ifrValue!.toStringAsFixed(2),
                color: widget.ifrValue! <= 0.89
                    ? const Color(0xFFFF9800)
                    : const Color(0xFF00E676),
              ),
            ],

            if (widget.wssDynes != null) ...[
              const SizedBox(width: 10),
              _vitalsBadge(
                label: 'WSS',
                value: '${widget.wssDynes!.toStringAsFixed(0)} dyn/cm²',
                color: widget.wssDynes! > 70.0
                    ? const Color(0xFFFFB300)
                    : const Color(0xFF38BDF8),
              ),
            ],

            if (widget.iabpActive) ...[
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF8B5CF6)),
                ),
                child: const Text(
                  'IABP 1:1 AUGMENTATION',
                  style: TextStyle(
                    color: Color(0xFFA78BFA),
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],

            const SizedBox(width: 12),

            // Defibrillator 200J Biphasic Button
            ElevatedButton.icon(
              onPressed: _deliver200JDefib,
              icon: const Icon(Icons.bolt_rounded, size: 13, color: Colors.white),
              label: Text(
                _currentRhythm.isShockable ? '200J DEFIB (SHOCKABLE)' : '200J BIPHASIC SHOCK',
                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, letterSpacing: 0.5),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _currentRhythm.isShockable ? const Color(0xFFFF1744) : const Color(0xFFD32F2F),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 8),

            // Transcutaneous Pacing (TCP) Toggle
            OutlinedButton.icon(
              onPressed: _toggleTcpPacing,
              icon: Icon(Icons.flash_on_rounded, size: 12, color: _tcpActive ? const Color(0xFF00E676) : Colors.white60),
              label: Text(
                _tcpActive ? 'TCP: 70 BPM (CAPTURED)' : 'TCP PACER (70 BPM)',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: _tcpActive ? const Color(0xFF00E676) : Colors.white70,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: _tcpActive ? const Color(0xFF00E676) : Colors.white24),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 8),

            // Freeze / Calipers Toggle
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _isFrozen = !_isFrozen;
                  if (_isFrozen) {
                    _sweepController.stop();
                  } else {
                    _sweepController.repeat();
                  }
                });
              },
              icon: Icon(_isFrozen ? Icons.play_arrow_rounded : Icons.ac_unit_rounded, size: 12, color: _isFrozen ? const Color(0xFF00E5FF) : Colors.white60),
              label: Text(
                _isFrozen ? 'UNFREEZE' : 'FREEZE CALIPERS',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                  color: _isFrozen ? const Color(0xFF00E5FF) : Colors.white70,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: _isFrozen ? const Color(0xFF00E5FF) : Colors.white24),
                backgroundColor: _isFrozen ? const Color(0xFF00E5FF).withValues(alpha: 0.15) : Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 8),

            // Sweep Speed Toggle (25 vs 50 mm/s)
            InkWell(
              onTap: () {
                setState(() {
                  _sweepSpeedMmS = (_sweepSpeedMmS == 25) ? 50 : 25;
                  final sweepSec = _sweepSpeedMmS == 50 ? 5 : 10;
                  _sweepController.duration = Duration(seconds: sweepSec);
                  if (!_isFrozen) {
                    _sweepController.repeat();
                  }
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white24),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'SWEEP: $_sweepSpeedMmS mm/s',
                  style: const TextStyle(color: Colors.white70, fontSize: 9, fontFamily: 'monospace'),
                ),
              ),
            ),
            const SizedBox(width: 6),

            // ECG Gain Toggle (5, 10, 20 mm/mV)
            InkWell(
              onTap: () => setState(() {
                if (_ecgGainMmMv == 5) {
                  _ecgGainMmMv = 10;
                } else if (_ecgGainMmMv == 10) {
                  _ecgGainMmMv = 20;
                } else {
                  _ecgGainMmMv = 5;
                }
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white24),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'GAIN: $_ecgGainMmMv mm/mV',
                  style: const TextStyle(color: Colors.white70, fontSize: 9, fontFamily: 'monospace'),
                ),
              ),
            ),
            const SizedBox(width: 10),

            // Heart Rate slider control
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Pace:', style: TextStyle(color: Colors.white54, fontSize: 9.5)),
                SizedBox(
                  width: 75,
                  child: SliderTheme(
                    data: SliderThemeData(
                      trackHeight: 2,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 4),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 7),
                      activeTrackColor: const Color(0xFF00E676),
                      inactiveTrackColor: Colors.white24,
                      thumbColor: const Color(0xFF00E676),
                    ),
                    child: Slider(
                      value: widget.bpm.clamp(45.0, 130.0),
                      min: 45.0,
                      max: 130.0,
                      onChanged: widget.onBpmChanged,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),

            // ── Realism Control 1: Signal Realism Mode Toggle ───────────────
            InkWell(
              key: const Key('oscilloscope_signal_mode_toggle'),
              onTap: () => setState(() {
                _signalMode = (_signalMode == OscilloscopeSignalMode.realBedside)
                    ? OscilloscopeSignalMode.cleanTextbook
                    : OscilloscopeSignalMode.realBedside;
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: _signalMode == OscilloscopeSignalMode.realBedside
                      ? const Color(0xFF00E676).withValues(alpha: 0.15)
                      : Colors.white.withValues(alpha: 0.05),
                  border: Border.all(
                    color: _signalMode == OscilloscopeSignalMode.realBedside
                        ? const Color(0xFF00E676)
                        : Colors.white24,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _signalMode == OscilloscopeSignalMode.realBedside
                          ? Icons.grain_rounded
                          : Icons.show_chart_rounded,
                      size: 11,
                      color: _signalMode == OscilloscopeSignalMode.realBedside
                          ? const Color(0xFF00E676)
                          : Colors.white70,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _signalMode == OscilloscopeSignalMode.realBedside
                          ? 'REAL BEDSIDE'
                          : 'CLEAN TEXTBOOK',
                      style: TextStyle(
                        color: _signalMode == OscilloscopeSignalMode.realBedside
                            ? const Color(0xFF00E676)
                            : Colors.white70,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // ── Realism Control 2: 60 Hz Mains Hum Filter Toggle ─────────────
            InkWell(
              key: const Key('oscilloscope_mains_hum_toggle'),
              onTap: () => setState(() => _mainsHum = !_mainsHum),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: _mainsHum
                      ? const Color(0xFFFF9100).withValues(alpha: 0.2)
                      : const Color(0xFF00E5FF).withValues(alpha: 0.1),
                  border: Border.all(
                    color: _mainsHum ? const Color(0xFFFF9100) : const Color(0xFF00E5FF),
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _mainsHum ? Icons.power_rounded : Icons.filter_alt_rounded,
                      size: 11,
                      color: _mainsHum ? const Color(0xFFFF9100) : const Color(0xFF00E5FF),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _mainsHum ? '60Hz HUM ON' : 'NOTCH FILTER ON',
                      style: TextStyle(
                        color: _mainsHum ? const Color(0xFFFF9100) : const Color(0xFF00E5FF),
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // ── Realism Control 3: Display Theme Toggle (CRT vs Thermal Paper) ─
            InkWell(
              key: const Key('oscilloscope_display_theme_toggle'),
              onTap: () => setState(() {
                _displayTheme = (_displayTheme == OscilloscopeDisplayTheme.icuPhosphor)
                    ? OscilloscopeDisplayTheme.thermalPaper
                    : OscilloscopeDisplayTheme.icuPhosphor;
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: isThermal
                      ? const Color(0xFFFFCDD2)
                      : const Color(0xFF1E293B),
                  border: Border.all(
                    color: isThermal
                        ? const Color(0xFFE53935)
                        : const Color(0xFF64748B),
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isThermal
                          ? Icons.receipt_long_rounded
                          : Icons.tv_rounded,
                      size: 11,
                      color: isThermal
                          ? const Color(0xFFB71C1C)
                          : const Color(0xFF38BDF8),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isThermal
                          ? 'THERMAL PAPER'
                          : 'ICU PHOSPHOR CRT',
                      style: TextStyle(
                        color: isThermal
                            ? const Color(0xFFB71C1C)
                            : const Color(0xFF38BDF8),
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      color: _alertBannerColor.withValues(alpha: 0.25),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 14, color: _alertBannerColor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              _alertBannerText!,
              style: TextStyle(
                color: _alertBannerColor,
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getRhythmChipColor(OscilloscopeRhythmType rhythm) {
    if (rhythm.isArrest) {
      return const Color(0xFFFF1744);
    } else if (rhythm == OscilloscopeRhythmType.vtach || rhythm == OscilloscopeRhythmType.torsades) {
      return const Color(0xFFFF9100);
    } else if (rhythm == OscilloscopeRhythmType.stemi) {
      return const Color(0xFFFF1744);
    } else if (rhythm == OscilloscopeRhythmType.hyperkalemia) {
      return const Color(0xFFFF5252);
    } else if (rhythm == OscilloscopeRhythmType.hypokalemia) {
      return const Color(0xFFFFB74D);
    } else if (rhythm == OscilloscopeRhythmType.ischemia) {
      return const Color(0xFFFF9100);
    } else if (rhythm == OscilloscopeRhythmType.avb3Complete || rhythm == OscilloscopeRhythmType.avb2Mobitz2) {
      return const Color(0xFFFF5252);
    } else if (rhythm == OscilloscopeRhythmType.afib || rhythm == OscilloscopeRhythmType.aflutter || rhythm == OscilloscopeRhythmType.svt) {
      return const Color(0xFFFFD740);
    } else {
      return const Color(0xFF00E676);
    }
  }

  Widget _buildRhythmSelectorBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: const Color(0xFF080D14),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF334155), width: 0.8),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.monitor_heart_rounded, color: Color(0xFF00E5FF), size: 11),
                SizedBox(width: 4),
                Text(
                  '8 CLASSIC ECGs:',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 8.5,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // ── The 8 Classic ECG Recognition Situations ───────────────
                  ...OscilloscopeRhythmType.classic8.map((rhythm) {
                    final isSelected = rhythm == _currentRhythm;
                    final chipColor = _getRhythmChipColor(rhythm);
                    return Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: InkWell(
                        key: Key('ecg_quick_${rhythm.id}'),
                        onTap: () => _switchRhythm(rhythm),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? chipColor.withValues(alpha: 0.25)
                                : Colors.white.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: isSelected ? chipColor : Colors.white24,
                              width: isSelected ? 1.4 : 0.7,
                            ),
                          ),
                          child: Text(
                            rhythm.badge,
                            style: TextStyle(
                              color: isSelected ? chipColor : Colors.white,
                              fontSize: 8.5,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),

                  // ── Separator for Remaining Rhythms ───────────────────────
                  Container(
                    height: 14,
                    width: 1,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    color: Colors.white24,
                  ),
                  const Text(
                    'MORE:',
                    style: TextStyle(color: Colors.white38, fontSize: 8, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 5),

                  // ── Other Rhythms in Library ──────────────────────────────
                  ...OscilloscopeRhythmType.values
                      .where((r) => !OscilloscopeRhythmType.classic8.contains(r))
                      .map((rhythm) {
                    final isSelected = rhythm == _currentRhythm;
                    final chipColor = _getRhythmChipColor(rhythm);
                    return Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: InkWell(
                        key: Key('ecg_more_${rhythm.id}'),
                        onTap: () => _switchRhythm(rhythm),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? chipColor.withValues(alpha: 0.25)
                                : Colors.white.withValues(alpha: 0.03),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: isSelected ? chipColor : Colors.white12,
                              width: isSelected ? 1.2 : 0.6,
                            ),
                          ),
                          child: Text(
                            rhythm.badge,
                            style: TextStyle(
                              color: isSelected ? chipColor : Colors.white60,
                              fontSize: 8.5,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRightIcuNumericTiles(
    double sys,
    double dia,
    double map,
    double spo2,
    double etco2,
    bool isQrsActive,
  ) {
    final hrVal = _tcpActive
        ? 70
        : (widget.masterVitals?.heartRateBpm.round() ??
            (_currentRhythm.defaultHr > 0
                ? _currentRhythm.defaultHr
                : widget.bpm.round()));
    final rrVal = _currentRhythm.isArrest
        ? 0
        : (widget.masterVitals?.respRate.round() ??
            (_currentRhythm == OscilloscopeRhythmType.sinusTachy ? 22 : 14));

    return Container(
      width: 140,
      decoration: const BoxDecoration(
        color: Color(0xFF090E17),
        border: Border(left: BorderSide(color: Colors.white12)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Tile 1: Heart Rate (HR)
            _icuParamTile(
              label: 'HR bpm',
              value: _currentRhythm.isArrest ? '---' : '$hrVal',
              unit: '60-100',
              color: const Color(0xFF00E676),
              trailing: AnimatedContainer(
                duration: const Duration(milliseconds: 60),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isQrsActive ? const Color(0xFF00E676) : const Color(0xFF052A15),
                ),
              ),
            ),
            const SizedBox(height: 5),

            // Tile 2: Invasive Blood Pressure (ABP)
            _icuParamTile(
              label: 'ABP Pa mmHg',
              value: _currentRhythm.isArrest ? '15/14' : '${sys.round()}/${dia.round()}',
              unit: 'MAP (${map.round()})',
              color: const Color(0xFFFF5252),
            ),
            const SizedBox(height: 5),

            // Tile 3: SpO2 Pleth
            _icuParamTile(
              label: 'SpO₂ %',
              value: _currentRhythm.isArrest ? '---' : '${spo2.round()}%',
              unit: 'Pleth Normal',
              color: const Color(0xFF00E5FF),
            ),
            const SizedBox(height: 5),

            // Tile 4: EtCO2 Capnography
            _icuParamTile(
              label: 'EtCO₂ mmHg',
              value: '${etco2.round()}',
              unit: 'RR $rrVal',
              color: const Color(0xFFFFAB40),
            ),
            const SizedBox(height: 5),

            // Tile 5: ECG Intervals
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('INTERVALS (II)', style: TextStyle(color: Colors.white38, fontSize: 7.5, fontFamily: 'monospace')),
                  const SizedBox(height: 2),
                  Text('PR: ${_currentRhythm == OscilloscopeRhythmType.hyperkalemia ? "215" : (_currentRhythm.id.contains("avb_1") ? "260" : "160")} ms', style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 8.5, fontFamily: 'monospace')),
                  Text('QRS: ${_currentRhythm == OscilloscopeRhythmType.hyperkalemia ? "148" : (_currentRhythm == OscilloscopeRhythmType.vtach ? "160" : (_currentRhythm == OscilloscopeRhythmType.avb3Complete ? "145" : "84"))} ms', style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 8.5, fontFamily: 'monospace')),
                  Text('QTc: ${_currentRhythm == OscilloscopeRhythmType.hypokalemia ? "490 (QU)" : (_currentRhythm == OscilloscopeRhythmType.torsades ? ">540" : "410")} ms', style: const TextStyle(color: Color(0xFF90CAF9), fontSize: 8.5, fontFamily: 'monospace')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _icuParamTile({
    required String label,
    required String value,
    required String unit,
    required Color color,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(color: color.withValues(alpha: 0.8), fontSize: 8, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 1),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              Text(
                value,
                style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
              ),
              Text(
                unit,
                style: const TextStyle(color: Colors.white38, fontSize: 7.5, fontFamily: 'monospace'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCaliperOverlay() {
    return LayoutBuilder(builder: (context, constraints) {
      final w = constraints.maxWidth;
      final c1Px = _caliper1X * w;
      final c2Px = _caliper2X * w;
      final deltaPx = (c2Px - c1Px).abs();
      // True Hospital Sweep: 10.0 seconds (10,000 ms) at 25 mm/s, or 5.0 seconds (5,000 ms) at 50 mm/s
      final totalSweepMs = _sweepSpeedMmS == 50 ? 5000.0 : 10000.0;
      final deltaT = (deltaPx / w) * totalSweepMs;
      final calcRate = deltaT > 50 ? (60000.0 / deltaT).round() : 0;

      return Stack(
        children: [
          // Caliper 1 Line
          Positioned(
            left: c1Px,
            top: 0,
            bottom: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: (details) {
                setState(() {
                  _caliper1X = math.max(0.02, math.min(0.98, _caliper1X + details.delta.dx / w));
                });
              },
              child: Container(
                width: 14,
                color: Colors.transparent,
                child: Center(
                  child: Container(
                    width: 2,
                    color: const Color(0xFF00E5FF),
                  ),
                ),
              ),
            ),
          ),

          // Caliper 2 Line
          Positioned(
            left: c2Px,
            top: 0,
            bottom: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragUpdate: (details) {
                setState(() {
                  _caliper2X = math.max(0.02, math.min(0.98, _caliper2X + details.delta.dx / w));
                });
              },
              child: Container(
                width: 14,
                color: Colors.transparent,
                child: Center(
                  child: Container(
                    width: 2,
                    color: const Color(0xFFFF4081),
                  ),
                ),
              ),
            ),
          ),

          // Measurement Floating Badge
          Positioned(
            left: math.min(c1Px, c2Px) + 8,
            top: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF00E5FF)),
              ),
              child: Text(
                'Δt: ${deltaT.round()} ms | Rate: $calcRate bpm',
                style: const TextStyle(
                  color: Color(0xFF00E5FF),
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _buildIvInfusionDrawer() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF0F1724),
        border: Border(bottom: BorderSide(color: Color(0xFF00E5FF), width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.medication_liquid_rounded, color: Color(0xFF00E5FF), size: 14),
              const SizedBox(width: 6),
              const Text(
                'IV EMERGENCY MEDICATION PUMP (WARD SIMULATOR)',
                style: TextStyle(
                  color: Color(0xFF00E5FF),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(width: 8),
              if (_activeIvDrug != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: _activeIvDrug!.color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: _activeIvDrug!.color),
                  ),
                  child: Text(
                    'ACTIVE: ${_activeIvDrug!.label}',
                    style: TextStyle(color: _activeIvDrug!.color, fontSize: 8.5, fontWeight: FontWeight.bold),
                  ),
                ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 16),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => setState(() => _isIvDrawerOpen = false),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: IvEmergencyMedication.values.map((drug) {
                final isSelected = _activeIvDrug == drug;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () => _administerIvMedication(drug),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isSelected ? drug.color.withValues(alpha: 0.2) : const Color(0xFF162030),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected ? drug.color : drug.color.withValues(alpha: 0.4),
                          width: isSelected ? 1.4 : 0.8,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.vaccines_rounded, color: drug.color, size: 13),
                              const SizedBox(width: 5),
                              Text(
                                drug.label,
                                style: TextStyle(
                                  color: drug.color,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Text(
                              drug.description,
                              style: const TextStyle(color: Colors.white60, fontSize: 8),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBlindExamBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      color: const Color(0xFF0C131E),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD600).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFFFFD600)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.quiz_rounded, color: Color(0xFFFFD600), size: 12),
                    const SizedBox(width: 4),
                    Text(
                      'BLIND ECG EXAM: CASE #${_blindCaseIndex + 1}',
                      style: const TextStyle(
                        color: Color(0xFFFFD600),
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF00E676).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Score: $_blindScoreCorrect / $_blindScoreTotal',
                  style: const TextStyle(
                    color: Color(0xFF00E676),
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Identify the rhythm from the live CRT strip using calipers. Labels are masked.',
                  style: TextStyle(color: Colors.white54, fontSize: 9.5, fontStyle: FontStyle.italic),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ElevatedButton.icon(
                icon: const Icon(Icons.skip_next_rounded, size: 14),
                label: const Text('Next Unknown Rhythm'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _nextBlindRhythm,
              ),
            ],
          ),
          const SizedBox(height: 6),
          // 4 Multiple Choice Chips
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: List.generate(_blindOptions.length, (idx) {
              final r = _blindOptions[idx];
              final isSel = _blindSelectedOption == idx;
              final isCorrect = r == _currentRhythm;
              Color bg = const Color(0xFF162030);
              Color border = Colors.white24;
              Color textCol = Colors.white70;

              if (_blindSubmitted) {
                if (isCorrect) {
                  bg = const Color(0xFF00E676).withValues(alpha: 0.25);
                  border = const Color(0xFF00E676);
                  textCol = const Color(0xFF00E676);
                } else if (isSel) {
                  bg = const Color(0xFFFF1744).withValues(alpha: 0.25);
                  border = const Color(0xFFFF1744);
                  textCol = const Color(0xFFFF5252);
                }
              } else if (isSel) {
                bg = const Color(0xFF00E5FF).withValues(alpha: 0.25);
                border = const Color(0xFF00E5FF);
                textCol = Colors.white;
              }

              final letters = ['A', 'B', 'C', 'D'];

              return InkWell(
                onTap: () => _selectBlindOption(idx),
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: border, width: isSel || (_blindSubmitted && isCorrect) ? 1.4 : 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${letters[idx]}. ',
                        style: TextStyle(
                          color: isSel || (_blindSubmitted && isCorrect) ? textCol : Colors.white38,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        r.label,
                        style: TextStyle(
                          color: textCol,
                          fontSize: 9.5,
                          fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                      if (_blindSubmitted && isCorrect) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.check_circle_rounded, color: Color(0xFF00E676), size: 13),
                      ],
                      if (_blindSubmitted && isSel && !isCorrect) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.cancel_rounded, color: Color(0xFFFF1744), size: 13),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ),
          if (_blindSubmitted) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _blindOptions[_blindSelectedOption!] == _currentRhythm
                    ? const Color(0xFF00E676).withValues(alpha: 0.15)
                    : const Color(0xFFFF9100).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: _blindOptions[_blindSelectedOption!] == _currentRhythm
                      ? const Color(0xFF00E676)
                      : const Color(0xFFFF9100),
                ),
              ),
              child: Text(
                _blindOptions[_blindSelectedOption!] == _currentRhythm
                    ? '🎯 CORRECT! Pathognomonic waveform signature: ${_currentRhythm.label} (${_currentRhythm.badge}). Note rhythm regularity, QRS duration, and hemodynamics.'
                    : '❌ INCORRECT. Correct Diagnosis: ${_currentRhythm.label}. Review the R-R interval, P-wave morphology, and QRS duration on Leads II & V1.',
                style: TextStyle(
                  color: _blindOptions[_blindSelectedOption!] == _currentRhythm
                      ? const Color(0xFF00E676)
                      : const Color(0xFFFFD600),
                  fontSize: 9.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomControlsBar(double sys, double dia) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: const BoxDecoration(
        color: Color(0xFF080D14),
        border: Border(top: BorderSide(color: Colors.white12)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            // Blind Diagnosis Mode Button
            InkWell(
              key: const Key('oscilloscope_blind_mode_toggle'),
              onTap: _toggleBlindMode,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: _isBlindMode
                      ? const Color(0xFFFFD600).withValues(alpha: 0.25)
                      : const Color(0xFF131D2E),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: _isBlindMode ? const Color(0xFFFFD600) : Colors.white24,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isBlindMode ? Icons.school_rounded : Icons.quiz_rounded,
                      size: 12,
                      color: _isBlindMode ? const Color(0xFFFFD600) : Colors.white70,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _isBlindMode ? 'EXIT BLIND EXAM' : '🎯 BLIND EXAM MODE',
                      style: TextStyle(
                        color: _isBlindMode ? const Color(0xFFFFD600) : Colors.white70,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // IV Emergency Drug Pump Button
            InkWell(
              key: const Key('oscilloscope_iv_pump_toggle'),
              onTap: () => setState(() => _isIvDrawerOpen = !_isIvDrawerOpen),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: _isIvDrawerOpen
                      ? const Color(0xFF00E5FF).withValues(alpha: 0.25)
                      : const Color(0xFF131D2E),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: _isIvDrawerOpen ? const Color(0xFF00E5FF) : Colors.white24,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.medication_liquid_rounded,
                      size: 12,
                      color: _isIvDrawerOpen ? const Color(0xFF00E5FF) : Colors.white70,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _isIvDrawerOpen ? 'CLOSE IV PUMP' : '💉 IV DRUG PUMP',
                      style: TextStyle(
                        color: _isIvDrawerOpen ? const Color(0xFF00E5FF) : Colors.white70,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Study Dossier & Anki Export Button
            InkWell(
              key: const Key('oscilloscope_study_dossier_btn'),
              onTap: () => _openStudyDossierDialog(context, sys, dia),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF10B981)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.menu_book_rounded, size: 12, color: Color(0xFF10B981)),
                    SizedBox(width: 4),
                    Text(
                      '📋 STUDY DOSSIER & ANKI',
                      style: TextStyle(
                        color: Color(0xFF10B981),
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),

            const Text('Territory:', style: TextStyle(color: Colors.white54, fontSize: 9)),
            const SizedBox(width: 6),
            ...EcgTerritoryLead.values.map((t) {
              final isSel = t == widget.activeTerritory;
              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: InkWell(
                  onTap: () => widget.onTerritoryChanged?.call(t),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: isSel ? const Color(0xFF00E676).withValues(alpha: 0.2) : Colors.transparent,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: isSel ? const Color(0xFF00E676) : Colors.white12),
                    ),
                    child: Text(
                      t.label,
                      style: TextStyle(
                        color: isSel ? const Color(0xFF00E676) : Colors.white60,
                        fontSize: 8.5,
                        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
              );
            }),
            const SizedBox(width: 12),

            // Legal Shield Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: Colors.white12),
              ),
              child: const Text(
                'SaMD 7-Pillar Shield: Educational Simulation Only',
                style: TextStyle(color: Colors.white38, fontSize: 8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CustomPainter: 5-Channel Hospital Oscilloscope (Lead II, V1, ABP, SpO2, EtCO2)
// ─────────────────────────────────────────────────────────────────────────────

class _FiveChannelHospitalOscilloscopePainter extends CustomPainter {
  final double cardiacPhase;
  final double sweepProgress;
  final OscilloscopeRhythmType rhythm;
  final double stElevationMm;
  final bool isDamped;
  final double systolicBp;
  final double diastolicBp;
  final double spo2Pct;
  final double etco2MmHg;
  final String leadLabel;
  final InterventionalWireType wireType;
  final bool iabpActive;
  final double? ffrValue;
  final int sweepSpeedMmS;
  final int gainMmMv;
  final bool tcpActive;
  final OscilloscopeSignalMode signalMode;
  final OscilloscopeDisplayTheme displayTheme;
  final bool mainsHum;
  final double bpm;
  final double respRate;
  final String scenarioId;
  final bool isRevascularized;

  _FiveChannelHospitalOscilloscopePainter({
    required this.cardiacPhase,
    required this.sweepProgress,
    required this.rhythm,
    required this.stElevationMm,
    required this.isDamped,
    required this.systolicBp,
    required this.diastolicBp,
    required this.spo2Pct,
    required this.etco2MmHg,
    required this.leadLabel,
    required this.wireType,
    required this.iabpActive,
    this.ffrValue,
    required this.sweepSpeedMmS,
    required this.gainMmMv,
    required this.tcpActive,
    required this.signalMode,
    required this.displayTheme,
    required this.mainsHum,
    required this.bpm,
    this.respRate = 14.0,
    this.scenarioId = '',
    this.isRevascularized = false,
  });

  bool get _isThermal => displayTheme == OscilloscopeDisplayTheme.thermalPaper;
  bool get _isReal => signalMode == OscilloscopeSignalMode.realBedside;

  @override
  void paint(Canvas canvas, Size size) {
    _drawGrid(canvas, size);

    // 5 Channel vertical layout slices
    final chHeight = size.height / 5.0;
    final r1 = Rect.fromLTWH(0, chHeight * 0.0, size.width, chHeight);
    final r2 = Rect.fromLTWH(0, chHeight * 1.0, size.width, chHeight);
    final r3 = Rect.fromLTWH(0, chHeight * 2.0, size.width, chHeight);
    final r4 = Rect.fromLTWH(0, chHeight * 3.0, size.width, chHeight);
    final r5 = Rect.fromLTWH(0, chHeight * 4.0, size.width, chHeight);

    _drawEcgLeadII(canvas, r1);
    _drawEcgPrecordialV1(canvas, r2);
    _drawArterialPressure(canvas, r3);
    _drawSpo2Pleth(canvas, r4);
    _drawEtco2Capno(canvas, r5);

    _drawSweepBeam(canvas, size);
  }

  void _drawGrid(Canvas canvas, Size size) {
    if (_isThermal) {
      // Authentic hospital pink thermal paper background & grid
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFFFF1F1),
      );
      final minorPaint = Paint()
        ..color = const Color(0xFFEF9A9A).withValues(alpha: 0.35)
        ..strokeWidth = 0.5;
      final majorPaint = Paint()
        ..color = const Color(0xFFE53935).withValues(alpha: 0.65)
        ..strokeWidth = 0.8;

      const minorStep = 4.0;
      const majorStep = 20.0;

      for (double x = 0; x < size.width; x += minorStep) {
        if ((x % majorStep).abs() > 0.01) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), minorPaint);
        }
      }
      for (double x = 0; x < size.width; x += majorStep) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), majorPaint);
      }
      for (double y = 0; y < size.height; y += minorStep) {
        if ((y % majorStep).abs() > 0.01) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), minorPaint);
        }
      }
      for (double y = 0; y < size.height; y += majorStep) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), majorPaint);
      }

      // Dividers between channels
      final divPaint = Paint()
        ..color = const Color(0xFFD32F2F).withValues(alpha: 0.35)
        ..strokeWidth = 0.8;
      final chH = size.height / 5.0;
      for (int i = 1; i < 5; i++) {
        canvas.drawLine(Offset(0, chH * i), Offset(size.width, chH * i), divPaint);
      }
    } else {
      // Classic dark ICU CRT monitor grid
      final minorPaint = Paint()
        ..color = const Color(0xFFEF5350).withValues(alpha: 0.04)
        ..strokeWidth = 0.5;
      final majorPaint = Paint()
        ..color = const Color(0xFFEF5350).withValues(alpha: 0.12)
        ..strokeWidth = 0.8;

      const minorStep = 4.0;
      const majorStep = 20.0;

      for (double x = 0; x < size.width; x += minorStep) {
        if ((x % majorStep).abs() > 0.01) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), minorPaint);
        }
      }
      for (double x = 0; x < size.width; x += majorStep) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), majorPaint);
      }
      for (double y = 0; y < size.height; y += minorStep) {
        if ((y % majorStep).abs() > 0.01) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), minorPaint);
        }
      }
      for (double y = 0; y < size.height; y += majorStep) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), majorPaint);
      }

      // Dividers between channels
      final divPaint = Paint()..color = Colors.white12..strokeWidth = 0.8;
      final chH = size.height / 5.0;
      for (int i = 1; i < 5; i++) {
        canvas.drawLine(Offset(0, chH * i), Offset(size.width, chH * i), divPaint);
      }
    }
  }

  void _drawEcgLeadII(Canvas canvas, Rect bounds) {
    final labelColor = _isThermal ? const Color(0xFF7F1D1D) : const Color(0xFF00E676);
    final traceColor = _isThermal ? const Color(0xFF111827) : const Color(0xFF00E676);
    _drawChannelLabel(canvas, bounds, 'ECG $leadLabel', labelColor);

    final baselineY = bounds.top + bounds.height * 0.76;
    final cursorX = sweepProgress * bounds.width;
    final numSamples = math.max(700, (bounds.width * 0.9).round());
    final gainScale = (gainMmMv / 10.0) * (bounds.height * 0.56);
    final totalSweepSeconds = sweepSpeedMmS == 50 ? 5.0 : 10.0;
    final hr = tcpActive ? 70.0 : (rhythm.defaultHr > 0 ? rhythm.defaultHr.toDouble() : bpm);
    final totalBeats = (hr / 60.0) * totalSweepSeconds;

    final paint = Paint()
      ..color = traceColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = _isThermal ? 1.6 : 1.5;

    Path? path;
    for (int i = 0; i <= numSamples; i++) {
      final x = (i / numSamples) * bounds.width;
      if (_inEraseGap(x, cursorX, bounds.width)) {
        if (path != null) { canvas.drawPath(path, paint); path = null; }
        continue;
      }
      final localPhase = ((x / bounds.width) * totalBeats) % 1.0;
      double v = 0.0;
      if (rhythm == OscilloscopeRhythmType.vfib) {
        v = 0.40 * math.sin(localPhase * 28.0) + 0.30 * math.sin(localPhase * 44.0 + (x * 0.05));
      } else if (rhythm == OscilloscopeRhythmType.asystole) {
        v = 0.01 * math.sin(localPhase * 3.0);
      } else if (rhythm == OscilloscopeRhythmType.vtach) {
        if (localPhase >= 0.15 && localPhase <= 0.42) {
          final tau = (localPhase - 0.15) / 0.27;
          v = 1.35 * math.sin(tau * math.pi);
        }
      } else if (rhythm == OscilloscopeRhythmType.torsades) {
        if (localPhase >= 0.15 && localPhase <= 0.42) {
          final tau = (localPhase - 0.15) / 0.27;
          final envelope = math.cos((x / bounds.width) * 4.0 * math.pi);
          v = 1.30 * math.sin(tau * math.pi) * envelope;
        }
      } else {
        v = CardiacHemodynamicEcgStrip.computeSyntheticEcgSample(localPhase, stElevationMm, rhythm: rhythm);
      }

      if (tcpActive && localPhase >= 0.22 && localPhase <= 0.24) {
        v += 2.2; // Pacing spike
      }

      // Authentic physiological signal realism
      if (_isReal) {
        // Respiratory baseline wander (0.22 Hz over 10s, scaled by RR)
        final respWander = 0.060 * math.sin((x / bounds.width) * (respRate / 14.0) * math.pi * 3.8 + sweepProgress * 2.8);
        // Skeletal muscle EMG & electrode micro-noise
        final emgNoise = 0.018 * math.sin(x * 1.83) + 0.012 * math.cos(x * 2.91) + 0.008 * math.sin(x * 5.43);
        // R-wave respiratory amplitude modulation (RSA ±6%)
        final rWaveMod = 1.0 + 0.06 * math.sin((x / bounds.width) * (respRate / 14.0) * math.pi * 3.8);
        // 60 Hz AC mains hum fuzz if enabled
        final hum = mainsHum ? (0.040 * math.sin(x * 3.77)) : 0.0;

        v = (v * rWaveMod) + respWander + emgNoise + hum;
      }

      final y = baselineY - (v * gainScale);
      if (path == null) {
        path = Path()..moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    if (path != null) canvas.drawPath(path, paint);
  }

  void _drawEcgPrecordialV1(Canvas canvas, Rect bounds) {
    final labelColor = _isThermal ? const Color(0xFF1E293B) : const Color(0xFF69F0AE);
    final traceColor = _isThermal ? const Color(0xFF1E293B) : const Color(0xFF69F0AE);
    _drawChannelLabel(canvas, bounds, 'ECG V1 PRECORDIAL', labelColor);

    final baselineY = bounds.top + bounds.height * 0.36;
    final cursorX = sweepProgress * bounds.width;
    final numSamples = math.max(700, (bounds.width * 0.9).round());
    final gainScale = (gainMmMv / 10.0) * (bounds.height * 0.58);
    final totalSweepSeconds = sweepSpeedMmS == 50 ? 5.0 : 10.0;
    final hr = tcpActive ? 70.0 : (rhythm.defaultHr > 0 ? rhythm.defaultHr.toDouble() : bpm);
    final totalBeats = (hr / 60.0) * totalSweepSeconds;

    final paint = Paint()
      ..color = traceColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = _isThermal ? 1.6 : 1.5;

    Path? path;
    for (int i = 0; i <= numSamples; i++) {
      final x = (i / numSamples) * bounds.width;
      if (_inEraseGap(x, cursorX, bounds.width)) {
        if (path != null) { canvas.drawPath(path, paint); path = null; }
        continue;
      }
      final localPhase = ((x / bounds.width) * totalBeats) % 1.0;
      double v1StMm = 0.0;
      if (scenarioId.contains('anterior_stemi') || scenarioId.contains('anterior_mi')) {
        v1StMm = isRevascularized ? 1.1 : 4.5;
      } else if (scenarioId.contains('inferior_mi')) {
        v1StMm = isRevascularized ? -0.45 : -1.8;
      }
      double v = CardiacHemodynamicEcgStrip.computePrecordialV1Sample(
        localPhase,
        rhythm,
        stShiftMm: v1StMm,
      );

      // Authentic physiological signal realism
      if (_isReal) {
        final respWander = 0.045 * math.sin((x / bounds.width) * (respRate / 14.0) * math.pi * 3.8 + sweepProgress * 2.8);
        final emgNoise = 0.014 * math.sin(x * 2.15) + 0.009 * math.cos(x * 3.17);
        final hum = mainsHum ? (0.035 * math.sin(x * 3.77)) : 0.0;
        v = v + respWander + emgNoise + hum;
      }

      final y = baselineY - (v * gainScale);
      if (path == null) {
        path = Path()..moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    if (path != null) canvas.drawPath(path, paint);
  }

  void _drawArterialPressure(Canvas canvas, Rect bounds) {
    final isPressureWire = wireType == InterventionalWireType.pressureWireX;
    final labelColor = _isThermal ? const Color(0xFF991B1B) : const Color(0xFFFF5252);
    final paColor = _isThermal ? const Color(0xFF991B1B) : const Color(0xFFFF5252);
    final pdColor = _isThermal ? const Color(0xFFB45309) : const Color(0xFFFFD740);

    _drawChannelLabel(
      canvas,
      bounds,
      isDamped ? 'ABP Pa (DAMPED)' : (isPressureWire ? 'ABP Pa (RED) / Pd (YEL)' : 'ABP Pa INVASIVE'),
      labelColor,
    );
    final cursorX = sweepProgress * bounds.width;
    final numSamples = math.max(700, (bounds.width * 0.9).round());
    final totalSweepSeconds = sweepSpeedMmS == 50 ? 5.0 : 10.0;
    final hr = tcpActive ? 70.0 : (rhythm.defaultHr > 0 ? rhythm.defaultHr.toDouble() : bpm);
    final totalBeats = (hr / 60.0) * totalSweepSeconds;

    final paPaint = Paint()..color = paColor..style = PaintingStyle.stroke..strokeWidth = _isThermal ? 1.6 : 1.5;
    final pdPaint = Paint()..color = pdColor..style = PaintingStyle.stroke..strokeWidth = _isThermal ? 1.6 : 1.5;

    Path? paPath;
    Path? pdPath;
    for (int i = 0; i <= numSamples; i++) {
      final x = (i / numSamples) * bounds.width;
      if (_inEraseGap(x, cursorX, bounds.width)) {
        if (paPath != null) { canvas.drawPath(paPath, paPaint); paPath = null; }
        if (pdPath != null) { canvas.drawPath(pdPath, pdPaint); pdPath = null; }
        continue;
      }
      final localPhase = ((x / bounds.width) * totalBeats) % 1.0;
      double pa = 0.0;
      if (rhythm == OscilloscopeRhythmType.asystole) {
        pa = 10.0;
      } else if (rhythm == OscilloscopeRhythmType.vfib) {
        pa = 15.0 + 1.5 * math.sin(localPhase * 30.0);
      } else {
        pa = CardiacHemodynamicEcgStrip.computeAorticPressure(localPhase, isDamped, iabpActive, systolicBp: systolicBp, diastolicBp: diastolicBp);
      }

      // Authentic arterial line realism
      if (_isReal) {
        // Respiratory swing across cycle (-5.0 mmHg)
        final respSwing = -5.0 * math.sin((x / bounds.width) * math.pi * 3.8);
        // Catheter fluid resonance ringing post systolic ejection
        double ringing = 0.0;
        if (localPhase >= 0.36 && localPhase <= 0.44) {
          ringing = 3.2 * math.sin((localPhase - 0.36) / 0.08 * 8.0 * math.pi) * (1.0 - (localPhase - 0.36) / 0.08);
        }
        pa = pa + respSwing + ringing;
      }

      final yPa = bounds.bottom - 4.0 - (((pa - 10.0) / 140.0).clamp(0.0, 1.0)) * (bounds.height * 0.76);
      if (paPath == null) {
        paPath = Path()..moveTo(x, yPa);
      } else {
        paPath.lineTo(x, yPa);
      }

      if (isPressureWire) {
        final drop = (ffrValue != null) ? (1.0 - ffrValue!) * 40.0 : 25.0;
        final pd = math.max(pa - drop, 12.0);
        final yPd = bounds.bottom - 4.0 - (((pd - 10.0) / 140.0).clamp(0.0, 1.0)) * (bounds.height * 0.76);
        if (pdPath == null) {
          pdPath = Path()..moveTo(x, yPd);
        } else {
          pdPath.lineTo(x, yPd);
        }
      }
    }
    if (paPath != null) canvas.drawPath(paPath, paPaint);
    if (pdPath != null) canvas.drawPath(pdPath, pdPaint);
  }

  void _drawSpo2Pleth(Canvas canvas, Rect bounds) {
    final labelColor = _isThermal ? const Color(0xFF0E7490) : const Color(0xFF00E5FF);
    final traceColor = _isThermal ? const Color(0xFF0E7490) : const Color(0xFF00E5FF);
    _drawChannelLabel(canvas, bounds, 'PLETH SpO₂', labelColor);

    final cursorX = sweepProgress * bounds.width;
    final numSamples = math.max(700, (bounds.width * 0.9).round());
    final totalSweepSeconds = sweepSpeedMmS == 50 ? 5.0 : 10.0;
    final hr = tcpActive ? 70.0 : (rhythm.defaultHr > 0 ? rhythm.defaultHr.toDouble() : bpm);
    final totalBeats = (hr / 60.0) * totalSweepSeconds;

    final paint = Paint()..color = traceColor..style = PaintingStyle.stroke..strokeWidth = _isThermal ? 1.6 : 1.5;
    Path? path;

    for (int i = 0; i <= numSamples; i++) {
      final x = (i / numSamples) * bounds.width;
      if (_inEraseGap(x, cursorX, bounds.width)) {
        if (path != null) { canvas.drawPath(path, paint); path = null; }
        continue;
      }
      final localPhase = ((x / bounds.width) * totalBeats) % 1.0;
      double pleth = CardiacHemodynamicEcgStrip.computePlethSample(localPhase, rhythm, spo2Pct);

      if (_isReal) {
        final plethMod = 0.025 * math.sin((x / bounds.width) * math.pi * 3.8);
        final plethJitter = 0.006 * math.sin(x * 1.5);
        pleth = math.max(0.0, math.min(1.0, pleth + plethMod + plethJitter));
      }

      final y = bounds.bottom - 4.0 - (pleth.clamp(0.0, 1.0)) * (bounds.height * 0.72);
      if (path == null) {
        path = Path()..moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    if (path != null) canvas.drawPath(path, paint);
  }

  void _drawEtco2Capno(Canvas canvas, Rect bounds) {
    final labelColor = _isThermal ? const Color(0xFFB45309) : const Color(0xFFFFAB40);
    final traceColor = _isThermal ? const Color(0xFFB45309) : const Color(0xFFFFAB40);
    _drawChannelLabel(canvas, bounds, 'CAPNO EtCO₂', labelColor);

    final cursorX = sweepProgress * bounds.width;
    final numSamples = math.max(700, (bounds.width * 0.9).round());
    final totalSweepSeconds = sweepSpeedMmS == 50 ? 5.0 : 10.0;
    final rrVal = rhythm.isArrest ? 0.0 : respRate;
    final totalBreaths = (rrVal / 60.0) * totalSweepSeconds;
    final hr = tcpActive ? 70.0 : (rhythm.defaultHr > 0 ? rhythm.defaultHr.toDouble() : bpm);
    final totalBeats = (hr / 60.0) * totalSweepSeconds;

    final paint = Paint()..color = traceColor..style = PaintingStyle.stroke..strokeWidth = _isThermal ? 1.6 : 1.5;
    Path? path;

    for (int i = 0; i <= numSamples; i++) {
      final x = (i / numSamples) * bounds.width;
      if (_inEraseGap(x, cursorX, bounds.width)) {
        if (path != null) { canvas.drawPath(path, paint); path = null; }
        continue;
      }
      final localRespPhase = ((x / bounds.width) * totalBreaths) % 1.0;
      final localCardiacPhase = ((x / bounds.width) * totalBeats) % 1.0;
      double etco2 = CardiacHemodynamicEcgStrip.computeEtco2Sample(localRespPhase, rhythm, etco2MmHg);

      if (_isReal) {
        final cardiogenicOsc = (localCardiacPhase > 0.20 && localCardiacPhase < 0.45) ? 0.7 * math.sin(localCardiacPhase * 40.0) : 0.0;
        etco2 = math.max(0.0, etco2 + cardiogenicOsc);
      }

      final y = bounds.bottom - 4.0 - ((etco2 / 45.0).clamp(0.0, 1.0)) * (bounds.height * 0.70);
      if (path == null) {
        path = Path()..moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    if (path != null) canvas.drawPath(path, paint);
  }

  void _drawChannelLabel(Canvas canvas, Rect bounds, String label, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(color: color, fontSize: 8, fontWeight: FontWeight.bold, fontFamily: 'monospace'),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(8, bounds.top + 3));
  }

  void _drawSweepBeam(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || sweepProgress.isNaN) return;
    final cursorX = (sweepProgress * size.width).clamp(0.0, size.width);
    final chHeight = size.height / 5.0;
    final totalSweepSeconds = sweepSpeedMmS == 50 ? 5.0 : 10.0;
    final hr = tcpActive ? 70.0 : (rhythm.defaultHr > 0 ? rhythm.defaultHr.toDouble() : bpm);
    final totalBeats = (hr / 60.0) * totalSweepSeconds;
    final rrVal = rhythm.isArrest ? 0.0 : respRate;
    final totalBreaths = (rrVal / 60.0) * totalSweepSeconds;

    // Erase beam line
    final beamPaint = Paint()
      ..color = _isThermal
          ? const Color(0xFFD32F2F).withValues(alpha: 0.60)
          : Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = _isThermal ? 1.5 : 1.2;
    canvas.drawLine(Offset(cursorX, 0), Offset(cursorX, size.height), beamPaint);

    // Glowing phosphor leading dots on each of the 5 channels
    final localPhase = ((cursorX / size.width) * totalBeats) % 1.0;
    final localRespPhase = ((cursorX / size.width) * totalBreaths) % 1.0;

    // Channel 1: Lead II
    final r1 = Rect.fromLTWH(0, chHeight * 0.0, size.width, chHeight);
    final v1 = (rhythm == OscilloscopeRhythmType.vfib)
        ? 0.40 * math.sin(localPhase * 28.0)
        : (rhythm == OscilloscopeRhythmType.asystole ? 0.0 : CardiacHemodynamicEcgStrip.computeSyntheticEcgSample(localPhase, stElevationMm, rhythm: rhythm));
    final y1 = (r1.top + r1.height * 0.76) - (v1 * (gainMmMv / 10.0) * (r1.height * 0.56));
    _drawPhosphorDot(canvas, Offset(cursorX, y1), _isThermal ? const Color(0xFF991B1B) : const Color(0xFF00E676));

    // Channel 2: V1 Precordial
    final r2 = Rect.fromLTWH(0, chHeight * 1.0, size.width, chHeight);
    final v2 = CardiacHemodynamicEcgStrip.computePrecordialV1Sample(localPhase, rhythm);
    final y2 = (r2.top + r2.height * 0.36) - (v2 * (gainMmMv / 10.0) * (r2.height * 0.58));
    _drawPhosphorDot(canvas, Offset(cursorX, y2), _isThermal ? const Color(0xFF1E293B) : const Color(0xFF69F0AE));

    // Channel 3: ABP
    final r3 = Rect.fromLTWH(0, chHeight * 2.0, size.width, chHeight);
    final pa = (rhythm == OscilloscopeRhythmType.asystole)
        ? 10.0
        : (rhythm == OscilloscopeRhythmType.vfib ? 15.0 : CardiacHemodynamicEcgStrip.computeAorticPressure(localPhase, isDamped, iabpActive, systolicBp: systolicBp, diastolicBp: diastolicBp));
    final y3 = r3.bottom - 4.0 - (((pa - 10.0) / 140.0).clamp(0.0, 1.0)) * (r3.height * 0.76);
    _drawPhosphorDot(canvas, Offset(cursorX, y3), _isThermal ? const Color(0xFF991B1B) : const Color(0xFFFF5252));

    // Channel 4: SpO2 Pleth
    final r4 = Rect.fromLTWH(0, chHeight * 3.0, size.width, chHeight);
    final pleth = CardiacHemodynamicEcgStrip.computePlethSample(localPhase, rhythm, spo2Pct);
    final y4 = r4.bottom - 4.0 - (pleth.clamp(0.0, 1.0)) * (r4.height * 0.72);
    _drawPhosphorDot(canvas, Offset(cursorX, y4), _isThermal ? const Color(0xFF0E7490) : const Color(0xFF00E5FF));

    // Channel 5: EtCO2 Capno
    final r5 = Rect.fromLTWH(0, chHeight * 4.0, size.width, chHeight);
    final etco2 = CardiacHemodynamicEcgStrip.computeEtco2Sample(localRespPhase, rhythm, etco2MmHg);
    final y5 = r5.bottom - 4.0 - ((etco2 / 45.0).clamp(0.0, 1.0)) * (r5.height * 0.70);
    _drawPhosphorDot(canvas, Offset(cursorX, y5), _isThermal ? const Color(0xFFB45309) : const Color(0xFFFFAB40));
  }

  void _drawPhosphorDot(Canvas canvas, Offset center, Color color) {
    if (center.dx.isNaN || center.dy.isNaN || center.dx.isInfinite || center.dy.isInfinite) return;
    if (_isThermal) {
      canvas.drawCircle(center, 3.2, Paint()..color = color);
      canvas.drawCircle(center, 1.6, Paint()..color = Colors.white);
    } else {
      // Luminous phosphor CRT beam halo
      canvas.drawCircle(center, 5.5, Paint()..color = color.withValues(alpha: 0.35));
      canvas.drawCircle(center, 3.2, Paint()..color = color.withValues(alpha: 0.85));
      canvas.drawCircle(center, 1.5, Paint()..color = Colors.white);
    }
  }

  bool _inEraseGap(double x, double cursorX, double totalW) {
    const gap = 20.0;
    if (cursorX + gap <= totalW) {
      return x >= cursorX && x <= cursorX + gap;
    } else {
      return x >= cursorX || x <= (cursorX + gap - totalW);
    }
  }

  @override
  bool shouldRepaint(covariant _FiveChannelHospitalOscilloscopePainter old) {
    return true;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// CustomPainter: 12-Lead Diagnostic ECG Atlas & Rhythm Strip
// ─────────────────────────────────────────────────────────────────────────────

class _TwelveLeadAtlasPainter extends CustomPainter {
  final double cardiacPhase;
  final double stElevationMm;
  final CardiacPathologyScenario scenario;
  final OscilloscopeRhythmType rhythm;
  final EcgWaveFocus? selectedWaveFocus;
  final String selectedLead;
  final OscilloscopeDisplayTheme displayTheme;
  final double bpm;

  _TwelveLeadAtlasPainter({
    required this.cardiacPhase,
    required this.stElevationMm,
    required this.scenario,
    required this.rhythm,
    this.selectedWaveFocus,
    required this.selectedLead,
    required this.displayTheme,
    required this.bpm,
  });

  bool get _isThermal => displayTheme == OscilloscopeDisplayTheme.thermalPaper;

  @override
  void paint(Canvas canvas, Size size) {
    // Background and Authentic ECG Grid
    _drawGrid(canvas, size);

    // 4 Columns x 3 Rows for standard 12 leads
    // Bottom row for continuous rhythm strip (Lead II) + interval highlight bars
    const cols = 4;
    const rows = 3;
    final gridHeight = size.height * 0.76;
    final rhythmHeight = size.height - gridHeight;
    final cellW = size.width / cols;
    final cellH = gridHeight / rows;

    // 12 Lead matrix arrangement:
    // Col 0: I, II, III
    // Col 1: aVR, aVL, aVF
    // Col 2: V1, V2, V3
    // Col 3: V4, V5, V6
    final matrix = [
      ['I', 'aVR', 'V1', 'V4'],
      ['II', 'aVL', 'V2', 'V5'],
      ['III', 'aVF', 'V3', 'V6'],
    ];

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final lead = matrix[r][c];
        final rect = Rect.fromLTWH(c * cellW, r * cellH, cellW, cellH);
        _drawLeadCell(canvas, rect, lead);
      }
    }

    // Continuous Lead II Rhythm Strip at bottom
    final rhythmRect = Rect.fromLTWH(0, gridHeight, size.width, rhythmHeight);
    _drawRhythmStrip(canvas, rhythmRect);

    // Synchronized Vertical Playhead Cursor across all rows
    final cursorX = ((cardiacPhase % 1.0) * cellW).clamp(0.0, cellW);
    final cursorPaint = Paint()
      ..color = const Color(0xFFFFD54F)
      ..strokeWidth = 1.5;
    for (int c = 0; c < cols; c++) {
      final x = c * cellW + cursorX;
      canvas.drawLine(Offset(x, 0), Offset(x, gridHeight), cursorPaint);
    }

    // Rhythm strip playhead
    final rhythmCursorX = ((cardiacPhase % 1.0) * size.width).clamp(0.0, size.width);
    canvas.drawLine(Offset(rhythmCursorX, gridHeight), Offset(rhythmCursorX, size.height - 14), cursorPaint);
  }

  void _drawGrid(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = _isThermal ? const Color(0xFFFFF1F1) : const Color(0xFF040810);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final minorPaint = Paint()
      ..color = _isThermal ? const Color(0xFFEF9A9A).withValues(alpha: 0.35) : const Color(0xFF1E3A5F).withValues(alpha: 0.30)
      ..strokeWidth = 0.5;
    final majorPaint = Paint()
      ..color = _isThermal ? const Color(0xFFE53935).withValues(alpha: 0.65) : const Color(0xFF00E5FF).withValues(alpha: 0.25)
      ..strokeWidth = 0.8;

    const minorStep = 4.0;
    const majorStep = 20.0;

    for (double x = 0; x < size.width; x += minorStep) {
      if ((x % majorStep).abs() > 0.01) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), minorPaint);
      }
    }
    for (double x = 0; x < size.width; x += majorStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), majorPaint);
    }
    for (double y = 0; y < size.height; y += minorStep) {
      if ((y % majorStep).abs() > 0.01) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), minorPaint);
      }
    }
    for (double y = 0; y < size.height; y += majorStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), majorPaint);
    }
  }

  void _drawLeadCell(Canvas canvas, Rect rect, String lead) {
    final isSelected = lead == selectedLead;

    // Boundary subtle divider
    canvas.drawRect(
      rect,
      Paint()
        ..color = isSelected ? const Color(0xFFFFB300).withValues(alpha: 0.4) : Colors.white12
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? 1.0 : 0.5,
    );

    // Wave focus shading
    if (selectedWaveFocus != null) {
      final f = selectedWaveFocus!;
      final shadeLeft = rect.left + f.startPhase * rect.width;
      final shadeWidth = (f.endPhase - f.startPhase) * rect.width;
      canvas.drawRect(
        Rect.fromLTWH(shadeLeft, rect.top, shadeWidth, rect.height),
        Paint()..color = f.color.withValues(alpha: 0.12),
      );
    }

    // Lead Label
    final tp = TextPainter(
      text: TextSpan(
        text: lead,
        style: TextStyle(
          color: isSelected ? const Color(0xFFFFD54F) : (_isThermal ? const Color(0xFFB71C1C) : const Color(0xFF00E676)),
          fontSize: 9.0,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(rect.left + 4, rect.top + 3));

    // Calibration step pulse at the start of cell (first 10 px)
    final baselineY = rect.top + rect.height * 0.55;
    final traceColor = _isThermal ? const Color(0xFF0F172A) : const Color(0xFF00E676);
    final tracePaint = Paint()
      ..color = traceColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final calPath = Path();
    calPath.moveTo(rect.left + 2, baselineY);
    calPath.lineTo(rect.left + 4, baselineY);
    calPath.lineTo(rect.left + 4, baselineY - 12); // 10 mm / 1 mV pulse
    calPath.lineTo(rect.left + 9, baselineY - 12);
    calPath.lineTo(rect.left + 9, baselineY);
    calPath.lineTo(rect.left + 12, baselineY);
    canvas.drawPath(calPath, tracePaint);

    // Synthesize waveform
    final wavePath = Path();
    final waveStartX = rect.left + 14;
    final waveW = rect.width - 16;
    const stepPx = 1.5;

    for (double x = 0; x <= waveW; x += stepPx) {
      final phase = x / waveW;
      final mv = CardiacHemodynamicEcgStrip.computeLeadSample(lead, phase, stElevationMm, scenario, rhythm: rhythm);
      final y = baselineY - (mv * 14.0); // 1.0 mV ~ 14 px

      if (x == 0) {
        wavePath.moveTo(waveStartX + x, y);
      } else {
        wavePath.lineTo(waveStartX + x, y);
      }
    }
    canvas.drawPath(wavePath, tracePaint);
  }

  void _drawRhythmStrip(Canvas canvas, Rect rect) {
    // Divider
    canvas.drawLine(
      Offset(0, rect.top),
      Offset(rect.width, rect.top),
      Paint()..color = const Color(0xFF00E5FF).withValues(alpha: 0.4)..strokeWidth = 1.0,
    );

    // Label: "II (RHYTHM STRIP - 25 mm/s · 10 mm/mV)"
    final tp = TextPainter(
      text: const TextSpan(
        text: 'II (RHYTHM STRIP · 25 mm/s · 10 mm/mV)',
        style: TextStyle(
          color: Color(0xFF00E5FF),
          fontSize: 8.5,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(4, rect.top + 3));

    final baselineY = rect.top + (rect.height - 14) * 0.52;
    final traceColor = _isThermal ? const Color(0xFF0F172A) : const Color(0xFF00E676);
    final tracePaint = Paint()
      ..color = traceColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final wavePath = Path();
    const beatsInStrip = 3.0;
    const stepPx = 1.5;

    for (double x = 0; x <= rect.width; x += stepPx) {
      final phase = (x / rect.width * beatsInStrip) % 1.0;
      final mv = CardiacHemodynamicEcgStrip.computeSyntheticEcgSample(phase, stElevationMm, rhythm: rhythm);
      final y = baselineY - (mv * 13.0);

      if (x == 0) {
        wavePath.moveTo(x, y);
      } else {
        wavePath.lineTo(x, y);
      }
    }
    canvas.drawPath(wavePath, tracePaint);

    // Bottom Interval Highlight Bars
    final barY = rect.bottom - 12;
    _drawIntervalBars(canvas, rect.width, barY);
  }

  void _drawIntervalBars(Canvas canvas, double totalW, double y) {
    final rrMs = (60000.0 / bpm.clamp(30.0, 220.0)).round();

    // 4 Interval highlight badges
    final intervals = [
      (label: 'PR: 160 ms (120-200)', col: const Color(0xFFFFB300)),
      (label: 'QRS: 84 ms (<120)', col: const Color(0xFFFF5252)),
      (label: 'QT/QTc: 390 ms (<440)', col: const Color(0xFF00E5FF)),
      (label: 'R-R: $rrMs ms', col: const Color(0xFF64748B)),
    ];

    double curX = 6.0;
    for (final it in intervals) {
      final tp = TextPainter(
        text: TextSpan(
          text: it.label,
          style: TextStyle(
            color: it.col,
            fontSize: 7.5,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final pillRect = Rect.fromLTWH(curX, y, tp.width + 8, 10);
      canvas.drawRRect(
        RRect.fromRectAndRadius(pillRect, const Radius.circular(2)),
        Paint()..color = it.col.withValues(alpha: 0.15),
      );
      tp.paint(canvas, Offset(curX + 4, y + 0.5));
      curX += tp.width + 12;
    }
  }

  @override
  bool shouldRepaint(covariant _TwelveLeadAtlasPainter old) {
    return old.cardiacPhase != cardiacPhase ||
        old.stElevationMm != stElevationMm ||
        old.scenario != scenario ||
        old.rhythm != rhythm ||
        old.selectedWaveFocus != selectedWaveFocus ||
        old.selectedLead != selectedLead ||
        old.displayTheme != displayTheme ||
        old.bpm != bpm;
  }
}
