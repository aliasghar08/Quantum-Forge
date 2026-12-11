import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/features/profile/data/user_profile_repository.dart';
import 'package:quantum_forge/features/profile/state/user_profile_provider.dart';
import 'package:quantum_forge/screens/profile_screen.dart';

class CloudExportButton extends StatefulWidget {
  final String exportName;
  final String source;
  final String contentType;
  final Uint8List Function() payloadBuilder;
  final bool compact;

  const CloudExportButton({
    super.key,
    required this.exportName,
    required this.source,
    required this.payloadBuilder,
    this.contentType = 'application/json',
    this.compact = true,
  });

  /// Convenience factory for JSON clinical/simulation snapshots.
  factory CloudExportButton.json({
    Key? key,
    required String exportName,
    required String source,
    required Map<String, dynamic> Function() dataBuilder,
    bool compact = true,
  }) {
    return CloudExportButton(
      key: key,
      exportName: exportName,
      source: source,
      contentType: 'application/json',
      compact: compact,
      payloadBuilder: () {
        final jsonStr = const JsonEncoder.withIndent('  ').convert(dataBuilder());
        return Uint8List.fromList(utf8.encode(jsonStr));
      },
    );
  }

  @override
  State<CloudExportButton> createState() => _CloudExportButtonState();
}

class _CloudExportButtonState extends State<CloudExportButton> {
  bool _saving = false;

  Future<void> _handleSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final bytes = widget.payloadBuilder();
      UserProfileNotifier? notifier;
      try {
        notifier = context.read<UserProfileNotifier>();
      } catch (_) {}

      final record = notifier != null
          ? await notifier.saveExport(
              name: widget.exportName,
              source: widget.source,
              bytes: bytes,
              contentType: widget.contentType,
            )
          : await UserProfileRepository().saveCloudExport(
              name: widget.exportName,
              source: widget.source,
              bytes: bytes,
              contentType: widget.contentType,
            );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            record != null
                ? 'Saved "${widget.exportName}" to Cloud Exports.'
                : 'Cloud export failed.',
          ),
          action: record != null
              ? SnackBarAction(
                  label: 'View',
                  onPressed: () {
                    Navigator.of(context).push(ProfileScreen.route());
                  },
                )
              : null,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return IconButton(
        tooltip: 'Save Export to Cloud',
        onPressed: _saving ? null : _handleSave,
        icon: _saving
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.cloud_upload_outlined, size: 20),
      );
    }
    return OutlinedButton.icon(
      onPressed: _saving ? null : _handleSave,
      icon: _saving
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.cloud_upload_outlined, size: 16),
      label: const Text('Save Export to Cloud'),
    );
  }
}
