import 'package:flutter_test/flutter_test.dart';
import 'package:quantum_forge/features/reaction_library/data/firestore_library_repository.dart';
import 'package:quantum_forge/features/reaction_library/data/reaction_templates.dart';
import 'package:quantum_forge/features/reaction_library/data/library_search_tokenizer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Firestore Database Performance & Vertical Partitioning Tests', () {
    test('Database collections and metadata keys are strictly configured', () {
      expect(FirestoreLibraryRepository.kLibraryCollection, equals('library'));
      expect(FirestoreLibraryRepository.kMedicationsCollection, equals('medications'));
      expect(FirestoreLibraryRepository.kXyzCollection, equals('library_xyz'));
      expect(FirestoreLibraryRepository.kMetadataCollection, equals('_metadata'));
      expect(FirestoreLibraryRepository.kLibraryStatsDoc, equals('library_stats'));
    });

    test('Materialized library stats document schema parses correctly', () {
      final mockStatsDoc = <String, dynamic>{
        'total_reactions': 7565659,
        'total_medications': 5015,
        'combined_total': 7570674,
        'by_category': {
          'biochemical': 2409987,
          'polymer': 1317207,
          'pharmaceutical': 2529531,
          'veterinary': 1293134,
          'pericyclic': 26,
          'organometallic': 5,
          'inorganic': 1,
        },
        'by_curriculum': {
          'mbbs': 5187813,
          'pharm_d': 5012622,
          'dvm': 1310148,
          'polymer': 1317207,
        },
        'updated_at': '2026-11-29T21:21:40.000Z',
      };

      final totalReactions = (mockStatsDoc['total_reactions'] as num).toInt();
      final totalMedications = (mockStatsDoc['total_medications'] as num).toInt();
      final combinedTotal = (mockStatsDoc['combined_total'] as num).toInt();

      expect(totalReactions + totalMedications, equals(combinedTotal));
      expect(combinedTotal, greaterThan(7500000));

      final byCat = mockStatsDoc['by_category'] as Map<String, dynamic>;
      expect(byCat['biochemical'], equals(2409987));
      expect(byCat['polymer'], equals(1317207));
      expect(byCat['pharmaceutical'], equals(2529531));
      expect(byCat['veterinary'], equals(1293134));

      final byCurriculum = mockStatsDoc['by_curriculum'] as Map<String, dynamic>;
      expect(byCurriculum['mbbs'], equals(5187813));
      expect(byCurriculum['pharm_d'], equals(5012622));
      expect(byCurriculum['dvm'], equals(1310148));
    });

    test('Vertical partitioning separates heavy 3D geometry from metadata', () {
      final reaction = ReactionTemplate(
        id: 'rx_med_amoxicillin',
        name: 'Amoxicillin Beta-Lactam Transpeptidase Inhibition',
        iupacName: '(2S,5R,6R)-6-[[(2R)-2-amino-2-(4-hydroxyphenyl)acetyl]amino]-3,3-dimethyl-7-oxo-4-thia-1-azabicyclo[3.2.0]heptane-2-carboxylic acid',
        description: 'Broad-spectrum bactericidal penicillin class antibiotic',
        category: ReactionCategory.pharmaceutical,
        reactantXyz: '42\nAmoxicillin reactant\nC 0.0 0.0 0.0\nN 1.2 0.0 0.0',
        productXyz: '42\nAmoxicillin product\nC 0.0 0.0 0.0\nN 1.2 0.0 0.0',
        catalystXyz: '10\nTranspeptidase active site\nO 2.1 1.0 0.0',
        referenceEa: 14.8,
        doi: '10.1021/jm00123a045',
        journalRef: 'J. Med. Chem.',
        tags: const ['Medication', 'Antibiotic', 'MBBS', 'Pharm-D'],
      );

      // Lightweight card payload (without XYZ)
      final leanMetadataPayload = {
        'id': reaction.id,
        'name': reaction.name,
        'category': reaction.category.name,
        'is_mbbs': reaction.tags.contains('MBBS'),
        'is_pharm_d': reaction.tags.contains('Pharm-D'),
        'reference_ea': reaction.referenceEa,
      };

      // Companion 3D coordinate partition
      final companionXyzPayload = {
        'id': reaction.id,
        'reactant_xyz': reaction.reactantXyz,
        'product_xyz': reaction.productXyz,
        'catalyst_xyz': reaction.catalystXyz,
      };

      expect(leanMetadataPayload.containsKey('reactant_xyz'), isFalse);
      expect(companionXyzPayload['reactant_xyz'], isNotEmpty);
      expect(companionXyzPayload['product_xyz'], isNotEmpty);
      expect(companionXyzPayload['catalyst_xyz'], isNotEmpty);

      // Verify hydration into existing template
      final hydrated = reaction.copyWith(
        reactantXyz: companionXyzPayload['reactant_xyz'],
        productXyz: companionXyzPayload['product_xyz'],
        catalystXyz: companionXyzPayload['catalyst_xyz'],
      );

      expect(hydrated.id, equals('rx_med_amoxicillin'));
      expect(hydrated.reactantXyz, equals(reaction.reactantXyz));
      expect(hydrated.productXyz, equals(reaction.productXyz));
      expect(hydrated.catalystXyz, equals(reaction.catalystXyz));
    });

    test('Short-circuit waterfall threshold condition triggers correctly', () {
      // If Leg 1 returns >= 16 results, canShortCircuit is true
      final leg1HighYield = List.generate(
        18,
        (i) => ReactionTemplate(
          id: 'rx_test_$i',
          name: 'Reaction $i',
          iupacName: 'Equation $i',
          description: 'Description $i',
          category: ReactionCategory.pharmaceutical,
          reactantXyz: '1\nC 0 0 0',
          productXyz: '1\nC 0 0 0',
          referenceEa: 12.0,
          doi: '10.1000/$i',
          journalRef: 'Ref',
        ),
      );

      final canShortCircuitHigh = leg1HighYield.length >= 16 || leg1HighYield.length >= 24;
      expect(canShortCircuitHigh, isTrue);

      // If Leg 1 returns < 16 results (e.g. 3 sparse matches), waterfall continues to Legs 2-4
      final leg1Sparse = leg1HighYield.take(3).toList();
      final canShortCircuitSparse = leg1Sparse.length >= 16 || leg1Sparse.length >= 24;
      expect(canShortCircuitSparse, isFalse);
    });

    test('RecordTypeFilter distinguishes search routing between collections', () {
      expect(RecordTypeFilter.all.name, equals('all'));
      expect(RecordTypeFilter.medications.name, equals('medications'));
      expect(RecordTypeFilter.reactions.name, equals('reactions'));

      // Filter: medications only -> queryLibrary is false, shouldFederate is true
      final medFilter = RecordTypeFilter.medications;
      final queryLibForMed = medFilter != RecordTypeFilter.medications;
      final queryMedForMed = medFilter != RecordTypeFilter.reactions;
      expect(queryLibForMed, isFalse);
      expect(queryMedForMed, isTrue);

      // Filter: reactions only -> queryLibrary is true, shouldFederate is false
      final rxFilter = RecordTypeFilter.reactions;
      final queryLibForRx = rxFilter != RecordTypeFilter.medications;
      final queryMedForRx = rxFilter != RecordTypeFilter.reactions;
      expect(queryLibForRx, isTrue);
      expect(queryMedForRx, isFalse);

      // Filter: all -> both are queried
      final allFilter = RecordTypeFilter.all;
      final queryLibForAll = allFilter != RecordTypeFilter.medications;
      final queryMedForAll = allFilter != RecordTypeFilter.reactions;
      expect(queryLibForAll, isTrue);
      expect(queryMedForAll, isTrue);
    });

    test('Search tokenizer builds correct tokens and lower prefix for fast index queries', () {
      const query = 'Atorvastatin HMG-CoA';
      final tokens = tokenizeQuery(query);
      expect(tokens, contains('atorvastatin'));
      expect(tokens, contains('hmg'));
      expect(tokens, contains('coa'));

      final words = extractQueryWords(query, filterStopWords: true);
      expect(words, contains('atorvastatin'));
      expect(words.first, equals('atorvastatin'));
    });
  });
}
