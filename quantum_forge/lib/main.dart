import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter/services.dart';
import 'package:quantum_forge/core/state/quantum_provider.dart';
import 'package:quantum_forge/core/services/firebase_auth_gate.dart';
import 'package:quantum_forge/core/theme/theme_provider.dart';
import 'package:quantum_forge/core/settings/app_settings_provider.dart';
import 'package:quantum_forge/core/services/local_storage_service.dart';
import 'package:quantum_forge/core/services/reaction_repository.dart';
import 'package:quantum_forge/core/services/file_picker_service.dart';
import 'package:quantum_forge/state/settings_provider.dart';
import 'package:quantum_forge/state/reaction_provider.dart';
import 'package:quantum_forge/core/services/chemical_resolver_service.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:quantum_forge/firebase_options.dart';
import 'package:quantum_forge/core/services/firebase_auth_service.dart';
import 'package:quantum_forge/core/services/firestore_reaction_repository.dart';
import 'package:quantum_forge/core/services/auth_service.dart';
import 'package:quantum_forge/core/services/session_state_service.dart';
import 'package:quantum_forge/core/services/feedback_service.dart';
import 'package:quantum_forge/core/widgets/floating_copyright_watermark.dart';
import 'package:quantum_forge/features/reaction_runner/presentation/widgets/dashboard_cards/left_nav_rail.dart';
import 'package:quantum_forge/screens/cardio_cath_screen.dart' deferred as cardio;
import 'package:quantum_forge/screens/neuro_lab_screen.dart' deferred as neuro;
import 'package:quantum_forge/screens/nephro_lab_screen.dart' deferred as nephro;
import 'package:quantum_forge/screens/pulmo_vent_screen.dart' deferred as pulmo;
import 'package:quantum_forge/screens/dental_screen.dart' deferred as dental;
import 'package:quantum_forge/screens/ward_rounds_screen.dart' deferred as ward;
import 'package:quantum_forge/screens/pharmacogenomics_screen.dart' deferred as pgx;
import 'package:quantum_forge/screens/osce_sandbox_screen.dart' deferred as osce;
import 'package:quantum_forge/screens/ddi_split_screen.dart' deferred as ddi;
import 'package:quantum_forge/screens/auth_screen.dart';
import 'package:quantum_forge/screens/template_detail_screen.dart';
import 'package:quantum_forge/features/organ_articles/presentation/organ_structure_article_screen.dart' deferred as organ_article;
import 'package:quantum_forge/features/reaction_library/data/medical_reaction_templates.dart';
import 'package:quantum_forge/core/services/app_route_observer.dart';
import 'package:quantum_forge/core/performance/adaptive_quality_governor.dart';
import 'package:quantum_forge/core/widgets/deferred_widget.dart';
import 'package:quantum_forge/core/services/js_loader_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AdaptiveQualityGovernor.instance.initialize();
  if (kIsWeb) {
    usePathUrlStrategy();
  }
  // Hook automatic crash capture BEFORE runApp so no errors are missed.
  FeedbackService.instance.initialize();

  final authService = FirebaseAuthService();
  final storageService = LocalStorageService();
  final reactionRepository = FirestoreReactionRepository();
  final filePickerService = FilePickerService();
  final sessionStateService = SessionStateService();

  final settingsNotifier = QuantumSettingsNotifier();
  final chemicalResolverService = ChemicalResolverService();

  final themeNotifier = ThemeNotifier();
  // Previously instantiated nowhere: the workspace-wide preferences existed but
  // were never registered, so nothing in the UI could read or write them.
  final appSettingsNotifier = AppSettingsNotifier();

  // The reaction notifier reads the configured ColabReaction (DMF/MLIP) backend
  // lazily, so the setting can change at runtime without rebuilding the app.
  final reactionNotifier = ReactionNotifier(
    authService,
    storageService,
    reactionRepository,
    backendUrlProvider: () => appSettingsNotifier.settings.backendUrl,
    gnnBackendUrlProvider: () => appSettingsNotifier.settings.gnnBackendUrl,
  );

  runApp(
    MultiProvider(
      providers: [
        Provider<AuthService>.value(value: authService),
        Provider<SessionStateService>.value(value: sessionStateService),
        ChangeNotifierProvider<QuantumSettingsNotifier>.value(
          value: settingsNotifier,
        ),
        ChangeNotifierProvider<ReactionNotifier>.value(value: reactionNotifier),
        Provider<FilePickerService>.value(value: filePickerService),
        Provider<ReactionRepository>.value(value: reactionRepository),
        Provider<ChemicalResolverService>.value(value: chemicalResolverService),
        ChangeNotifierProvider<ThemeNotifier>.value(value: themeNotifier),
        ChangeNotifierProvider<AppSettingsNotifier>.value(
          value: appSettingsNotifier,
        ),
      ],
      child: const QuantumForgeApp(),
    ),
  );

  // Firebase is brought up *after* `runApp`, never before it.
  //
  // This used to be `await Firebase.initializeApp(...)` ahead of `runApp`, and
  // that is a white screen waiting to happen: on web, FlutterFire loads its JS
  // SDK with a dynamic `import()` from gstatic, and if that fetch never resolves
  // — offline, a blocked CDN, a flaky network — the `await` never completes, so
  // `runApp` is never reached and the page stays blank. The only clue is a
  // console line like:
  //
  //   TypeError: Failed to fetch dynamically imported module:
  //   https://www.gstatic.com/firebasejs/<version>/firebase-app.js
  //
  // Cloud features are optional by design here — the app is fully usable without
  // an account and the library falls back to bundled templates — so nothing about
  // them should be able to delay or prevent the first frame. If Firebase never
  // arrives, the features that need it report their own failure when used.
  //
  // AuthGate (the `home:` widget below) is the piece that waits for Firebase
  // before deciding whether to show the sign-in form. Without it, a returning
  // user would see the sign-in form on every cold start, because the app would
  // check `currentUser` before Firebase had restored the persisted session.
  unawaited(initialiseCloudFeatures());
}

