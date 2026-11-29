import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:quantum_forge/core/simulation/analytics_md_simulation.dart';
import 'package:quantum_forge/core/utils/xyz_parser.dart';
import 'package:quantum_forge/state/settings_provider.dart';
import 'package:quantum_forge/core/algorithms/solvent_properties.dart';

class MolecularViewerWidget extends StatefulWidget {
  final String? currentXyzData;
  final List<Atom>? atoms;
  final QuantumSettings? settings;
  final List<String>? trajectorySteps;
  final List<String>? stepNames;
  final bool showTrajectoryHeader;

  const MolecularViewerWidget({
    super.key,
    this.currentXyzData,
    this.atoms,
    this.settings,
    this.trajectorySteps,
    this.stepNames,
    this.showTrajectoryHeader = true,
  });

  @override
  State<MolecularViewerWidget> createState() => _MolecularViewerWidgetState();
}

class _MolecularViewerWidgetState extends State<MolecularViewerWidget> {
  double _rotationX = 0;
  double _rotationY = 0;
  double _scale = 60.0;
  double _lastPinchScale = 1.0;
  DateTime? _lastCanvasTapTime;
  bool _electronCloudMode = false;
  bool _showBondData = false;
  bool _showBondLabels = false;
  List<Atom> _atoms = [];
  List<Atom> _baseAtoms = [];
  final List<Atom> _selectedAtoms = [];

  bool _isLoading = false;

  // ── Encapsulated OOP Simulation Controller ────────────────────────────────
  late final AnalyticsMdSimulationController _simController;
  int _currentStepIndex = 1; // Default to Transition State
  late List<String> _steps;

  bool get _isPlaying => _simController.isPlaying;
  double get _playbackSpeed => _simController.playbackSpeed;

  @override
  void initState() {
    super.initState();
    _steps = widget.stepNames ?? ['Approach', 'Transition State', 'Products'];
    _currentStepIndex = _steps.length > 1 ? 1 : 0;
    _simController = AnalyticsMdSimulationController(
      initialFrames: widget.trajectorySteps,
      initialPlaybackSpeed: 0.5,
      autoPlay: true,
    );
    _simController.addListener(_onSimulationTick);
    _parseData();
  }

