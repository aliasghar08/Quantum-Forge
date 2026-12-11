// ignore_for_file: invalid_use_of_protected_member
part of 'reaction_animation_widget.dart';

extension _ReactionAnimationHeaderExt on _ReactionAnimationWidgetState {
  Widget _buildHeader() {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Wrap(
          spacing: 8.0,
          runSpacing: 8.0,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              onPressed: () {
                _claimKeyboard();
                _togglePlay();
              },
              icon: Icon(
                _playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded,
                color: const Color(0xFF00E676),
                size: 22,
              ),
              tooltip: _playing ? 'Pause Animation' : 'Play Animation',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
            _phaseChip(),
            _speedSelectorChips(),
            SizedBox(
              width: 100,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _phaseProgress,
                  minHeight: 4,
                  backgroundColor: Colors.white.withValues(alpha: 0.07),
                  valueColor: AlwaysStoppedAnimation(_phaseColor),
                ),
              ),
            ),
            _fragmentChip(),
            _displayTypePicker(),
            _palettePicker(),
            ActionChip(
              key: const Key('qf-bond-number-toggle'),
              avatar: Icon(
                _showBondNumbers ? Icons.label_rounded : Icons.label_outline_rounded,
                size: 13,
                color: _showBondNumbers ? const Color(0xFF00E676) : Colors.white60,
              ),
              label: Text(
                'Bond #',
                style: TextStyle(
                  fontSize: 11,
                  color: _showBondNumbers ? const Color(0xFF00E676) : Colors.white70,
                  fontWeight: _showBondNumbers ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              backgroundColor: _showBondNumbers
                  ? const Color(0xFF00E676).withValues(alpha: 0.15)
                  : Colors.white.withValues(alpha: 0.05),
              side: BorderSide(
                color: _showBondNumbers ? const Color(0xFF00E676) : Colors.white12,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              tooltip: 'Toggle 3D Bond Numbers (#1, #2...)',
              onPressed: () {
                _claimKeyboard();
                _setShowBondNumbers(!_showBondNumbers);
              },
            ),
            _iconButton(
              _showBondEnergies
                  ? Icons.analytics
                  : Icons.analytics_outlined,
              () {
                _claimKeyboard();
                setState(() => _showBondEnergies = !_showBondEnergies);
              },
              tooltip: 'Toggle Bond Energy Spectrum',
              key: const Key('qf-analysis-overlay'),
            ),
            CloudExportButton.json(
              exportName: 'reaction_trajectory_${DateTime.now().millisecondsSinceEpoch}.json',
              source: 'Reaction Workspace',
              dataBuilder: () => {
                'frame_count': widget.trajectoryFrames.length,
                'frames': widget.trajectoryFrames.take(5).toList(),
                if (widget.energyProfile != null)
                  'energies_kcal_mol': widget.energyProfile,
                'exported_at': DateTime.now().toIso8601String(),
              },
            ),
            _iconButton(Icons.center_focus_strong, () {
              _claimKeyboard();
              _viewerKey.currentState?.resetView();
            }, tooltip: 'Reset view (fit molecule)'),
            _iconButton(
              Icons.zoom_in,
              _viewerZoomIn,
              tooltip: 'Zoom in ( + )',
            ),
            _iconButton(
              Icons.zoom_out,
              _viewerZoomOut,
              tooltip: 'Zoom out ( − )',
            ),
            _iconButton(
              _viewerSettingsOpen ? Icons.close : Icons.tune,
              _toggleViewerSettings,
              tooltip: _viewerSettingsOpen
                  ? 'Close viewer settings'
                  : 'Viewer appearance',
            ),
          ],
        ),
      );
    }

  Widget _phaseChip() {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: _phaseColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _phaseColor.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                _claimKeyboard();
                _jumpToPreviousPhase();
              },
              child: const Padding(
                padding: EdgeInsets.all(2.0),
                child: Icon(Icons.chevron_left_rounded, size: 16, color: Colors.white70),
              ),
            ),
            const SizedBox(width: 2),
            Icon(_phaseIcon, color: _phaseColor, size: 14),
            const SizedBox(width: 4),
            Text(
              _phaseName,
              style: TextStyle(
                color: _phaseColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(width: 2),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                _claimKeyboard();
                _jumpToNextPhase();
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

  Widget _speedSelectorChips() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [0.1, 0.25, 0.5, 1.0, 2.0].map((speed) {
          final isSelected = (_playbackSpeed - speed).abs() < 0.001;
          final label = speed == 1.0 ? '1x' : (speed == 2.0 ? '2x' : '${speed}x');
          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              _claimKeyboard();
              _setPlaybackSpeed(speed);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFF00E676).withValues(alpha: 0.25)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                label,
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
    );
  }

  Widget _fragmentChip() {
      return Tooltip(
        message:
            'Distinct molecules, from the bonds Avogadro\'s perception rule '
            'produces on the first and last frame',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Text(
            '$_reactantFragments R → $_productFragments P',
            style: const TextStyle(color: Colors.white54, fontSize: 10),
          ),
        ),
      );
    }

  Widget _displayTypePicker() {
      return PopupMenuButton<AvogadroDisplayType>(
        key: const Key('qf-display-type'),
        tooltip: 'Display type (Avogadro)',
        color: const Color(0xFF1B1B22),
        onSelected: (type) {
          _claimKeyboard();
          _setDisplayType(type);
        },
        itemBuilder: (context) => [
          for (final type in AvogadroDisplayType.values)
            CheckedPopupMenuItem<AvogadroDisplayType>(
              value: type,
              checked: type == _displayType,
              child: Text(
                type.label,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.category_outlined,
                size: 13,
                color: Colors.white54,
              ),
              const SizedBox(width: 6),
              Text(
                _displayType.label,
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
              const Icon(Icons.arrow_drop_down, size: 16, color: Colors.white38),
            ],
          ),
        ),
      );
    }

  Widget _palettePicker() {
      return PopupMenuButton<NglPalette>(
        key: const Key('qf-palette'),
        tooltip: 'Element colours',
        color: const Color(0xFF1B1B22),
        onSelected: (palette) {
          _claimKeyboard();
          _setPalette(palette);
        },
        itemBuilder: (context) => [
          for (final palette in NglPalette.values)
            CheckedPopupMenuItem<NglPalette>(
              value: palette,
              checked: palette == _palette,
              child: Text(
                palette.label,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.palette_outlined, size: 13, color: Colors.white54),
              const SizedBox(width: 6),
              Text(
                _palette.label,
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
              const Icon(Icons.arrow_drop_down, size: 16, color: Colors.white38),
            ],
          ),
        ),
      );
    }

}