/// Brings Firebase up in the background, bounded, and without failing the app.
///
/// The timeout matters as much as the try/catch: a *hung* `initializeApp` is the
/// failure mode that produces a blank page, and it does not throw on its own.
/// The services reach Firebase through lazy getters
/// (`FirebaseAuthService`, `FirestoreReactionRepository`,
/// `FirestoreLibraryRepository`) precisely so that constructing them before this
/// completes is safe.
Future<void> initialiseCloudFeatures() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ).timeout(const Duration(seconds: 15));
  } catch (e) {
    debugPrint('Firebase unavailable, continuing without cloud features: $e');
    return;
  }

}

class QuantumForgeApp extends StatefulWidget {
  final String? initialRouteOverride;

  const QuantumForgeApp({super.key, this.initialRouteOverride});

  @override
  State<QuantumForgeApp> createState() => _QuantumForgeAppState();
}

class _QuantumForgeAppState extends State<QuantumForgeApp> {
  String _resolveInitialRoute() {
    if (widget.initialRouteOverride != null) {
      return widget.initialRouteOverride!;
    }
    if (kIsWeb) {
      var path = Uri.base.path;
      if (path.startsWith('/app/') || path.startsWith('app/')) {
        path = path.replaceFirst(RegExp(r'^/?app/'), '/');
      } else if (path == '/app' || path == 'app') {
        path = '/';
      }
      if (path.isNotEmpty && path != '/') {
        return path + (Uri.base.hasQuery ? '?${Uri.base.query}' : '');
      }
    }
    // Check if the browser URL was launched/refreshed with a specific path
    final defaultRoute = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    if (defaultRoute != '/' && defaultRoute.isNotEmpty && defaultRoute != 'null') {
      return defaultRoute;
    }
    // Otherwise, synchronously restore the last remembered screen from localStorage
    final saved = AppRouteObserver.lastActiveRoute;
    if (saved != null && saved.isNotEmpty && saved != '/') {
      return saved;
    }
    return '/';
  }