  @override
  void dispose() {
    _simController.removeListener(_onSimulationTick);
    _simController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MolecularViewerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentXyzData != widget.currentXyzData || oldWidget.atoms != widget.atoms) {
      _parseData();
    }
    if (oldWidget.trajectorySteps != widget.trajectorySteps && widget.trajectorySteps != null) {
      _simController.loadReaction(frames: widget.trajectorySteps!);
    }
  }

  void _onSimulationTick() {
    if (!mounted) return;
    setState(() {
      if (_steps.isNotEmpty && _simController.effectiveFrames.isNotEmpty) {
        _currentStepIndex = _simController.currentStageIndex % _steps.length;
        _updateConformationForStep(_steps[_currentStepIndex]);
      }
    });
  }

  void _setPlaybackSpeed(double speed) {
    _simController.setPlaybackSpeed(speed);
  }

  void _togglePlayPause() {
    _simController.togglePlayPause();
  }

  void _updateConformationForStep(String step) {
    if (widget.trajectorySteps != null && widget.trajectorySteps!.isNotEmpty) {
      final idx = _currentStepIndex % widget.trajectorySteps!.length;
      final xyz = widget.trajectorySteps![idx];
      XyzParser.parseAsync(xyz).then((parsed) {
        if (mounted) setState(() => _atoms = parsed);
      });
    } else if (_baseAtoms.isNotEmpty) {
      // Morph/shift coordinates slightly based on step index (Approach -> TS -> Products)
      // to give visual movement even with single-frame XYZ inputs
      final factor = _currentStepIndex == 0 ? -0.12 : (_currentStepIndex == 1 ? 0.0 : 0.12);
      setState(() {
        _atoms = _baseAtoms.map((a) {
          return a.copyWith(
            x: a.x + factor * (a.x == 0 ? 0.1 : a.x.sign * 0.18),
            y: a.y + factor * (a.y == 0 ? 0.1 : a.y.sign * 0.18),
            z: a.z + factor * 0.25,
          );
        }).toList();
      });
    }
  }

  void _fitMoleculeToViewport() {
    _simController.resetCamera();
    if (!mounted) return;
    setState(() {
      _scale = 60.0;
      _rotationX = 0;
      _rotationY = 0;
      _selectedAtoms.clear();
    });
  }

  Future<void> _parseData() async {
    if (widget.atoms != null) {
      if (mounted) {
        setState(() {
          _atoms = widget.atoms!;
          _baseAtoms = List.from(widget.atoms!);
          _isLoading = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitMoleculeToViewport());
      }
    } else if (widget.currentXyzData != null) {
      setState(() => _isLoading = true);
      final atoms = await XyzParser.parseAsync(widget.currentXyzData!);
      if (mounted) {
        setState(() {
          _atoms = atoms;
          _baseAtoms = List.from(atoms);
          _isLoading = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) => _fitMoleculeToViewport());
      }
    }
  }

  void _handleTap(TapUpDetails details, BoxConstraints constraints) {
    if (_atoms.isEmpty) return;

    final cx = constraints.maxWidth / 2;
    final cy = constraints.maxHeight / 2;

    double avgX = 0, avgY = 0, avgZ = 0;
    for (final a in _atoms) {
      avgX += a.x;
      avgY += a.y;
      avgZ += a.z;
    }
    avgX /= _atoms.length;
    avgY /= _atoms.length;
    avgZ /= _atoms.length;

    final cosX = math.cos(_rotationX);
    final sinX = math.sin(_rotationX);
    final cosY = math.cos(_rotationY);
    final sinY = math.sin(_rotationY);

    double maxDistSq = 0.0;
    for (final a in _atoms) {
      final dx = a.x - avgX;
      final dy = a.y - avgY;
      final dz = a.z - avgZ;
      final distSq = dx*dx + dy*dy + dz*dz;
      if (distSq > maxDistSq) maxDistSq = distSq;
    }

    final baseScale = (maxDistSq > 0.01)
        ? (math.min(constraints.maxWidth, constraints.maxHeight) * 0.78) /
            (2 * math.sqrt(maxDistSq))
        : 60.0;
    final dynamicScale = (baseScale * (_scale / 60.0)).clamp(20.0, 300.0);

    Atom? closestAtom;
    double minScreenDistSq = double.infinity;

    for (final atom in _atoms) {
      final dx = atom.x - avgX;
      final dy = atom.y - avgY;
      final dz = atom.z - avgZ;

      final rx = dx * cosY - dz * sinY;
      final rz1 = dx * sinY + dz * cosY;

      final ry = dy * cosX - rz1 * sinX;

      final screenX = cx + rx * dynamicScale;
      final screenY = cy + ry * dynamicScale;

      final tapDx = screenX - details.localPosition.dx;
      final tapDy = screenY - details.localPosition.dy;
      final tapDistSq = tapDx * tapDx + tapDy * tapDy;

      final radius = atom.radius * dynamicScale * 0.25;
      final tapRadiusSq = (radius * 1.5) * (radius * 1.5); 

      if (tapDistSq < tapRadiusSq && tapDistSq < minScreenDistSq) {
        minScreenDistSq = tapDistSq;
        closestAtom = atom;
      }
    }

    if (closestAtom != null) {
      final atom = closestAtom;
      setState(() {
        if (_selectedAtoms.contains(atom)) {
          _selectedAtoms.remove(atom);
        } else {
          if (_selectedAtoms.length < 3) {
            _selectedAtoms.add(atom);
          } else {
            _selectedAtoms.removeAt(0);
            _selectedAtoms.add(atom);
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.currentXyzData == null && widget.atoms == null) {
      return const Center(child: Text('No structure loaded.'));
    }

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Colors.cyanAccent));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showTrajectoryHeader)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: _buildTrajectoryHeader(),
              ),
            Expanded(
              child: ClipRect(
                child: Stack(
                  children: [
                  Listener(
                    onPointerPanZoomUpdate: (event) {
                      // macOS trackpad pinch gesture (dampened)
                      if (event.scale != 1.0) {
                        final factor = event.scale.clamp(0.6, 1.5);
                        setState(() {
                          _scale = (_scale * factor).clamp(30.0, 200.0);
                        });
                      }
                    },
                    onPointerSignal: (event) {
                      // Trackpad two-finger scroll or mouse wheel (dampened)
                      if (event is PointerScrollEvent) {
                        final dy = event.scrollDelta.dy.clamp(-60.0, 60.0);
                        setState(() {
                          _scale = (_scale * (1.0 - dy * 0.002))
                              .clamp(30.0, 200.0);
                        });
                      }
                    },
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onScaleStart: (details) {
                        _lastPinchScale = 1.0;
                      },
                      onScaleUpdate: (details) {
                        setState(() {
                          if (details.pointerCount >= 2 ||
                              (details.scale - 1.0).abs() > 0.008) {
                            // Pinch gesture (phone screen or trackpad)
                            final rawRatio = details.scale / _lastPinchScale;
                            final scaleFactor = rawRatio.clamp(0.7, 1.4);
                            _lastPinchScale = details.scale;
                            _scale = (_scale * scaleFactor).clamp(30.0, 200.0);
                          } else {
                            // Single-finger or mouse rotation
                            _rotationY += details.focalPointDelta.dx * 0.01;
                            _rotationX += details.focalPointDelta.dy * 0.01;
                          }
                        });
                      },
                      onDoubleTap: () {
                        setState(() {
                          _scale = 60.0;
                          _rotationX = 0;
                          _rotationY = 0;
                          _selectedAtoms.clear();
                        });
                      },
                      onTapUp: (details) {
                        final now = DateTime.now();
                        if (_lastCanvasTapTime != null &&
                            now.difference(_lastCanvasTapTime!).inMilliseconds < 350) {
                          _lastCanvasTapTime = null;
                          setState(() {
                            _scale = 60.0;
                            _rotationX = 0;
                            _rotationY = 0;
                            _selectedAtoms.clear();
                          });
                        } else {
                          _lastCanvasTapTime = now;
                          _handleTap(details, constraints);
                        }
                      },
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _MolecularPainter(
                            atoms: _atoms,
                            selectedAtoms: _selectedAtoms,
                            rotationX: _rotationX,
                            rotationY: _rotationY,
                            scale: _scale,
                            electronCloudMode: _electronCloudMode,
                            showBondData: _showBondData,
                            showBondLabels: _showBondLabels,
                            settings: widget.settings,
                          ),
                          size: Size.infinite,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Row(
                      children: [
                        const Text('Electron Cloud', style: TextStyle(color: Colors.white, fontSize: 12)),
                        Switch(
                          value: _electronCloudMode,
                          onChanged: (val) => setState(() => _electronCloudMode = val),
                          activeTrackColor: Colors.purpleAccent,
                        ),
                        const SizedBox(width: 8),
                        const Text('Bond Energies', style: TextStyle(color: Colors.white, fontSize: 12)),
                        Switch(
                          value: _showBondData,
                          onChanged: (val) => setState(() => _showBondData = val),
                          activeTrackColor: Colors.orangeAccent,
                        ),
                      ],
                    ),
                  ),
                  if (_selectedAtoms.isNotEmpty)
                    Positioned(
                      top: 50,
                      left: 12,
                      child: _buildMeasurementOverlay(),
                    ),
                ],
              ),
            ),
          ),
          if (_showBondData)
            _buildBondEnergiesPanel(),
          ],
        );
      },
    );
  }

  Widget _buildTrajectoryHeader() {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          'Reaction Mechanism',
          style: TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),

        // ── Play / Pause Button ──
        IconButton(
          onPressed: _togglePlayPause,
          icon: Icon(
            _isPlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
            color: const Color(0xFF00E676),
            size: 24,
          ),
          tooltip: _isPlaying ? 'Pause Animation' : 'Play Animation',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),

        // ── Step Navigator (< Transition State >) ──
        _buildStepPillButton(),

        // ── Speed Selector Chips (Analytics Style) ──
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [0.25, 0.5, 1.0, 2.0].map((speed) {
              final isSelected = _playbackSpeed == speed;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _setPlaybackSpeed(speed),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isSelected ? const Color(0xFF00E676).withValues(alpha: 0.25) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${speed}x',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? const Color(0xFF00E676) : Colors.white60,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // ── Bond # Toggle Chip ──
        ActionChip(
          key: const Key('qf-mol-viewer-bond-chip'),
          avatar: Icon(
            _showBondLabels ? Icons.label_rounded : Icons.label_outline_rounded,
            size: 13,
            color: _showBondLabels ? const Color(0xFF00E676) : Colors.white60,
          ),
          label: Text(
            'Bond #',
            style: TextStyle(
              fontSize: 11,
              color: _showBondLabels ? const Color(0xFF00E676) : Colors.white70,
              fontWeight: _showBondLabels ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          backgroundColor: _showBondLabels
              ? const Color(0xFF00E676).withValues(alpha: 0.15)
              : Colors.white.withValues(alpha: 0.05),
          side: BorderSide(
            color: _showBondLabels ? const Color(0xFF00E676) : Colors.white12,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: () {
            setState(() {
              _showBondLabels = !_showBondLabels;
            });
          },
        ),
      ],
    );
  }

  Widget _buildStepPillButton() {
    final currentName = _steps.isNotEmpty && _currentStepIndex < _steps.length
        ? _steps[_currentStepIndex]
        : 'Step ${_currentStepIndex + 1}';

    Color badgeColor = const Color(0xFF00E676);
    final lower = currentName.toLowerCase();
    if (lower.contains('approach') || lower.contains('reactant')) {
      badgeColor = const Color(0xFF4FC3F7);
    } else if (lower.contains('transition') || lower.contains('ts')) {
      badgeColor = const Color(0xFFFFB74D);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: badgeColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              if (_steps.isEmpty) return;
              setState(() {
                _currentStepIndex = (_currentStepIndex - 1 + _steps.length) % _steps.length;
                _updateConformationForStep(_steps[_currentStepIndex]);
              });
              if (_simController.effectiveFrames.isNotEmpty) {
                _simController.seekToStage(_currentStepIndex);
              }
            },
            child: const Padding(
              padding: EdgeInsets.all(2.0),
              child: Icon(Icons.chevron_left_rounded, size: 16, color: Colors.white70),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            currentName,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: badgeColor,
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              if (_steps.isEmpty) return;
              setState(() {
                _currentStepIndex = (_currentStepIndex + 1) % _steps.length;
                _updateConformationForStep(_steps[_currentStepIndex]);
              });
              if (_simController.effectiveFrames.isNotEmpty) {
                _simController.seekToStage(_currentStepIndex);
              }
            },
            child: const Padding(
              padding: EdgeInsets.all(2.0),
              child: Icon(Icons.chevron_right_rounded, size: 16, color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMeasurementOverlay() {
    String message = 'Selected: ${_selectedAtoms.map((a) => a.symbol).join("-")}';
    if (_selectedAtoms.length == 2) {
      final a1 = _selectedAtoms[0];
      final a2 = _selectedAtoms[1];
      final dist = math.sqrt(math.pow(a1.x-a2.x, 2) + math.pow(a1.y-a2.y, 2) + math.pow(a1.z-a2.z, 2));
      message += '\nDistance: ${dist.toStringAsFixed(3)} Å';
    } else if (_selectedAtoms.length == 3) {
      final a1 = _selectedAtoms[0];
      final a2 = _selectedAtoms[1]; // Vertex
      final a3 = _selectedAtoms[2];
      
      final v1x = a1.x - a2.x, v1y = a1.y - a2.y, v1z = a1.z - a2.z;
      final v2x = a3.x - a2.x, v2y = a3.y - a2.y, v2z = a3.z - a2.z;
      final dot = v1x*v2x + v1y*v2y + v1z*v2z;
      final mag1 = math.sqrt(v1x*v1x + v1y*v1y + v1z*v1z);
      final mag2 = math.sqrt(v2x*v2x + v2y*v2y + v2z*v2z);
      final angle = math.acos(dot / (mag1 * mag2)) * 180.0 / math.pi;
      message += '\nAngle: ${angle.toStringAsFixed(1)}°';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF4FC3F7).withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.4)),
          const SizedBox(width: 16),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.white54, size: 18),
            onPressed: () => setState(() => _selectedAtoms.clear()),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          )
        ],
      ),
    );
  }

  Widget _buildBondEnergiesPanel() {
    final bonds = <_CalculatedBond>[];
    int bondIdx = 1;
    for (int i = 0; i < _atoms.length; i++) {
      for (int j = i + 1; j < _atoms.length; j++) {
        final a1 = _atoms[i], a2 = _atoms[j];
        final dx = a1.x - a2.x, dy = a1.y - a2.y, dz = a1.z - a2.z;
        final dist = math.sqrt(dx*dx + dy*dy + dz*dz);
        final idealDist = a1.covalentRadius + a2.covalentRadius;
        if (dist < idealDist * 1.6) {
          bonds.add(_CalculatedBond(a1, a2, dist, idealDist, bondIdx++));
        }
      }
    }

    if (bonds.isEmpty) return const SizedBox.shrink();

    final solventData = SolventProperties.lookup(widget.settings?.solventModel);
    double scaleFactor = (widget.settings?.temperatureK != null ? (widget.settings!.temperatureK / 300.0) : 1.0) * solventData.barrierScaleFactor;
    if (widget.settings?.mlipModel == 'ANI-2x') scaleFactor *= 1.05;
    final chargeShift = (widget.settings?.charge ?? 0) * 1.5;

    return Container(
      width: double.infinity,
      height: 96,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Bond Energies', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Expanded(
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: bonds.map((b) {
                  final energy = 100 * math.exp(-2.0 * (b.dist - b.idealDist)) * scaleFactor + chargeShift;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: Colors.orangeAccent, shape: BoxShape.circle),
                        child: Text('${b.index}', style: const TextStyle(color: Colors.black87, fontSize: 9, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 6),
                      Text('${b.a1.symbol}–${b.a2.symbol}: ${energy.toStringAsFixed(1)} kcal·mol⁻¹',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 11)),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CalculatedBond {
  final Atom a1, a2;
  final double dist, idealDist;
  final int index;
  _CalculatedBond(this.a1, this.a2, this.dist, this.idealDist, this.index);
}


class _MolecularPainter extends CustomPainter {
  final List<Atom> atoms;
  final List<Atom> selectedAtoms;
  final double rotationX;
  final double rotationY;
  final double scale;
  final bool electronCloudMode;
  final bool showBondData;
  final bool showBondLabels;
  final QuantumSettings? settings;

  static final Map<Color, Paint> _basePaints = {};
  static final Map<Color, Paint> _glowPaints = {};
  static final Paint _borderPaint = Paint()
    ..color = Colors.black87
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.0;
  static final Paint _darkeningPaint = Paint()..style = PaintingStyle.fill;
  static final Rect _unitRect = const Rect.fromLTWH(-1, -1, 2, 2);

  _MolecularPainter({
    required this.atoms,
    required this.selectedAtoms,
    required this.rotationX,
    required this.rotationY,
    required this.scale,
    required this.electronCloudMode,
    required this.showBondData,
    this.showBondLabels = true,
    this.settings,
  });

  Paint _getBasePaint(Color color) {
    if (_basePaints.containsKey(color)) return _basePaints[color]!;
    final grad = RadialGradient(
      colors: [Colors.white.withValues(alpha: 0.8), color, color.withValues(alpha: 0.8)],
      stops: const [0.0, 0.4, 1.0],
      center: const Alignment(-0.3, -0.3),
    );
    final paint = Paint()..shader = grad.createShader(_unitRect);
    _basePaints[color] = paint;
    return paint;
  }

  Paint _getGlowPaint(Color color) {
    if (_glowPaints.containsKey(color)) return _glowPaints[color]!;
    final grad = RadialGradient(
      colors: [color.withValues(alpha: 0.4), color.withValues(alpha: 0.0)],
      stops: const [0.3, 1.0],
    );
    final paint = Paint()..shader = grad.createShader(const Rect.fromLTWH(-2.5, -2.5, 5.0, 5.0));
    _glowPaints[color] = paint;
    return paint;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Calculate center of mass to center the molecule
    double avgX = 0, avgY = 0, avgZ = 0;
    if (atoms.isNotEmpty) {
      for (final a in atoms) {
        avgX += a.x;
        avgY += a.y;
        avgZ += a.z;
      }
      avgX /= atoms.length;
      avgY /= atoms.length;
      avgZ /= atoms.length;
    }

    // Pre-calculate rotation sines and cosines
    final cosX = math.cos(rotationX);
    final sinX = math.sin(rotationX);
    final cosY = math.cos(rotationY);
    final sinY = math.sin(rotationY);

    // Calculate maximum distance from center of mass for stable auto-scaling
    double maxDistSq = 0.0;
    if (atoms.isNotEmpty) {
      for (final a in atoms) {
        final dx = a.x - avgX;
        final dy = a.y - avgY;
        final dz = a.z - avgZ;
        final distSq = dx*dx + dy*dy + dz*dz;
        if (distSq > maxDistSq) maxDistSq = distSq;
      }
    }

    final baseScale = (maxDistSq > 0.01)
        ? (math.min(size.width, size.height) * 0.78) / (2 * math.sqrt(maxDistSq))
        : 60.0;
    final dynamicScale = (baseScale * (scale / 60.0)).clamp(20.0, 300.0);

    // Project atoms
    final projected = <_ProjectedAtom>[];
    for (final atom in atoms) {
      // Center
      final dx = atom.x - avgX;
      final dy = atom.y - avgY;
      final dz = atom.z - avgZ;

      // Rotate Y
      final rx = dx * cosY - dz * sinY;
      final rz1 = dx * sinY + dz * cosY;

      // Rotate X
      final ry = dy * cosX - rz1 * sinX;
      final rz2 = dy * sinX + rz1 * cosX;

      projected.add(_ProjectedAtom(
        atom: atom,
        screenX: cx + rx * dynamicScale,
        screenY: cy + ry * dynamicScale,
        zDepth: rz2,
      ));
    }

    // Calculate Bonds dynamically
    final projectedBonds = <_ProjectedBond>[];
    int bondIndexCounter = 1;
    for (int i = 0; i < atoms.length; i++) {
      for (int j = i + 1; j < atoms.length; j++) {
        final a1 = atoms[i];
        final a2 = atoms[j];
        
        final dxRaw = a1.x - a2.x;
        final dyRaw = a1.y - a2.y;
        final dzRaw = a1.z - a2.z;
        final dist = math.sqrt(dxRaw*dxRaw + dyRaw*dyRaw + dzRaw*dzRaw);
        
        final idealDist = a1.covalentRadius + a2.covalentRadius;
        final threshold = idealDist * 1.6; // Allow bonds to stretch up to 1.6x their normal length during TS
        
        if (dist < threshold) {
          final p1 = projected[i];
          final p2 = projected[j];
          final avgZ = (p1.zDepth + p2.zDepth) / 2;
          
          bool isActive = dist > (idealDist * 1.15) && dist < threshold;
          
          projectedBonds.add(_ProjectedBond(
            p1: p1,
            p2: p2,
            zDepth: avgZ,
            distance: dist,
            isActive: isActive,
            idealDist: idealDist,
            index: bondIndexCounter++,
          ));
        }
      }
    }

    final items = <_ProjectedItem>[...projected, ...projectedBonds];
    // Sort by depth (painters algorithm)
    items.sort((a, b) => a.zDepth.compareTo(b.zDepth));

    // Draw
    for (final item in items) {
      if (item is _ProjectedBond) {
        if (electronCloudMode) continue;
        
        final paint = Paint()
          ..color = Colors.grey.withValues(alpha: 0.8)
          ..strokeWidth = 6.0
          ..strokeCap = StrokeCap.round;

        if (item.isActive) {
          _drawDashedLine(canvas, Offset(item.p1.screenX, item.p1.screenY), Offset(item.p2.screenX, item.p2.screenY), paint);
        } else {
          canvas.drawLine(Offset(item.p1.screenX, item.p1.screenY), Offset(item.p2.screenX, item.p2.screenY), paint);
        }
        
        if (showBondLabels || showBondData) {
          // Draw high-contrast bond number badge (#1, #2...)
          final badgeRadius = 8.5;
          final midX = (item.p1.screenX + item.p2.screenX) / 2;
          final midY = (item.p1.screenY + item.p2.screenY) / 2;
          
          canvas.drawCircle(
            Offset(midX, midY), 
            badgeRadius, 
            Paint()..color = const Color(0xFF0F172A),
          );
          canvas.drawCircle(
            Offset(midX, midY), 
            badgeRadius, 
            Paint()
              ..color = const Color(0xFF00E5FF)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.2,
          );
          
          final textSpan = TextSpan(
            text: '#${item.index}',
            style: const TextStyle(
              color: Color(0xFF00E5FF), 
              fontSize: 9.5, 
              fontWeight: FontWeight.bold,
            ),
          );
          final textPainter = TextPainter(text: textSpan, textDirection: TextDirection.ltr)..layout();
          textPainter.paint(canvas, Offset(midX - textPainter.width / 2, midY - textPainter.height / 2));
        }
      } else if (item is _ProjectedAtom) {
        final radius = item.atom.radius * scale * 0.25;
        final center = Offset(item.screenX, item.screenY);

        canvas.save();
        canvas.translate(center.dx, center.dy);
        canvas.scale(radius);

        canvas.drawCircle(Offset.zero, 1.0, _getBasePaint(item.atom.color));

        // Simple lighting effect based on Z depth via overlay
        final lightFactor = (item.zDepth + 10) / 20.0;
        final darkness = 1.0 - lightFactor.clamp(0.2, 1.0);
        if (darkness > 0) {
          _darkeningPaint.color = Colors.black.withValues(alpha: darkness * 0.5);
          canvas.drawCircle(Offset.zero, 1.0, _darkeningPaint);
        }

        if (electronCloudMode) {
          canvas.drawCircle(Offset.zero, 2.5, _getGlowPaint(item.atom.color));
        }
        
        canvas.restore();

        // Simple border (drawn outside scaled canvas to preserve 1.0 width)
        if (!electronCloudMode) {
          canvas.drawCircle(center, radius, _borderPaint);
          
          if (selectedAtoms.contains(item.atom)) {
            final highlightPaint = Paint()
              ..color = const Color(0xFF4FC3F7)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.0;
            canvas.drawCircle(center, radius + 4.0, highlightPaint);
          }
        }
      }
    }

    // Draw lines between selected atoms
    if (selectedAtoms.length > 1) {
      final pAtoms = selectedAtoms.map((a) => projected.firstWhere((p) => p.atom == a)).toList();
      final linePaint = Paint()
        ..color = const Color(0xFF4FC3F7).withValues(alpha: 0.8)
        ..strokeWidth = 4.0
        ..style = PaintingStyle.stroke;
      
      canvas.drawLine(Offset(pAtoms[0].screenX, pAtoms[0].screenY), Offset(pAtoms[1].screenX, pAtoms[1].screenY), linePaint);
      
      if (selectedAtoms.length == 3) {
        canvas.drawLine(Offset(pAtoms[1].screenX, pAtoms[1].screenY), Offset(pAtoms[2].screenX, pAtoms[2].screenY), linePaint);
      }
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    final dashWidth = 5.0;
    final dashSpace = 5.0;
    double distance = (p2 - p1).distance;
    final normalized = (p2 - p1) / distance;
    double startX = p1.dx;
    double startY = p1.dy;
    
    paint.strokeWidth = 4.0;
    paint.color = Colors.orangeAccent;
    
    while (distance >= 0) {
      canvas.drawLine(
        Offset(startX, startY),
        Offset(startX + normalized.dx * dashWidth, startY + normalized.dy * dashWidth),
        paint
      );
      startX += normalized.dx * (dashWidth + dashSpace);
      startY += normalized.dy * (dashWidth + dashSpace);
      distance -= (dashWidth + dashSpace);
    }
  }

  @override
  bool shouldRepaint(covariant _MolecularPainter oldDelegate) {
    return rotationX != oldDelegate.rotationX ||
        rotationY != oldDelegate.rotationY ||
        scale != oldDelegate.scale ||
        electronCloudMode != oldDelegate.electronCloudMode ||
        showBondData != oldDelegate.showBondData ||
        settings != oldDelegate.settings ||
        selectedAtoms != oldDelegate.selectedAtoms ||
        atoms != oldDelegate.atoms;
  }
}

abstract class _ProjectedItem {
  double get zDepth;
}

class _ProjectedAtom implements _ProjectedItem {
  final Atom atom;
  final double screenX;
  final double screenY;
  @override
  final double zDepth;

  _ProjectedAtom({
    required this.atom,
    required this.screenX,
    required this.screenY,
    required this.zDepth,
  });
}

class _ProjectedBond implements _ProjectedItem {
  final _ProjectedAtom p1;
  final _ProjectedAtom p2;
  @override
  final double zDepth;
  final double distance;
  final bool isActive;
  final double idealDist;
  final int index;

  _ProjectedBond({
    required this.p1,
    required this.p2,
    required this.zDepth,
    required this.distance,
    required this.isActive,
    required this.idealDist,
    required this.index,
  });
}
