// ignore_for_file: invalid_use_of_protected_member
part of 'reaction_animation_widget.dart';

extension _ReactionAnimationPlayerExt on _ReactionAnimationWidgetState {
  Widget _buildPlayerControls() {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Row 1 — Play/Pause + `<` Frame: [N/M] `>` + Full-Width Expanding Slider
            LayoutBuilder(
              builder: (context, constraints) {
                final playButton = FilledButton.icon(
                  key: const Key('qf-play-button'),
                  onPressed: () {
                    _claimKeyboard();
                    _togglePlay();
                  },
                  icon: Icon(
                    _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 16,
                  ),
                  label: Text(_playing ? 'Pause' : 'Play'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF4FC3F7).withValues(alpha: 0.2),
                    foregroundColor: const Color(0xFF4FC3F7),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                );
                final stepperControls = <Widget>[
                  _stepButton('<', 'Step back one frame (←)', () {
                    _claimKeyboard();
                    _animate(-1);
                  }),
                  const SizedBox(width: 6),
                  Tooltip(
                    message:
                        'Keyboard: Space plays and pauses, ← / → step one '
                        'frame, Shift + ← / → step ten, ↑ jumps to Start and ↓ to '
                        'End. Click a control first to give the player focus.',
                    child: const Text(
                      'Frame:',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _SpinBox(
                    key: const Key('qf-frame-spinbox'),
                    label: 'Frame',
                    value: _frame + 1,
                    min: 1,
                    max: _frameCount,
                    suffix: '/$_frameCount',
                    onChanged: (value) {
                      _claimKeyboard();
                      _showFrame(value - 1);
                    },
                  ),
                  const SizedBox(width: 6),
                  _stepButton('>', 'Step forward one frame (→)', () {
                    _claimKeyboard();
                    _animate(1);
                  }),
                ];
                final slider = SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: const Color(0xFF4FC3F7),
                    inactiveTrackColor: Colors.white.withValues(alpha: 0.1),
                    thumbColor: Colors.white,
                    trackHeight: 2,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                  ),
                  child: Slider(
                    value: _frame.toDouble(),
                    min: 0,
                    max: (_frameCount - 1).toDouble(),
                    divisions: _frameCount > 1 ? _frameCount - 1 : null,
                    label: '${_frame + 1}',
                    onChanged: (value) => _showFrame(value.round()),
                  ),
                );

                if (constraints.maxWidth >= 520) {
                  return Row(
                    children: [
                      playButton,
                      const SizedBox(width: 10),
                      ...stepperControls,
                      const SizedBox(width: 10),
                      Expanded(child: slider),
                    ],
                  );
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.center,
                      children: [playButton, ...stepperControls],
                    ),
                    slider,
                  ],
                );
              },
            ),
            const SizedBox(height: 6),

            // Row 2 — Range, FPS, Speed Multipliers, and Loop Mode spread horizontally
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Start:', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      _SpinBox(
                        key: const Key('qf-start-spinbox'),
                        label: 'Start frame',
                        value: _startFrame + 1,
                        min: 1,
                        max: _frameCount,
                        onChanged: _setStartFrame,
                      ),
                      const SizedBox(width: 4),
                      const Text('End:', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      _SpinBox(
                        key: const Key('qf-end-spinbox'),
                        label: 'End frame',
                        value: _endFrame + 1,
                        min: 1,
                        max: _frameCount,
                        onChanged: _setEndFrame,
                      ),
                      const SizedBox(width: 6),
                      const Text('Frame rate:', style: TextStyle(color: Colors.white54, fontSize: 11)),
                      _SpinBox(
                        key: const Key('qf-framerate-spinbox'),
                        label: 'Frame rate in frames per second',
                        value: _frameRate,
                        min: ReactionAnimationWidget.minFrameRate,
                        max: ReactionAnimationWidget.maxFrameRate,
                        onChanged: _setFrameRate,
                      ),
                      Text(
                        'FPS',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 11),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Icon(Icons.speed_rounded, size: 14, color: Color(0xFF4FC3F7)),
                      const Text('Speed:', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
                      for (final spd in const [0.10, 0.25, 0.50, 1.0, 2.0])
                        () {
                          final isSel = (_playbackSpeed - spd).abs() < 0.01;
                          final label = spd >= 1.0 ? '${spd.toInt()}x' : '${spd.toStringAsFixed(2)}x';
                          return InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () {
                              _claimKeyboard();
                              _setPlaybackSpeed(spd);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? const Color(0xFF4FC3F7).withValues(alpha: 0.25)
                                    : Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: isSel ? const Color(0xFF4FC3F7) : Colors.white.withValues(alpha: 0.1),
                                ),
                              ),
                              child: Text(
                                label,
                                style: TextStyle(
                                  color: isSel ? const Color(0xFF4FC3F7) : Colors.white60,
                                  fontSize: 10,
                                  fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                                ),
                              ),
                            ),
                          );
                        }(),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Icon(Icons.loop, size: 14, color: Colors.white38),
                      for (final mode in AnimationLoopMode.values) _loopChip(mode),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

  Widget _stepButton(String glyph, String tooltip, VoidCallback onTap) {
      return Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Text(
              glyph,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ),
        ),
      );
    }

}
