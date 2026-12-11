// ============================================================================
// Professional Navigation Drawer
// ----------------------------------------------------------------------------
// Now theme-aware and settings-aware: colours come from the active quantum
// theme instead of hard-coded navy, the theme picker rebuilds live, and the
// gear icon opens the real settings screen rather than a single-dropdown dialog.
// ============================================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/features/profile/data/user_profile_repository.dart';
import 'package:quantum_forge/features/profile/state/user_profile_provider.dart';
import 'package:quantum_forge/screens/profile_screen.dart';

import 'package:quantum_forge/core/settings/app_settings_provider.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/core/services/feedback_service.dart';
import 'package:quantum_forge/screens/auth_screen.dart';
import 'package:quantum_forge/screens/settings_screen.dart';
import 'package:quantum_forge/screens/pharmacogenomics_screen.dart';
import 'package:quantum_forge/screens/osce_sandbox_screen.dart';
import 'package:quantum_forge/screens/ddi_split_screen.dart';
import 'package:quantum_forge/screens/cardio_cath_screen.dart';
import 'package:quantum_forge/screens/neuro_lab_screen.dart';
import 'package:quantum_forge/screens/nephro_lab_screen.dart';
import 'package:quantum_forge/screens/pulmo_vent_screen.dart';
import 'package:quantum_forge/screens/dental_screen.dart';
import 'package:quantum_forge/screens/ward_rounds_screen.dart';
import 'package:quantum_forge/core/widgets/quantum_forge_logo.dart';
import 'package:quantum_forge/core/services/url_service.dart';

enum NavDestination { library, newReaction, editor, history, methodValidation }

class ProfessionalDrawer extends StatelessWidget {
  final NavDestination current;
  final ValueChanged<NavDestination> onDestinationSelected;
  final bool controlsPanelOpen;
  final VoidCallback onToggleControls;

  const ProfessionalDrawer({
    super.key,
    required this.current,
    required this.onDestinationSelected,
    required this.controlsPanelOpen,
    required this.onToggleControls,
  });

