import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' as crypto;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:quantum_forge/core/performance/adaptive_quality_governor.dart';
import 'package:quantum_forge/core/services/app_storage.dart';

class StorageUploadResult {
  final String storagePath;
  final String downloadUrl;
  final int byteCount;
  final String contentType;
  final String sha256;

  const StorageUploadResult({
    required this.storagePath,
    required this.downloadUrl,
    required this.byteCount,
    required this.contentType,
    this.sha256 = '',
  });
}

abstract class StorageRepository {
  Future<StorageUploadResult> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
    Map<String, String>? customMetadata,
    String? cacheControl,
    void Function(double progress)? onProgress,
  });

  Future<Uint8List?> downloadBytes(
    String storagePath, {
    int maxSizeBytes = 15 * 1024 * 1024,
    String? expectedSha256,
  });

  Future<void> deleteByPath(String? storagePath);
}

class StorageOutboxEntry {
  final String id;
  final String path;
  final String base64Bytes;
  final String contentType;
  final String sha256;
  final String purpose;
  final Map<String, String> customMetadata;
  final DateTime createdAt;

  const StorageOutboxEntry({
    required this.id,
    required this.path,
    required this.base64Bytes,
    required this.contentType,
    required this.sha256,
    required this.purpose,
    this.customMetadata = const {},
    required this.createdAt,
  });

