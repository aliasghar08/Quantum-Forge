// ignore_for_file: invalid_use_of_protected_member
part of 'reaction_animation_widget.dart';

extension _ReactionAnimationReadoutExt on _ReactionAnimationWidgetState {
  Widget _buildReadout() {
      final energy = _energyAtFrame;
      final absolute = _absoluteEnergyAtFrame;
      final isMobile = !kIsWeb && MediaQuery.of(context).size.width < 500;

      return Padding(
        padding: EdgeInsets.fromLTRB(isMobile ? 10 : 16, 4, isMobile ? 10 : 16, 2),
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 12, vertical: isMobile ? 6 : 8),
          decoration: BoxDecoration(
            color: const Color(0xFF4FC3F7).withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: const Color(0xFF4FC3F7).withValues(alpha: 0.25),
            ),
          ),
          child: SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                children: [
                  _infoItem('Frame', '${_frame + 1} / $_frameCount'),
                  _infoDivider(isMobile),
                  if (energy != null) ...[
                    _infoItem('Energy', '${energy.toStringAsFixed(2)} kcal·mol⁻¹'),
                    _infoDivider(isMobile),
                  ],
                  if (absolute != null) ...[
                    _infoItem('MLIP E', '${absolute.toStringAsFixed(4)} eV'),
                    _infoDivider(isMobile),
                  ],
                  _infoItem('Progress', '${_progressPercent.toStringAsFixed(1)}%'),
                  _infoDivider(isMobile),
                  _infoItem('Status', _playing ? 'Playing' : 'Stopped'),
                  _infoDivider(isMobile),
                  _infoItem('Speed', '$_effectiveFrameRate FPS'),
                  _infoDivider(isMobile),
                  _infoItem('Cycle', '${_cycleSeconds.toStringAsFixed(1)} s'),
                  _infoDivider(isMobile),
                  _infoItem('Loop', _loopMode.name),
                  _infoDivider(isMobile),
                  _infoItem(
                    'TS frame',
                    '${_transitionStateFrame + 1} / $_frameCount',
                  ),
                  _infoDivider(isMobile),
                  _infoItem('Bonds', '${_bondsForCurrentFrame().length}'),
                ],
              ),
            ),
          ),
        ),
      );
  }

  Widget _infoDivider(bool isMobile) {
    return Container(
      width: 1,
      height: 12,
      margin: EdgeInsets.symmetric(horizontal: isMobile ? 8 : 12),
      color: Colors.white.withValues(alpha: 0.14),
    );
  }

  Widget _infoItem(String label, String value) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.45),
              fontSize: 10,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFF4FC3F7),
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );
    }

  List<PerceivedBond> _bondsForCurrentFrame() {
      if (!_dynamicBonding) return _staticBonds;
      final atoms = _atomsAt(_frame);
      if (atoms.isEmpty) return const <PerceivedBond>[];
      return AvogadroBondPerception.perceive(atoms);
    }

}
