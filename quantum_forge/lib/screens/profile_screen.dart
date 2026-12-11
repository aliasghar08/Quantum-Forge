import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:quantum_forge/core/services/file_picker_service.dart';
import 'package:quantum_forge/core/services/url_service.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/features/profile/data/user_profile_repository.dart';
import 'package:quantum_forge/features/profile/state/user_profile_provider.dart';
import 'package:quantum_forge/screens/auth_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  static Route<void> route() {
    return MaterialPageRoute<void>(
      settings: const RouteSettings(name: '/profile'),
      builder: (_) => const ProfileScreen(),
    );
  }

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  static const List<String> _tracks = [
    'Computational Chemistry',
    'MBBS',
    'Pharm-D',
    'DVM',
    'PhD / Postdoc',
    'Biomedical Engineering',
  ];

  late final TabController _tabController;
  final _nameCtrl = TextEditingController();
  final _institutionCtrl = TextEditingController();
  final _specialtyCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  String _selectedTrack = _tracks.first;
  String? _hydratedKey;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameCtrl.dispose();
    _institutionCtrl.dispose();
    _specialtyCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  void _syncControllers(UserProfileData profile) {
    final key =
        '${profile.uid ?? 'guest'}:${profile.displayName}:${profile.institution}:${profile.curriculumTrack}:${profile.specialty}:${profile.bio}';
    if (_hydratedKey == key) return;
    _hydratedKey = key;
    _nameCtrl.text = profile.displayName;
    _institutionCtrl.text = profile.institution;
    _specialtyCtrl.text = profile.specialty;
    _bioCtrl.text = profile.bio;
    _selectedTrack = _tracks.contains(profile.curriculumTrack)
        ? profile.curriculumTrack
        : _tracks.first;
  }

  Future<void> _pickAndUploadAvatar(UserProfileNotifier notifier) async {
    final picker = context.read<FilePickerService>();
    final picked =
        await picker.pickAcceptedFile('image/png,image/jpeg,image/webp');
    if (picked == null || picked.bytes == null) return;
    if (picked.bytes!.length > 5 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose an image under 5 MB.')),
      );
      return;
    }
    final ok = await notifier.uploadAvatar(picked.bytes!);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Profile avatar updated.'
              : 'Avatar update failed: ${notifier.error ?? 'Unknown error'}',
        ),
      ),
    );
  }

  Future<void> _pickAndUploadCredential(UserProfileNotifier notifier) async {
    final picker = context.read<FilePickerService>();
    final picked = await picker
        .pickAcceptedFile('.pdf,image/png,image/jpeg,image/webp');
    if (picked == null || picked.bytes == null) return;
    if (picked.bytes!.length > 5 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Credential file exceeds the 5 MB limit.'),
        ),
      );
      return;
    }
    final lower = picked.name.toLowerCase();
    final contentType = lower.endsWith('.pdf')
        ? 'application/pdf'
        : lower.endsWith('.png')
            ? 'image/png'
            : lower.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg';
    final ok = await notifier.uploadCredential(
      picked.bytes!,
      fileName: picked.name,
      contentType: contentType,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Credential "${picked.name}" uploaded.'
              : 'Upload failed: ${notifier.error ?? 'Unknown error'}',
        ),
      ),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static ImageProvider? _resolveAvatarImage(String? photoUrl) {
    if (photoUrl == null || photoUrl.trim().isEmpty) return null;
    if (photoUrl.startsWith('data:image/')) {
      final commaIdx = photoUrl.indexOf(',');
      if (commaIdx != -1) {
        try {
          final Uint8List raw = base64Decode(photoUrl.substring(commaIdx + 1));
          return MemoryImage(raw);
        } catch (_) {
          return null;
        }
      }
      return null;
    }
    return NetworkImage(photoUrl);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.watch<ThemeNotifier>().palette;
    final notifier = context.watch<UserProfileNotifier>();
    final profile = notifier.profile;
    _syncControllers(profile);

    final avatarImg = _resolveAvatarImage(profile.photoUrl);
    final initials = profile.displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2)
        .map((s) => s[0].toUpperCase())
        .join();

    return Scaffold(
      backgroundColor: palette.scaffold,
      appBar: AppBar(
        backgroundColor: palette.panel,
        elevation: 0,
        title: Text(
          'Researcher Profile & Cloud Storage',
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (profile.isGuest)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AuthScreen(
                        onLoginSuccess: () => Navigator.of(context).pop(),
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.login, size: 18),
                label: const Text('Sign In to Sync'),
              ),
            ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: palette.accent,
          unselectedLabelColor: palette.textMuted,
          indicatorColor: palette.accent,
          tabs: [
            const Tab(icon: Icon(Icons.person_outline), text: 'Profile'),
            Tab(
              icon: const Icon(Icons.verified_user_outlined),
              text: 'Credentials (${profile.credentials.length})',
            ),
            Tab(
              icon: const Icon(Icons.cloud_done_outlined),
              text: 'Cloud Exports (${profile.exports.length})',
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (notifier.uploadProgress != null)
            LinearProgressIndicator(
              value: notifier.uploadProgress,
              backgroundColor: palette.panelAlt,
              valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
            )
          else if (notifier.isLoading || notifier.isSaving)
            LinearProgressIndicator(
              backgroundColor: palette.panelAlt,
              valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
            ),
          if (profile.isGuest)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: palette.accent.withValues(alpha: 0.12),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: palette.accent, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Guest Mode — changes are saved locally in this browser. Sign in to sync avatars, trajectories, and exports to Firebase Cloud Storage.',
                      style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // ── Tab 1: Profile & Avatar ──────────────────────────────────
                SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: palette.panel,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 38,
                                  backgroundColor:
                                      palette.accent.withValues(alpha: 0.18),
                                  backgroundImage: avatarImg,
                                  child: avatarImg == null
                                      ? Text(
                                          initials.isEmpty ? 'QF' : initials,
                                          style: TextStyle(
                                            color: palette.accent,
                                            fontSize: 22,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        profile.displayName,
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        profile.email ?? 'Local Guest Session',
                                        style: TextStyle(
                                          color: palette.textMuted,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        children: [
                                          ElevatedButton.icon(
                                            onPressed: notifier.isSaving
                                                ? null
                                                : () => _pickAndUploadAvatar(
                                                    notifier),
                                            icon: const Icon(
                                                Icons.upload_rounded,
                                                size: 16),
                                            label: const Text('Upload Avatar'),
                                          ),
                                          if (profile.photoUrl != null &&
                                              profile.photoUrl!.isNotEmpty)
                                            OutlinedButton.icon(
                                              onPressed: notifier.isSaving
                                                  ? null
                                                  : () =>
                                                      notifier.removeAvatar(),
                                              icon: const Icon(
                                                  Icons.delete_outline,
                                                  size: 16),
                                              label: const Text('Remove'),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: palette.panel,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Academic & Clinical Identity',
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                TextField(
                                  controller: _nameCtrl,
                                  style: TextStyle(color: palette.textPrimary),
                                  decoration: const InputDecoration(
                                    labelText: 'Display Name',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _institutionCtrl,
                                  style: TextStyle(color: palette.textPrimary),
                                  decoration: const InputDecoration(
                                    labelText: 'Institution / Hospital / Lab',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  initialValue: _selectedTrack,
                                  dropdownColor: palette.panel,
                                  style: TextStyle(color: palette.textPrimary),
                                  decoration: const InputDecoration(
                                    labelText: 'Curriculum Track',
                                    border: OutlineInputBorder(),
                                  ),
                                  items: _tracks
                                      .map((t) => DropdownMenuItem(
                                            value: t,
                                            child: Text(t),
                                          ))
                                      .toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _selectedTrack = val);
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _specialtyCtrl,
                                  style: TextStyle(color: palette.textPrimary),
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Primary Specialty (e.g., Cardiology, Medicinal Chemistry)',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _bioCtrl,
                                  maxLines: 3,
                                  style: TextStyle(color: palette.textPrimary),
                                  decoration: const InputDecoration(
                                    labelText: 'Research / Clinical Focus Bio',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: ElevatedButton.icon(
                                    onPressed: notifier.isSaving
                                        ? null
                                        : () async {
                                            final ok =
                                                await notifier.updateProfile(
                                              displayName: _nameCtrl.text,
                                              institution:
                                                  _institutionCtrl.text,
                                              curriculumTrack: _selectedTrack,
                                              specialty: _specialtyCtrl.text,
                                              bio: _bioCtrl.text,
                                            );
                                            if (!context.mounted) return;
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  ok
                                                      ? 'Profile saved.'
                                                      : 'Save failed: ${notifier.error}',
                                                ),
                                              ),
                                            );
                                          },
                                    icon: const Icon(Icons.save_outlined,
                                        size: 18),
                                    label: const Text('Save Profile'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // ── Tab 2: Private Credentials ───────────────────────────────
                SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: palette.panel,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Institutional & Clinical Credentials',
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Stored privately under users/{uid}/profile/credentials/ (max 5 MB, PDF or image).',
                                        style: TextStyle(
                                          color: palette.textMuted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                ElevatedButton.icon(
                                  onPressed: notifier.isSaving
                                      ? null
                                      : () =>
                                          _pickAndUploadCredential(notifier),
                                  icon: const Icon(Icons.add_circle_outline,
                                      size: 16),
                                  label: const Text('Upload'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (profile.credentials.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(32),
                              child: Center(
                                child: Text(
                                  'No credentials uploaded yet.',
                                  style: TextStyle(color: palette.textMuted),
                                ),
                              ),
                            )
                          else
                            ...profile.credentials.map(
                              (cred) => Card(
                                color: palette.panel,
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  leading: Icon(Icons.description_outlined,
                                      color: palette.accent),
                                  title: Text(
                                    cred.name,
                                    style:
                                        TextStyle(color: palette.textPrimary),
                                  ),
                                  subtitle: Text(
                                    '${cred.contentType} • ${_formatBytes(cred.byteCount)}',
                                    style: TextStyle(color: palette.textMuted),
                                  ),
                                  trailing: IconButton(
                                    icon: Icon(Icons.delete_outline,
                                        color: palette.textMuted),
                                    onPressed: () =>
                                        notifier.deleteCredential(cred),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),

                // ── Tab 3: Cloud Storage & Exports ───────────────────────────
                SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: palette.panel,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: palette.border),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.storage_rounded,
                                    color: palette.accent, size: 28),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Cloud Storage Usage',
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${profile.exports.length} saved exports • ${profile.credentials.length} credentials • ${_formatBytes(profile.totalCloudBytes)} tracked',
                                        style: TextStyle(
                                          color: palette.textMuted,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (profile.exports.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(32),
                              child: Center(
                                child: Text(
                                  'No cloud exports saved yet. Use "Save Export to Cloud" in Reaction Workspace or 3D Clinical Labs.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: palette.textMuted),
                                ),
                              ),
                            )
                          else
                            ...profile.exports.map(
                              (exp) => Card(
                                color: palette.panel,
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  leading: Icon(Icons.cloud_download_outlined,
                                      color: palette.accent),
                                  title: Text(
                                    exp.name,
                                    style:
                                        TextStyle(color: palette.textPrimary),
                                  ),
                                  subtitle: Text(
                                    '${exp.source} • ${_formatBytes(exp.byteCount)}',
                                    style: TextStyle(color: palette.textMuted),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (exp.downloadUrl.isNotEmpty)
                                        IconButton(
                                          tooltip: 'Open Download URL',
                                          icon: Icon(Icons.open_in_new,
                                              color: palette.accent),
                                          onPressed: () =>
                                              UrlService.launch(
                                                  exp.downloadUrl),
                                        ),
                                      IconButton(
                                        tooltip: 'Delete Export',
                                        icon: Icon(Icons.delete_outline,
                                            color: palette.textMuted),
                                        onPressed: () =>
                                            notifier.deleteExport(exp),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
