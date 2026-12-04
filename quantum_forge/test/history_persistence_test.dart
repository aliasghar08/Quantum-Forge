import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/core/services/history_activity_logger.dart';
import 'package:quantum_forge/core/services/local_history_service.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_runner/data/models/reaction_models.dart';

void main() {
  setUp(() {
    LocalHistoryService.clearAll();
  });

  test('Guest and cached runs persist in LocalHistoryService and notify listeners', () async {
    int notifications = 0;
    void listener() => notifications++;
    LocalHistoryService.changeNotifier.addListener(listener);
    addTearDown(() => LocalHistoryService.changeNotifier.removeListener(listener));

    final guestRun = ReactionStatusResponse(
      reactionId: 'guest_rxn_1',
      state: ReactionState.completed,
      progress: 1.0,
      reactionName: 'Guest Diels-Alder',
      fromBackend: false,
      modelUsed: 'Transformer-MP-TS',
    );
    await HistoryActivityLogger.logSimulationCompletion(guestRun, activityType: 'local_simulation');

    final cachedRun = ReactionStatusResponse(
      reactionId: 'cached_rxn_2',
      state: ReactionState.completed,
      progress: 1.0,
      reactionName: 'Cached Aspirin Hydrolysis',
      templateId: 'med-aspirin-01',
    );
    await HistoryActivityLogger.logSimulationCompletion(cachedRun, activityType: 'cached_template');

    final history = LocalHistoryService.loadHistory();
    expect(history.length, 2);
    expect(history.map((e) => e.reactionId), containsAll(['guest_rxn_1', 'cached_rxn_2']));
    expect(history.firstWhere((e) => e.reactionId == 'cached_rxn_2').activityType, 'cached_template');
    expect(notifications, greaterThanOrEqualTo(2));
  });

  test('Library inspection debounces within 60s and clinical lab sessions persist cleanly', () async {
    const template = ReactionTemplate(
      id: 'lib_test_suzuki',
      name: 'Suzuki-Miyaura Cross-Coupling',
      iupacName: 'Phenylboronic acid + Bromobenzene',
      description: 'Pd-catalyzed cross-coupling',
      category: ReactionCategory.organometallic,
      reactantXyz: '1\nR\nC 0 0 0',
      productXyz: '1\nP\nC 1 0 0',
      referenceEa: 14.5,
      doi: '10.1021/cr00039a007',
      journalRef: 'Chem. Rev.',
    );

    await HistoryActivityLogger.logLibraryInspection(template);
    await HistoryActivityLogger.logLibraryInspection(template);

    await HistoryActivityLogger.logClinicalSession(
      labId: 'cardio_cath',
      labTitle: 'CardioCath 3D',
      actionSummary: 'Hemodynamic & angiography simulation (LAD STEMI)',
      category: 'cardiology',
    );

    final history = LocalHistoryService.loadHistory();
    final libItems = history.where((e) => e.templateId == 'lib_test_suzuki').toList();
    final labItems = history.where((e) => e.activityType == 'clinical_lab').toList();

    expect(libItems.length, 1);
    expect(libItems.first.activityType, 'library_simulation');
    expect(labItems.length, 1);
    expect(labItems.first.reactionName, 'CardioCath 3D');
  });
}