  /// Auth state, or an empty stream when Firebase never came up.
  ///
  /// `FirebaseAuth.instance` throws `[core/no-app]` if
  /// `Firebase.initializeApp` has not completed — which happens when the Firebase
  /// JS SDK cannot be fetched (offline, blocked CDN) now that the app boots
  /// without waiting for it. A `StreamBuilder` whose stream getter throws takes
  /// down the whole rail, so the unavailable case is turned into "signed out"
  /// here: the rail offers the sign-in action, which is what a signed-out user
  /// sees anyway.
  Stream<User?> _authStateChanges() {
    try {
      return FirebaseAuth.instance.authStateChanges();
    } catch (error) {
      debugPrint('Auth state unavailable, treating as signed out: $error');
      return const Stream<User?>.empty();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.watch<ThemeNotifier>().palette;
    final settings = context.watch<AppSettingsNotifier>().settings;
    final showTooltips = settings.showTooltips;
    final gap = settings.gap;

    return Drawer(
      backgroundColor: palette.drawer,
      width: _drawerWidth(context),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: palette.drawerGradient,
          ),
          border: Border(right: BorderSide(color: palette.border)),
        ),
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Header ───────────────────────────────────────────────────────
                  Container(
                    padding: EdgeInsets.fromLTRB(20, gap(48), 20, gap(20)),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: palette.border)),
              ),
              child: Row(
                children: [
                  const QuantumForgeLogo(size: 38, borderRadius: 10),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'QuantumForge',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          palette.family,
                          style: TextStyle(
                            color: palette.accent,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            SizedBox(height: gap(16)),

            Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: gap(8)),
              child: Text(
                'MAIN MENU',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ),

            _navItem(context, Icons.auto_stories_outlined, 'Library',
                NavDestination.library, showTooltips,
                'Browse the cloud reaction template library.'),
            _navItem(context, Icons.add_circle_outline, 'New Reaction',
                NavDestination.newReaction, showTooltips,
                'Set up reactants/products and dispatch an optimisation.'),
            _navItem(context, Icons.edit_document, 'Editor',
                NavDestination.editor, showTooltips,
                'Draw, import and export structures — including Avogadro 2 exchange.'),
            _navItem(context, Icons.history, 'History',
                NavDestination.history, showTooltips,
                'Previously dispatched reactions and their results.'),
            // Reachable entry point for the validation screen: without one the whole
            // screen is tree-shaken out of the release build.
            _navItem(context, Icons.verified_outlined, 'Method validation',
                NavDestination.methodValidation, showTooltips,
                'MLIP barriers against known literature values — the table a reviewer asks for.'),

            SizedBox(height: gap(12)),

            Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: gap(6)),
              child: Text(
                'CLINICAL & PHARMACOLOGY (MBBS / PHARM-D)',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ),

            _routeItem(
              context,
              Icons.emergency_rounded,
              'WardRounds 3D (ER/ICU Triage & POCUS)',
              () => Navigator.of(context).push(WardRoundsScreen.route()),
              showTooltips,
              'Undifferentiated ER/ICU triage, bedside POCUS ultrasound, and student mastery radar.',
            ),

            _routeItem(
              context,
              Icons.biotech_rounded,
              'Pharmacogenomics',
              () => Navigator.of(context).push(PharmacogenomicsScreen.route()),
              showTooltips,
              'Model CYP450 / UGT mutations, activation barrier shifts and plasma accumulation.',
            ),
            _routeItem(
              context,
              Icons.medical_services_outlined,
              'OSCE Clinical Sandbox',
              () => Navigator.of(context).push(OsceSandboxScreen.route()),
              showTooltips,
              'Timed emergency simulation and 3D molecular antidote rescue.',
            ),
            _routeItem(
              context,
              Icons.splitscreen_rounded,
              'Split-Screen DDI & AMR',
              () => Navigator.of(context).push(DdiSplitScreen.route()),
              showTooltips,
              'Comparative drug-drug interactions and superbug steric resistance sandbox.',
            ),
            _routeItem(
              context,
              Icons.favorite_rounded,
              'CardioCath 3D Lab',
              () => Navigator.of(context).push(CardioCathScreen.route()),
              showTooltips,
              'Coronary angiography, C-arm fluoroscopy and live hemodynamic telemetry lab.',
            ),
            _routeItem(
              context,
              Icons.psychology_rounded,
              'NeuroLab 3D (Brain & Spine)',
              () => Navigator.of(context).push(NeuroLabScreen.route()),
              showTooltips,
              'Brain anatomy, Circle of Willis, biplane DSA, 5-channel Neuro-ICU and spinal tracts.',
            ),
            _routeItem(
              context,
              Icons.water_drop_rounded,
              'NephroLab 3D (Glomerulus & ICU)',
              () => Navigator.of(context).push(NephroLabScreen.route()),
              showTooltips,
              'Procedural nephron 3D, ABG/Anion Gap/Winter suite, and ADME clearance.',
            ),
            _routeItem(
              context,
              Icons.air_rounded,
              'PulmoVent 3D (ICU Vent & ECMO)',
              () => Navigator.of(context).push(PulmoVentScreen.route()),
              showTooltips,
              '3D bronchial tree, Weibel Gen 0-16, mechanical ventilation CRT sweep, P-V loops, and ECMO twin.',
            ),
            _routeItem(
              context,
              Icons.healing_rounded,
              'DentoLab 3D (Dental & Maxillofacial)',
              () => Navigator.of(context).push(DentalScreen.route()),
              showTooltips,
              'Procedural 3D dentition & TMJ, digital radiography / CBCT, endodontic RCT & implant suite, chairside monitor.',
            ),

            SizedBox(height: gap(12)),

            Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: gap(6)),
              child: Text(
                'LEGAL & DEVELOPER',
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ),

            _externalLinkItem(
              context,
              Icons.info_outline_rounded,
              'About & Architecture',
              '/about.html',
              showTooltips,
              'Architectural design, MLIP potential integrations & developer profile.',
            ),
            _externalLinkItem(
              context,
              Icons.gavel_rounded,
              'Terms of Service',
              '/terms.html',
              showTooltips,
              'Terms of service, scientific disclaimers & acceptable use.',
            ),
            _externalLinkItem(
              context,
              Icons.privacy_tip_outlined,
              'Privacy Policy',
              '/privacy.html',
              showTooltips,
              'GDPR, CCPA, cookie disclosures & user privacy rights.',
            ),
            _externalLinkItem(
              context,
              Icons.policy_outlined,
              'Third-Party Licenses',
              '/licenses.html',
              showTooltips,
              'Open-source notices for GFN2-xTB, Avogadro, MACE, CHGNet & RDKit.',
            ),
            _externalLinkItem(
              context,
              Icons.alternate_email_rounded,
              'Contact & Inquiries',
              '/contact.html',
              showTooltips,
              'Academic collaboration, developer contact & DMCA notices.',
            ),

            const Spacer(),

            // ── Feedback button ──────────────────────────────────────────
            Padding(
              padding: EdgeInsets.symmetric(horizontal: gap(16), vertical: gap(4)),
              child: InkWell(
                onTap: () => FeedbackService.showFeedbackDialog(context),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: gap(16), vertical: gap(12)),
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.feedback_outlined, color: palette.textMuted, size: 20),
                      const SizedBox(width: 14),
                      Text('Send Feedback', style: TextStyle(color: palette.textSecondary, fontWeight: FontWeight.w500, fontSize: 14, letterSpacing: 0.3)),
                    ],
                  ),
                ),
              ),
            ),

            // ── Quick theme switcher ─────────────────────────────────────────
            Container(
              margin: EdgeInsets.symmetric(horizontal: gap(16)),
              padding: EdgeInsets.symmetric(horizontal: gap(12), vertical: gap(8)),
              decoration: BoxDecoration(
                color: palette.panel.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.palette_outlined, size: 16, color: palette.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.watch<ThemeNotifier>().currentTheme.label,
                      style: TextStyle(color: palette.textSecondary, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: showTooltips ? 'Next scientific theme' : null,
                    onPressed: context.read<ThemeNotifier>().cycleTheme,
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    color: palette.textSecondary,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),

            SizedBox(height: gap(12)),

            // ── Footer ───────────────────────────────────────────────────────
            Container(
              padding: EdgeInsets.all(gap(16)),
              decoration: BoxDecoration(
                color: palette.panel.withValues(alpha: 0.4),
                border: Border(top: BorderSide(color: palette.border)),
              ),
              child: Column(
                children: [
                  InkWell(
                    onTap: onToggleControls,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: EdgeInsets.symmetric(
                          horizontal: gap(16), vertical: gap(12)),
                      decoration: BoxDecoration(
                        color: controlsPanelOpen
                            ? palette.accent.withValues(alpha: 0.1)
                            : palette.panelAlt.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: controlsPanelOpen
                              ? palette.accent.withValues(alpha: 0.3)
                              : palette.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.tune,
                            color: controlsPanelOpen
                                ? palette.accent
                                : palette.textMuted,
                            size: 18,
                          ),
                          const SizedBox(width: 12),
                          Text(
                            controlsPanelOpen
                                ? 'Hide Parameters'
                                : 'Show Parameters',
                            style: TextStyle(
                              color: controlsPanelOpen
                                  ? palette.textPrimary
                                  : palette.textSecondary,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(height: gap(14)),
                  StreamBuilder<User?>(
                    stream: _authStateChanges(),
                    builder: (context, snapshot) {
                      final user = snapshot.data;
                      UserProfileData? profile;
                      try {
                        profile = context.watch<UserProfileNotifier>().profile;
                      } catch (_) {}
                      final photoUrl = profile?.photoUrl ?? user?.photoURL;
                      ImageProvider? avatarImg;
                      if (photoUrl != null && photoUrl.isNotEmpty) {
                        if (photoUrl.startsWith('data:image/')) {
                          final idx = photoUrl.indexOf(',');
                          if (idx != -1) {
                            try {
                              avatarImg = MemoryImage(
                                  base64Decode(photoUrl.substring(idx + 1)));
                            } catch (_) {}
                          }
                        } else {
                          avatarImg = NetworkImage(photoUrl);
                        }
                      }

                      // Signed out → offer Profile (guest) & Sign-in, without blocking use.
                      if (user == null) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.of(context).push(ProfileScreen.route());
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                    horizontal: gap(12), vertical: gap(8)),
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: palette.panelAlt.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: palette.border),
                                ),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 14,
                                      backgroundColor:
                                          palette.accent.withValues(alpha: 0.16),
                                      backgroundImage: avatarImg,
                                      child: avatarImg == null
                                          ? Icon(Icons.person_outline,
                                              color: palette.accent, size: 16)
                                          : null,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        profile?.displayName ?? 'Guest Profile & Exports',
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Icon(Icons.chevron_right_rounded,
                                        color: palette.textMuted, size: 16),
                                  ],
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => _openAuth(context),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                    horizontal: gap(14), vertical: gap(10)),
                                decoration: BoxDecoration(
                                  color: palette.accent.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: palette.accent.withValues(alpha: 0.35)),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.login,
                                        color: palette.accent, size: 18),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Sign in to Research Account',
                                            style: TextStyle(
                                              color: palette.textPrimary,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            'Access workspace & cloud history',
                                            style: TextStyle(
                                              color: palette.textMuted,
                                              fontSize: 10.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      }

                      final name = (profile != null &&
                              profile.displayName.isNotEmpty &&
                              profile.displayName != 'Guest Researcher')
                          ? profile.displayName
                          : (user.displayName ?? 'Researcher');
                      final email = user.email ?? 'Signed in';

                      return Row(
                        children: [
                          InkWell(
                            onTap: () {
                              Navigator.pop(context);
                              Navigator.of(context).push(ProfileScreen.route());
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: CircleAvatar(
                              radius: 16,
                              backgroundColor: palette.panelAlt,
                              backgroundImage: avatarImg,
                              child: avatarImg == null
                                  ? Icon(Icons.person,
                                      color: palette.textSecondary, size: 18)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                Navigator.pop(context);
                                Navigator.of(context).push(ProfileScreen.route());
                              },
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    email,
                                    style: TextStyle(
                                      color: palette.textMuted,
                                      fontSize: 11,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: showTooltips
                                ? 'Settings — themes, editor, export, Avogadro'
                                : null,
                            icon: Icon(Icons.settings,
                                color: palette.textSecondary, size: 20),
                            onPressed: () {
                              Navigator.pop(context); // close the drawer
                              Navigator.of(context).push(SettingsScreen.route());
                            },
                          ),
                          IconButton(
                            tooltip: showTooltips ? 'Sign out' : null,
                            icon: Icon(Icons.logout_rounded,
                                color: palette.textMuted, size: 20),
                            onPressed: () async {
                              Navigator.pop(context);
                              await FirebaseAuth.instance.signOut();
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  ),
      ),
    );
  }

  /// Opens sign-in as a pushed route — never as a gate. The app is fully usable
  /// without an account; signing in only enables synced history.
  void _openAuth(BuildContext context) {
    Navigator.pop(context); // close the drawer
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => AuthScreen(
          onLoginSuccess: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  /// Clamps the drawer to 85% of screen width on very narrow phones.
  double _drawerWidth(BuildContext context) {
    final screenW = MediaQuery.of(context).size.width;
    return screenW < 340 ? screenW * 0.85 : 288;
  }

  Widget _navItem(
    BuildContext context,
    IconData icon,
    String label,
    NavDestination dest,
    bool showTooltips,
    String hint,
  ) {
    final palette = context.watch<ThemeNotifier>().palette;
    final settings = context.watch<AppSettingsNotifier>().settings;
    final active = current == dest;

    final tile = InkWell(
      onTap: () => onDestinationSelected(dest),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutQuint,
        margin: EdgeInsets.symmetric(
          horizontal: settings.gap(16),
          vertical: settings.gap(4),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: settings.gap(16),
          vertical: settings.gap(12),
        ),
        decoration: BoxDecoration(
          color: active ? palette.accent.withValues(alpha: 0.15) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? palette.accent.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: palette.accent.withValues(alpha: 0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  )
                ]
              : null,
        ),
        child: Row(
          children: [
            Icon(icon,
                color: active ? palette.accent : palette.textMuted, size: 20),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                color: active ? palette.textPrimary : palette.textSecondary,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                fontSize: 14,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );

    return showTooltips ? Tooltip(message: hint, child: tile) : tile;
  }

  Widget _externalLinkItem(
    BuildContext context,
    IconData icon,
    String label,
    String url,
    bool showTooltips,
    String hint,
  ) {
    final palette = context.watch<ThemeNotifier>().palette;
    final settings = context.watch<AppSettingsNotifier>().settings;

    final tile = InkWell(
      onTap: () {
        Navigator.pop(context); // close the drawer
        UrlService.launch(url);
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: EdgeInsets.symmetric(
          horizontal: settings.gap(16),
          vertical: settings.gap(2),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: settings.gap(16),
          vertical: settings.gap(9),
        ),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, color: palette.textMuted, size: 17),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: palette.textSecondary,
                  fontWeight: FontWeight.w500,
                  fontSize: 13,
                  letterSpacing: 0.2,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.open_in_new_rounded,
              size: 13,
              color: palette.textMuted.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );

    return showTooltips ? Tooltip(message: hint, child: tile) : tile;
  }

  Widget _routeItem(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onPush,
    bool showTooltips,
    String hint,
  ) {
    final palette = context.watch<ThemeNotifier>().palette;
    final settings = context.watch<AppSettingsNotifier>().settings;

    final tile = InkWell(
      onTap: () {
        Navigator.pop(context); // close drawer
        onPush();
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: EdgeInsets.symmetric(
          horizontal: settings.gap(16),
          vertical: settings.gap(2),
        ),
        padding: EdgeInsets.symmetric(
          horizontal: settings.gap(16),
          vertical: settings.gap(9),
        ),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF00E5FF), size: 18),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  letterSpacing: 0.2,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 11,
              color: palette.textMuted.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );

    return showTooltips ? Tooltip(message: hint, child: tile) : tile;
  }
}