  @override
  Widget build(BuildContext context) {
    // Both notifiers participate in theming: the theme supplies the palette and
    // the app settings supply workspace density.
    return Consumer2<ThemeNotifier, AppSettingsNotifier>(
      builder: (context, themeNotifier, appSettings, _) {
        final settings = appSettings.settings;
        final themeData = settings.isCompactMode
            ? themeNotifier.themeData.copyWith(
                visualDensity: VisualDensity.compact,
                listTileTheme: themeNotifier.themeData.listTileTheme.copyWith(
                  minVerticalPadding: 4,
                ),
              )
            : themeNotifier.themeData;

        return Shortcuts(
          shortcuts: const {
            SingleActivator(
              LogicalKeyboardKey.keyT,
              control: true,
              shift: true,
            ): _CycleThemeIntent(),
          },
          child: Actions(
            actions: {
              _CycleThemeIntent: CallbackAction<_CycleThemeIntent>(
                onInvoke: (_) {
                  themeNotifier.cycleTheme();
                  return null;
                },
              ),
            },
            child: MaterialApp(
              title: 'Quantum Forge',
              debugShowCheckedModeBanner: false,
              theme: themeData,
              initialRoute: _resolveInitialRoute(),
              navigatorObservers: [
                AppRouteObserver(),
              ],
              builder: (context, child) {
                // Compact mode also tightens the text scale slightly; opt out
                // when the reader has asked for reduced motion *and* is on a
                // large display, where the extra density hurts more than helps.
                final media = MediaQuery.of(context);
                final scaledMedia = settings.isCompactMode
                    ? media.copyWith(
                        textScaler: media.textScaler.clamp(
                          minScaleFactor: 0.85,
                          maxScaleFactor: 1.15,
                        ),
                      )
                    : media;

                Widget appContent = child ?? const SizedBox.shrink();

                // On Web, enforce minimum desktop width (1280px) so mobile browsers
                // never compress desktop workstations, multi-panel rails, or 3D canvases
                // into narrow 375-430px columns. If a browser viewport is < 1280px,
                // wrap in a horizontal SingleChildScrollView with a minimum width of 1280px
                // and supply a desktop-sized MediaQuery to all descendants (including dialog overlays).
                if (kIsWeb) {
                  final isUnderMin = media.size.width < 1280.0;
                  final effectiveWidth = math.max(1280.0, media.size.width);
                  final desktopMedia = scaledMedia.copyWith(
                    size: Size(effectiveWidth, media.size.height),
                  );

                  Widget wrappedContent = MediaQuery(
                    data: desktopMedia,
                    child: appContent,
                  );

                  if (isUnderMin) {
                    wrappedContent = SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const ClampingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: 1280.0,
                          minHeight: media.size.height,
                        ),
                        child: SizedBox(
                          width: 1280.0,
                          height: media.size.height,
                          child: wrappedContent,
                        ),
                      ),
                    );
                  }

                  return MediaQuery(
                    data: desktopMedia,
                    child: Stack(
                      children: [
                        wrappedContent,
                        const FloatingCopyrightWatermark(),
                      ],
                    ),
                  );
                }

                return MediaQuery(
                  data: scaledMedia,
                  child: Stack(
                    children: [
                      appContent,
                      const FloatingCopyrightWatermark(),
                    ],
                  ),
                );
              },
              home: const AuthGate(),
              onGenerateRoute: (routeSettings) {
                final rawName = routeSettings.name ?? '';
                final uri = Uri.tryParse(rawName);
                var path = uri?.path.toLowerCase() ?? '';
                if (path.startsWith('/app/') || path.startsWith('app/')) {
                  path = path.replaceFirst(RegExp(r'^/?app/'), '/');
                } else if (path == '/app' || path == 'app') {
                  path = '/';
                }

                if (path.startsWith('/reaction/') || path.startsWith('reaction/')) {
                  final slug = path.replaceFirst(RegExp(r'^/?reaction/'), '').trim();
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => AuthGate(initialReactionSlug: slug),
                  );
                }
                if (path == '/library' || path == 'library') {
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => const AuthGate(initialDestination: NavDestination.library),
                  );
                }
                if (path == '/history' || path == 'history') {
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => const AuthGate(initialDestination: NavDestination.history),
                  );
                }
                if (path == '/editor' || path == 'editor') {
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => const AuthGate(initialDestination: NavDestination.editor),
                  );
                }
                if (path == '/analytics' || path == 'analytics' || path == '/method-validation' || path == 'method-validation') {
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => const AuthGate(initialDestination: NavDestination.methodValidation),
                  );
                }

                if (path == '/ward' || path == 'ward' || path == '/wardrounds' || path == 'wardrounds') {
                  final caseParam = uri?.queryParameters['case'];
                  final caseIdx = caseParam != null ? int.tryParse(caseParam) : null;
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'Inpatient Clinical Ward Rounds & POCUS',
                      loader: ward.loadLibrary,
                      builder: () => ward.WardRoundsScreen(initialCaseIndex: caseIdx),
                    ),
                  );
                }
                if (path == '/cardiac' || path == 'cardiac' || path == '/cardio' || path == 'cardio' || path == '/cardiocath' || path == 'cardiocath' || path == '/cardio-cath' || path == 'cardio-cath') {
                  final scenario = uri?.queryParameters['scenario'];
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'CardioCath 3D: Coronary Angiography & Hemodynamics',
                      loader: () async {
                        await JsLoaderService.loadCardiacScripts();
                        await cardio.loadLibrary();
                      },
                      builder: () => cardio.CardioCathScreen(initialScenarioId: scenario),
                    ),
                  );
                }
                if (path == '/neuro' || path == 'neuro' || path == '/neurolab' || path == 'neurolab' || path == '/neuro-lab' || path == 'neuro-lab') {
                  final room = uri?.queryParameters['room'];
                  final scenario = uri?.queryParameters['scenario'] ?? (room != null ? 'room_$room' : null);
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'NeuroLab 3D: Neurovascular & Stroke Suite',
                      loader: () async {
                        await JsLoaderService.loadNeuroScripts();
                        await neuro.loadLibrary();
                      },
                      builder: () => neuro.NeuroLabScreen(initialScenarioId: scenario),
                    ),
                  );
                }
                if (path == '/nephro' || path == 'nephro' || path == '/nephrolab' || path == 'nephrolab' || path == '/nephro-lab' || path == 'nephro-lab') {
                  final situation = uri?.queryParameters['situation'];
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'NephroLab 3D: Glomerular Filtration & Acid-Base Simulator',
                      loader: () async {
                        await JsLoaderService.loadNephroScripts();
                        await nephro.loadLibrary();
                      },
                      builder: () => nephro.NephroLabScreen(initialSituationId: situation),
                    ),
                  );
                }
                if (path == '/pulmo' || path == 'pulmo' || path == '/pulmovent' || path == 'pulmovent' || path == '/pulmo-vent' || path == 'pulmo-vent') {
                  final situation = uri?.queryParameters['situation'];
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'PulmoVent 3D: Mechanical Ventilation & Gas Exchange',
                      loader: () async {
                        await JsLoaderService.loadPulmoScripts();
                        await pulmo.loadLibrary();
                      },
                      builder: () => pulmo.PulmoVentScreen(initialSituationId: situation),
                    ),
                  );
                }
                if (path == '/dental' || path == 'dental' || path == '/dentolab' || path == 'dentolab' || path == '/dentolab-3d' || path == 'dentolab-3d') {
                  final caseId = uri?.queryParameters['case'];
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'DentoLab 3D: Endodontic & Maxillofacial Workstation',
                      loader: () async {
                        await JsLoaderService.loadDentalScripts();
                        await dental.loadLibrary();
                      },
                      builder: () => dental.DentalScreen(initialCaseId: caseId),
                    ),
                  );
                }
                if (path == '/pharmacogenomics' || path == 'pharmacogenomics') {
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'Pharmacogenomics: Mechanistic Digital Twin',
                      loader: pgx.loadLibrary,
                      builder: () => pgx.PharmacogenomicsScreen(),
                    ),
                  );
                }
                if (path == '/osce' || path == 'osce') {
                  final scenario = uri?.queryParameters['scenario'];
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'OSCE Clinical Exam & Simulation Sandbox',
                      loader: osce.loadLibrary,
                      builder: () => osce.OsceSandboxScreen(initialScenarioId: scenario),
                    ),
                  );
                }
                if (path == '/ddi' || path == 'ddi') {
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: 'Clinical Drug-Drug Interaction Split Suite',
                      loader: ddi.loadLibrary,
                      builder: () => ddi.DdiSplitScreen(),
                    ),
                  );
                }
                if (path == '/organ-article' || path == 'organ-article') {
                  final id = uri?.queryParameters['id'] ?? 'lmca';
                  final name = uri?.queryParameters['name'] ?? 'Anatomical Structure';
                  final system = uri?.queryParameters['system'] ?? 'Cardiovascular';
                  final latin = uri?.queryParameters['latin'];
                  final blood = uri?.queryParameters['blood'];
                  final nerve = uri?.queryParameters['nerve'];
                  final pearl = uri?.queryParameters['pearl'];
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => DeferredWidget(
                      title: name,
                      loader: organ_article.loadLibrary,
                      builder: () => organ_article.OrganStructureArticleScreen(
                        structureId: id,
                        structureName: name,
                        organSystem: system,
                        latinName: latin,
                        bloodSupply: blood,
                        innervation: nerve,
                        contextPearl: pearl,
                      ),
                    ),
                  );
                }
                if (path == '/auth' || path == 'auth' || path == '/login' || path == 'login') {
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (ctx) => AuthScreen(
                      onLoginSuccess: () {
                        if (Navigator.of(ctx).canPop()) {
                          Navigator.of(ctx).pop();
                        } else {
                          Navigator.of(ctx).pushReplacementNamed('/');
                        }
                      },
                    ),
                  );
                }
                if (path == '/aspirin' || path == 'aspirin' || path == '/template' || path == 'template') {
                  return MaterialPageRoute<void>(
                    settings: routeSettings,
                    builder: (_) => TemplateDetailScreen(
                      template: kMedicalReactionTemplates.first,
                      onLoad: () {},
                    ),
                  );
                }
                return null;
              },
            ),
          ),
        );
      },
    );
  }
}

class _CycleThemeIntent extends Intent {
  const _CycleThemeIntent();
}
