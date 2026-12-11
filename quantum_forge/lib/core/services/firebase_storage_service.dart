import 'dart:async';
import 'dart:collection';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

class StorageUploadResult {
  final String storagePath;
  final String downloadUrl;
  final int byteCount;
  final String contentType;

  const StorageUploadResult({
    required this.storagePath,
    required this.downloadUrl,
    required this.byteCount,
    required this.contentType,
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

  Future<Uint8List?> downloadBytes(String storagePath, {int maxSizeBytes = 15 * 1024 * 1024});

  Future<void> deleteByPath(String? storagePath);
}

/// Resilient Firebase Cloud Storage service with lazy initialization,
/// exponential retry (up to 3 attempts), progress streaming, in-memory LRU
/// download cache, and safe object-not-found deletion.
class FirebaseStorageService implements StorageRepository {
  FirebaseStorageService._();
  static final FirebaseStorageService instance = FirebaseStorageService._();

  static const int _maxCacheEntries = 24;
  final LinkedHashMap<String, Uint8List> _downloadCache = LinkedHashMap<String, Uint8List>();

  FirebaseStorage? get _storage {
    if (Firebase.apps.isEmpty) return null;
    try {
      return FirebaseStorage.instance;
    } catch (_) {
      return null;
    }
  }

  bool get isAvailable => _storage != null;

  @override
  Future<StorageUploadResult> uploadBytes({
    required String path,
    required Uint8List bytes,
    required String contentType,
    Map<String, String>? customMetadata,
    String? cacheControl,
    void Function(double progress)? onProgress,
  }) async {
    final storage = _storage;
    if (storage == null) {
      throw StateError('FirebaseStorage unavailable (Firebase not initialized)');
    }

    final metadata = SettableMetadata(
      contentType: contentType,
      cacheControl: cacheControl ?? 'public, max-age=3600',
      customMetadata: customMetadata,
    );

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
          await task;
        } finally {
          await sub?.cancel();
        }
        onProgress?.call(1.0);
        final url = await ref.getDownloadURL();
        _putInCache(path, bytes);
        return StorageUploadResult(
          storagePath: path,
          downloadUrl: url,
          byteCount: bytes.length,
          contentType: contentType,
        );
      } catch (e) {
        lastError = e;
        if (attempt < 2) {
          await Future<void>.delayed(Duration(milliseconds: 300 * (1 << attempt)));
        }
      }
    }
    throw lastError ?? StateError('Upload failed for $path');
  }

  @override
  Future<Uint8List?> downloadBytes(
    String storagePath, {
    int maxSizeBytes = 15 * 1024 * 1024,
  }) async {
    final cached = _downloadCache.remove(storagePath);
    if (cached != null) {
      _downloadCache[storagePath] = cached;
      return cached;
    }

    final storage = _storage;
    if (storage == null) return null;
    try {
      final data = await storage.ref().child(storagePath).getData(maxSizeBytes);
      if (data != null) {
        _putInCache(storagePath, data);
      }
      return data;
    } catch (e) {
      debugPrint('[FirebaseStorageService] downloadBytes($storagePath) failed: $e');
      return null;
    }
  }

  @override
  Future<void> deleteByPath(String? storagePath) async {
    if (storagePath == null || storagePath.trim().isEmpty) return;
    _downloadCache.remove(storagePath);
    final storage = _storage;
    if (storage == null) return;
    try {
      await storage.ref().child(storagePath).delete();
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found') return;
      debugPrint('[FirebaseStorageService] deleteByPath($storagePath) warning: ${e.code}');
    } catch (e) {
      debugPrint('[FirebaseStorageService] deleteByPath($storagePath) error: $e');
    }
  }

  void _putInCache(String key, Uint8List bytes) {
    if (bytes.length > 8 * 1024 * 1024) return;
    _downloadCache.remove(key);
    if (_downloadCache.length >= _maxCacheEntries) {
      _downloadCache.remove(_downloadCache.keys.first);
    }
    _downloadCache[key] = bytes;
  }

  void clearCache() => _downloadCache.clear();
}