  Uint8List get bytes => Uint8List.fromList(base64Decode(base64Bytes));
  int get approximateRawBytes => (base64Bytes.length * 3) ~/ 4;

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'base64_bytes': base64Bytes,
        'content_type': contentType,
        'sha256': sha256,
        'purpose': purpose,
        'custom_metadata': customMetadata,
        'created_at': createdAt.toIso8601String(),
      };

  factory StorageOutboxEntry.fromJson(Map<String, dynamic> json) {
    final rawMeta = json['custom_metadata'];
    final meta = rawMeta is Map
        ? rawMeta.map((k, v) => MapEntry(k.toString(), v.toString()))
        : <String, String>{};
    return StorageOutboxEntry(
      id: (json['id'] ?? '').toString(),
      path: (json['path'] ?? '').toString(),
      base64Bytes: (json['base64_bytes'] ?? '').toString(),
      contentType: (json['content_type'] ?? 'application/octet-stream').toString(),
      sha256: (json['sha256'] ?? '').toString(),
      purpose: (json['purpose'] ?? 'export').toString(),
      customMetadata: meta,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Persistent offline outbox in [AppStorage] (`max 10 entries`, `max 4 MB` buffer)
/// with SHA-256 idempotency deduplication and automatic flush on reconnect/sign-in.
class StorageOutboxQueue {
  StorageOutboxQueue._();
  static final StorageOutboxQueue instance = StorageOutboxQueue._();

  static const String storageKey = 'qf_storage_outbox_v1';
  static const int maxEntries = 10;
  static const int maxTotalBytes = 4 * 1024 * 1024;
  static const String guestUidPlaceholder = '__GUEST__';

  List<StorageOutboxEntry> get entries {
    final raw = AppStorage.getString(storageKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => StorageOutboxEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  void _save(List<StorageOutboxEntry> list) {
    try {
      AppStorage.setString(
        storageKey,
        jsonEncode(list.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  /// Enqueues an upload idempotently by `(path, sha256)`. Returns `false` if a
  /// single payload exceeds [maxTotalBytes].
  bool enqueue({
    required String path,
    required Uint8List bytes,
    required String contentType,
    required String purpose,
    Map<String, String> customMetadata = const {},
  }) {
    if (bytes.length > maxTotalBytes) return false;
    final digest = FirebaseStorageService.sha256Hex(bytes);
    final current = List<StorageOutboxEntry>.from(entries);

    // Idempotent deduplication by path + sha256
    current.removeWhere((e) => e.path == path && e.sha256 == digest);
    current.add(
      StorageOutboxEntry(
        id: 'out_${DateTime.now().millisecondsSinceEpoch}_${digest.substring(0, 8)}',
        path: path,
        base64Bytes: base64Encode(bytes),
        contentType: contentType,
        sha256: digest,
        purpose: purpose,
        customMetadata: customMetadata,
        createdAt: DateTime.now(),
      ),
    );

    // Enforce bounded queue count and total byte ceiling
    while (current.length > maxEntries ||
        _totalRawBytes(current) > maxTotalBytes) {
      if (current.length <= 1) break;
      current.removeAt(0);
    }

    _save(current);
    return true;
  }

  void remove(String id) {
    final current = List<StorageOutboxEntry>.from(entries)
      ..removeWhere((e) => e.id == id);
    _save(current);
  }

  void clear() => AppStorage.remove(storageKey);

  static int _totalRawBytes(List<StorageOutboxEntry> list) {
    var total = 0;
    for (final item in list) {
      total += item.approximateRawBytes;
    }
    return total;
  }

  /// Flushes queued uploads sequentially against [storage], substituting any
  /// guest UID placeholder with [uid].
  Future<int> flush({
    required StorageRepository storage,
    required String uid,
    Future<void> Function(StorageOutboxEntry entry, StorageUploadResult result)?
        onUploaded,
  }) async {
    final snapshot = entries;
    if (snapshot.isEmpty) return 0;

    var flushed = 0;
    for (final entry in snapshot) {
      final resolvedPath = entry.path.replaceAll(guestUidPlaceholder, uid);
      try {
        final result = await storage.uploadBytes(
          path: resolvedPath,
          bytes: entry.bytes,
          contentType: entry.contentType,
          customMetadata: {
            ...entry.customMetadata,
            'sha256': entry.sha256,
            'uid': uid,
          },
        );
        if (onUploaded != null) {
          await onUploaded(entry, result);
        }
        remove(entry.id);
        flushed++;
      } catch (e) {
        debugPrint('[StorageOutboxQueue] Flush paused on ${entry.id}: $e');
        break;
      }
    }
    return flushed;
  }
}

/// Hardened Firebase Cloud Storage service featuring:
/// - Lazy initialization (safe before `Firebase.initializeApp()` completes)
/// - Strict per-operation timeouts (20s upload, 10s download, 5s delete)
/// - Exponential jittered backoff + fail-fast auth checks + 30s circuit breaker
/// - SHA-256 integrity hashing and verification
/// - `AdaptiveQualityGovernor`-aware bounded LRU cache (8 MB Lite/Perf, 32 MB High/Ultra)
class FirebaseStorageService implements StorageRepository {
  FirebaseStorageService._() {
    AdaptiveQualityGovernor.instance.budgetNotifier.addListener(_onGovernorChanged);
  }
  static final FirebaseStorageService instance = FirebaseStorageService._();

  static const Duration uploadTimeout = Duration(seconds: 20);
  static const Duration downloadTimeout = Duration(seconds: 10);
  static const Duration deleteTimeout = Duration(seconds: 5);
  static const Duration circuitOpenDuration = Duration(seconds: 30);
  static const int circuitFailureThreshold = 4;

  final LinkedHashMap<String, Uint8List> _downloadCache =
      LinkedHashMap<String, Uint8List>();
  final math.Random _rng = math.Random();
  int _cacheBytes = 0;
  int _consecutiveFailures = 0;
  DateTime? _circuitOpenedAt;

  static String sha256Hex(Uint8List bytes) =>
      crypto.sha256.convert(bytes).toString();

  int get maxCacheBytes {
    final tier = AdaptiveQualityGovernor.instance.currentTier;
    return (tier == QualityTier.lite || tier == QualityTier.performance)
        ? 8 * 1024 * 1024
        : 32 * 1024 * 1024;
  }

  int get currentCacheBytes => _cacheBytes;

  bool get isCircuitOpen {
    final openedAt = _circuitOpenedAt;
    if (openedAt == null) return false;
    if (DateTime.now().difference(openedAt) >= circuitOpenDuration) {
      _circuitOpenedAt = null;
      _consecutiveFailures = 0;
      return false;
    }
    return true;
  }

  void resetCircuitBreaker() {
    _circuitOpenedAt = null;
    _consecutiveFailures = 0;
  }

  FirebaseStorage? get _storage {
    if (Firebase.apps.isEmpty) return null;
    try {
      return FirebaseStorage.instance;
    } catch (_) {
      return null;
    }
  }

  bool get isAvailable => _storage != null && !isCircuitOpen;

  void _onGovernorChanged() => trimCacheToBudget();

  void trimCacheToBudget() {
    final limit = maxCacheBytes;
    while (_cacheBytes > limit && _downloadCache.isNotEmpty) {
      final oldestKey = _downloadCache.keys.first;
      final removed = _downloadCache.remove(oldestKey);
      if (removed != null) _cacheBytes -= removed.length;
    }
  }

  static bool _isNonRetryableAuthError(Object e) {
    if (e is FirebaseException) {
      return e.code == 'unauthorized' ||
          e.code == 'unauthenticated' ||
          e.code == 'permission-denied' ||
          e.code == 'canceled';
    }
    return false;
  }

  void _recordSuccess() {
    _consecutiveFailures = 0;
    _circuitOpenedAt = null;
  }

  void _recordFailure() {
    _consecutiveFailures++;
    if (_consecutiveFailures >= circuitFailureThreshold) {
      _circuitOpenedAt = DateTime.now();
    }
  }

  @override
  Future<StorageUploadResult> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
    Map<String, String>? customMetadata,
    String? cacheControl,
    void Function(double progress)? onProgress,
  }) async {
    if (isCircuitOpen) {
      throw StateError('FirebaseStorage circuit breaker is open');
    }
    final storage = _storage;
    if (storage == null) {
      throw StateError('FirebaseStorage unavailable (Firebase not initialized)');
    }

    final digest = sha256Hex(bytes);
    final mergedMeta = <String, String>{
      ...?customMetadata,
      'sha256': digest,
    };

    final metadata = SettableMetadata(
      contentType: contentType,
      cacheControl: cacheControl ?? 'public, max-age=3600',
      customMetadata: mergedMeta,
    );

    const backoffBaseMs = [300, 900, 2100];
    Object? lastError;

    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        final ref = storage.ref().child(path);
        final task = ref.putData(bytes, metadata);
        StreamSubscription<TaskSnapshot>? sub;
        if (onProgress != null) {
          sub = task.snapshotEvents.listen((snap) {
            if (snap.totalBytes > 0) {
              onProgress((snap.bytesTransferred / snap.totalBytes).clamp(0.0, 1.0));
            }
          });
        }
        try {
          await task.timeout(uploadTimeout);
        } finally {
          await sub?.cancel();
        }
        onProgress?.call(1.0);
        final url = await ref.getDownloadURL().timeout(downloadTimeout);
        _recordSuccess();
        putInCache(path, bytes);
        return StorageUploadResult(
          storagePath: path,
          downloadUrl: url,
          byteCount: bytes.length,
          contentType: contentType,
          sha256: digest,
        );
      } catch (e) {
        lastError = e;
        if (_isNonRetryableAuthError(e)) {
          rethrow;
        }
        _recordFailure();
        if (attempt < 2) {
          final baseMs = backoffBaseMs[attempt];
          final jitterMs = _rng.nextInt((baseMs * 0.25).round() + 1);
          await Future<void>.delayed(Duration(milliseconds: baseMs + jitterMs));
        }
      }
    }
    throw lastError ?? StateError('Upload failed for $path');
  }

  @override
  Future<Uint8List?> downloadBytes(
    String storagePath, {
    int maxSizeBytes = 15 * 1024 * 1024,
    String? expectedSha256,
  }) async {
    final cached = _downloadCache.remove(storagePath);
    if (cached != null) {
      if (expectedSha256 != null &&
          expectedSha256.isNotEmpty &&
          sha256Hex(cached) != expectedSha256) {
        _cacheBytes -= cached.length;
        return null;
      }
      _downloadCache[storagePath] = cached;
      return cached;
    }

    if (isCircuitOpen) return null;
    final storage = _storage;
    if (storage == null) return null;

    try {
      final data = await storage
          .ref()
          .child(storagePath)
          .getData(maxSizeBytes)
          .timeout(downloadTimeout);
      if (data == null) return null;

      if (expectedSha256 != null &&
          expectedSha256.isNotEmpty &&
          sha256Hex(data) != expectedSha256) {
        debugPrint(
          '[FirebaseStorageService] SHA-256 mismatch for $storagePath — discarding corrupt payload',
        );
        return null;
      }

      _recordSuccess();
      putInCache(storagePath, data);
      return data;
    } catch (e) {
      if (!_isNonRetryableAuthError(e)) {
        _recordFailure();
      }
      debugPrint('[FirebaseStorageService] downloadBytes($storagePath) failed: $e');
      return null;
    }
  }

  @override
  Future<void> deleteByPath(String? storagePath) async {
    if (storagePath == null || storagePath.trim().isEmpty) return;
    final removed = _downloadCache.remove(storagePath);
    if (removed != null) _cacheBytes -= removed.length;

    final storage = _storage;
    if (storage == null) return;
    try {
      await storage.ref().child(storagePath).delete().timeout(deleteTimeout);
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found') return;
      debugPrint('[FirebaseStorageService] deleteByPath($storagePath) warning: ${e.code}');
    } catch (e) {
      debugPrint('[FirebaseStorageService] deleteByPath($storagePath) error: $e');
    }
  }

  @visibleForTesting
  void putInCache(String key, Uint8List bytes) {
    final limit = maxCacheBytes;
    if (bytes.length > limit) return;

    final existing = _downloadCache.remove(key);
    if (existing != null) _cacheBytes -= existing.length;

    _downloadCache[key] = bytes;
    _cacheBytes += bytes.length;
    trimCacheToBudget();
  }

  void clearCache() {
    _downloadCache.clear();
    _cacheBytes = 0;
  }
}
