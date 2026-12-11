import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../../../core/services/app_storage.dart';
import '../../../core/services/avatar_compressor.dart';
import '../../../core/services/firebase_storage_service.dart';

class ProfileCredentialRecord {
  final String id;
  final String name;
  final String storagePath;
  final String downloadUrl;
  final String contentType;
  final int byteCount;
  final DateTime uploadedAt;

  const ProfileCredentialRecord({
    required this.id,
    required this.name,
    required this.storagePath,
    required this.downloadUrl,
    required this.contentType,
    required this.byteCount,
    required this.uploadedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'storage_path': storagePath,
        'download_url': downloadUrl,
        'content_type': contentType,
        'byte_count': byteCount,
        'uploaded_at': uploadedAt.toIso8601String(),
      };

  factory ProfileCredentialRecord.fromJson(Map<String, dynamic> json) {
    return ProfileCredentialRecord(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Credential').toString(),
      storagePath: (json['storage_path'] ?? '').toString(),
      downloadUrl: (json['download_url'] ?? '').toString(),
      contentType: (json['content_type'] ?? 'application/octet-stream').toString(),
      byteCount: (json['byte_count'] as num?)?.toInt() ?? 0,
      uploadedAt: DateTime.tryParse((json['uploaded_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class CloudExportRecord {
  final String id;
  final String name;
  final String source;
  final String storagePath;
  final String downloadUrl;
  final String contentType;
  final int byteCount;
  final DateTime createdAt;

  const CloudExportRecord({
    required this.id,
    required this.name,
    required this.source,
    required this.storagePath,
    required this.downloadUrl,
    required this.contentType,
    required this.byteCount,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'source': source,
        'storage_path': storagePath,
        'download_url': downloadUrl,
        'content_type': contentType,
        'byte_count': byteCount,
        'created_at': createdAt.toIso8601String(),
      };

  factory CloudExportRecord.fromJson(Map<String, dynamic> json) {
    return CloudExportRecord(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Export').toString(),
      source: (json['source'] ?? 'Workspace').toString(),
      storagePath: (json['storage_path'] ?? '').toString(),
      downloadUrl: (json['download_url'] ?? '').toString(),
      contentType: (json['content_type'] ?? 'application/octet-stream').toString(),
      byteCount: (json['byte_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse((json['created_at'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class UserProfileData {
  final String? uid;
  final String displayName;
  final String? email;
  final String? photoUrl;
  final String? avatarStoragePath;
  final String? avatarSha256;
  final String institution;
  final String curriculumTrack;
  final String specialty;
  final String bio;
  final List<ProfileCredentialRecord> credentials;
  final List<CloudExportRecord> exports;
  final bool isGuest;

  const UserProfileData({
    this.uid,
    this.displayName = 'Guest Researcher',
    this.email,
    this.photoUrl,
    this.avatarStoragePath,
    this.avatarSha256,
    this.institution = '',
    this.curriculumTrack = 'Computational Chemistry',
    this.specialty = '',
    this.bio = '',
    this.credentials = const [],
    this.exports = const [],
    this.isGuest = true,
  });

  int get totalCloudBytes {
    var total = 0;
    for (final c in credentials) {
      total += c.byteCount;
    }
    for (final e in exports) {
      total += e.byteCount;
    }
    return total;
  }

  UserProfileData copyWith({
    String? uid,
    bool clearUid = false,
    String? displayName,
    String? email,
    bool clearEmail = false,
    String? photoUrl,
    bool clearPhotoUrl = false,
    String? avatarStoragePath,
    bool clearAvatarStoragePath = false,
    String? avatarSha256,
    bool clearAvatarSha256 = false,
    String? institution,
    String? curriculumTrack,
    String? specialty,
    String? bio,
    List<ProfileCredentialRecord>? credentials,
    List<CloudExportRecord>? exports,
    bool? isGuest,
  }) {
    return UserProfileData(
      uid: clearUid ? null : (uid ?? this.uid),
      displayName: displayName ?? this.displayName,
      email: clearEmail ? null : (email ?? this.email),
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      avatarStoragePath: clearAvatarStoragePath
          ? null
          : (avatarStoragePath ?? this.avatarStoragePath),
      avatarSha256:
          clearAvatarSha256 ? null : (avatarSha256 ?? this.avatarSha256),
      institution: institution ?? this.institution,
      curriculumTrack: curriculumTrack ?? this.curriculumTrack,
      specialty: specialty ?? this.specialty,
      bio: bio ?? this.bio,
      credentials: credentials ?? this.credentials,
      exports: exports ?? this.exports,
      isGuest: isGuest ?? this.isGuest,
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'display_name': displayName,
        'email': email,
        'photo_url': photoUrl,
        'avatar_storage_path': avatarStoragePath,
        'avatar_sha256': avatarSha256,
        'institution': institution,
        'curriculum_track': curriculumTrack,
        'specialty': specialty,
        'bio': bio,
        'credentials': credentials.map((c) => c.toJson()).toList(),
        'exports': exports.map((e) => e.toJson()).toList(),
        'is_guest': isGuest,
      };

  factory UserProfileData.fromJson(Map<String, dynamic> json) {
    final rawCreds = json['credentials'];
    final creds = rawCreds is List
        ? rawCreds
            .whereType<Map>()
            .map((m) => ProfileCredentialRecord.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : <ProfileCredentialRecord>[];

    final rawExports = json['exports'];
    final exportsList = rawExports is List
        ? rawExports
            .whereType<Map>()
            .map((m) => CloudExportRecord.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : <CloudExportRecord>[];

    return UserProfileData(
      uid: json['uid']?.toString(),
      displayName: (json['display_name'] ?? 'Guest Researcher').toString(),
      email: json['email']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      avatarStoragePath: json['avatar_storage_path']?.toString(),
      avatarSha256: json['avatar_sha256']?.toString(),
      institution: (json['institution'] ?? '').toString(),
      curriculumTrack:
          (json['curriculum_track'] ?? 'Computational Chemistry').toString(),
      specialty: (json['specialty'] ?? '').toString(),
      bio: (json['bio'] ?? '').toString(),
      credentials: creds,
      exports: exportsList,
      isGuest: json['is_guest'] == true || json['uid'] == null,
    );
  }
}

class UserProfileRepository {
  static const String _guestProfileKey = 'qf_guest_profile_v1';
  static const String _authProfileCacheKey = 'qf_auth_profile_cache_v1';

  final StorageRepository _storage;
  final StorageOutboxQueue _outbox;
  final String? Function()? _uidOverride;
  final bool _useFirebase;
  final Future<void> Function(String uid, Map<String, dynamic> fields)?
      _dbCommitOverride;

  UserProfileRepository({
    StorageRepository? storage,
    StorageOutboxQueue? outbox,
    this._uidOverride,
    this._useFirebase = true,
    this._dbCommitOverride,
  })  : _storage = storage ?? FirebaseStorageService.instance,
        _outbox = outbox ?? StorageOutboxQueue.instance;

  bool get _firebaseReady {
    if (!_useFirebase) return false;
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  User? get _currentUser {
    if (!_firebaseReady) return null;
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  String? get currentUid => _uidOverride?.call() ?? _currentUser?.uid;

  Future<UserProfileData> loadProfile() async {
    final uid = currentUid;
    if (uid == null || uid.isEmpty) {
      return _loadLocalProfile(_guestProfileKey, isGuest: true);
    }

    // Best-effort flush of any pending offline/guest uploads on sign-in/load.
    unawaited(flushOutbox());

    final authUser = _currentUser;
    var base = _loadLocalProfile('${_authProfileCacheKey}_$uid', isGuest: false)
        .copyWith(
      uid: uid,
      email: authUser?.email,
      isGuest: false,
    );
    if (authUser != null) {
      final authDisplayName = authUser.displayName;
      if (authDisplayName != null &&
          authDisplayName.trim().isNotEmpty &&
          base.displayName == 'Guest Researcher') {
        base = base.copyWith(displayName: authDisplayName.trim());
      }
      final authPhoto = authUser.photoURL;
      if (authPhoto != null &&
          authPhoto.trim().isNotEmpty &&
          (base.photoUrl == null || base.photoUrl!.isEmpty)) {
        base = base.copyWith(photoUrl: authPhoto.trim());
      }
    }

    if (!_firebaseReady) {
      return base;
    }

    try {
      final db = FirebaseFirestore.instance;
      final docSnap = await db.collection('users').doc(uid).get();
      if (docSnap.exists) {
        final data = docSnap.data() ?? <String, dynamic>{};
        final rawCreds = data['credentials'];
        final creds = rawCreds is List
            ? rawCreds
                .whereType<Map>()
                .map((m) => ProfileCredentialRecord.fromJson(
                    Map<String, dynamic>.from(m)))
                .toList()
            : base.credentials;

        base = base.copyWith(
          displayName: (data['display_name'] ??
                  data['displayName'] ??
                  authUser?.displayName ??
                  base.displayName)
              .toString(),
          email: (data['email'] ?? authUser?.email ?? base.email)?.toString(),
          photoUrl: (data['photo_url'] ??
                  authUser?.photoURL ??
                  base.photoUrl)
              ?.toString(),
          avatarStoragePath:
              (data['avatar_storage_path'] ?? base.avatarStoragePath)
                  ?.toString(),
          institution: (data['institution'] ?? base.institution).toString(),
          curriculumTrack:
              (data['curriculum_track'] ?? base.curriculumTrack).toString(),
          specialty: (data['specialty'] ?? base.specialty).toString(),
          bio: (data['bio'] ?? base.bio).toString(),
          credentials: creds,
        );
      }

      final exportsSnap = await db
          .collection('users')
          .doc(uid)
          .collection('exports')
          .orderBy('created_at', descending: true)
          .limit(50)
          .get();

      final exports = exportsSnap.docs
          .map((d) => CloudExportRecord.fromJson({
                ...d.data(),
                'id': d.id,
              }))
          .toList();

      base = base.copyWith(exports: exports);
      _saveLocalProfile('${_authProfileCacheKey}_$uid', base);
    } catch (e) {
      debugPrint('UserProfileRepository.loadProfile fallback to cache: $e');
    }

    return base;
  }

  Future<UserProfileData> updateProfileFields(
    UserProfileData current, {
    required String displayName,
    required String institution,
    required String curriculumTrack,
    required String specialty,
    required String bio,
  }) async {
    final updated = current.copyWith(
      displayName: displayName.trim().isEmpty
          ? (current.isGuest ? 'Guest Researcher' : 'Researcher')
          : displayName.trim(),
      institution: institution.trim(),
      curriculumTrack: curriculumTrack.trim().isEmpty
          ? 'Computational Chemistry'
          : curriculumTrack.trim(),
      specialty: specialty.trim(),
      bio: bio.trim(),
    );

    final uid = currentUid;
    if (uid == null || uid.isEmpty) {
      _saveLocalProfile(_guestProfileKey, updated.copyWith(isGuest: true));
      return updated.copyWith(isGuest: true);
    }

    _saveLocalProfile('${_authProfileCacheKey}_$uid', updated);

    if (_firebaseReady) {
      try {
        await _currentUser?.updateDisplayName(updated.displayName);
      } catch (e) {
        debugPrint('Auth updateDisplayName warning: $e');
      }
      try {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'display_name': updated.displayName,
          'displayName': updated.displayName,
          'institution': updated.institution,
          'curriculum_track': updated.curriculumTrack,
          'specialty': updated.specialty,
          'bio': updated.bio,
          'updated_at': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Firestore profile update warning: $e');
      }
    }

    return updated;
  }

  Future<UserProfileData> uploadAvatar(
    UserProfileData current,
    Uint8List rawBytes, {
    String fallbackContentType = 'image/webp',
    void Function(double progress)? onProgress,
  }) async {
    final compressed = await AvatarImageCompressor.compress(
      rawBytes,
      fallbackContentType: fallbackContentType,
    );
    final newSha256 = FirebaseStorageService.sha256Hex(compressed.bytes);
    final shortHash = newSha256.substring(0, 8);

    // Idempotent no-op when uploading the exact same avatar bytes
    if (current.avatarSha256 == newSha256 &&
        current.photoUrl != null &&
        current.photoUrl!.isNotEmpty) {
      return current;
    }

    final uid = currentUid;
    final previousPath = current.avatarStoragePath;
    final ts = DateTime.now().millisecondsSinceEpoch;

    if (uid == null || uid.isEmpty) {
      _outbox.enqueue(
        path:
            'users/${StorageOutboxQueue.guestUidPlaceholder}/profile/avatar_${ts}_$shortHash.${compressed.extension}',
        bytes: compressed.bytes,
        contentType: compressed.contentType,
        purpose: 'avatar',
      );
      final dataUrl =
          'data:${compressed.contentType};base64,${base64Encode(compressed.bytes)}';
      final updated = current.copyWith(
        photoUrl: dataUrl,
        clearAvatarStoragePath: true,
        avatarSha256: newSha256,
        isGuest: true,
      );
      _saveLocalProfile(_guestProfileKey, updated);
      return updated;
    }

    final storagePath =
        'users/$uid/profile/avatar_${ts}_$shortHash.${compressed.extension}';
    final StorageUploadResult result;
    try {
      result = await _storage.uploadBytes(
        path: storagePath,
        bytes: compressed.bytes,
        contentType: compressed.contentType,
        customMetadata: {
          'uid': uid,
          'purpose': 'profile_avatar',
          'sha256': newSha256,
        },
        cacheControl: 'public, max-age=31536000',
        onProgress: onProgress,
      );
    } catch (e) {
      // Queue in persistent outbox for automatic retry when connectivity recovers
      _outbox.enqueue(
        path: storagePath,
        bytes: compressed.bytes,
        contentType: compressed.contentType,
        purpose: 'avatar',
        customMetadata: {'uid': uid, 'purpose': 'profile_avatar'},
      );
      rethrow;
    }

    final commitFields = <String, dynamic>{
      'photo_url': result.downloadUrl,
      'avatar_storage_path': result.storagePath,
      'avatar_sha256': newSha256,
      'updated_at': DateTime.now().toIso8601String(),
    };

    // Two-phase atomic commit: update Auth/Firestore first; roll back new blob on failure.
    try {
      await _commitUserFields(uid, commitFields, photoUrlUpdate: result.downloadUrl);
    } catch (e) {
      await _storage.deleteByPath(result.storagePath);
      rethrow;
    }

    final updated = current.copyWith(
      photoUrl: result.downloadUrl,
      avatarStoragePath: result.storagePath,
      avatarSha256: newSha256,
      isGuest: false,
    );
    _saveLocalProfile('${_authProfileCacheKey}_$uid', updated);

    // Delete previous avatar ONLY after DB commit succeeded.
    if (previousPath != null &&
        previousPath.isNotEmpty &&
        previousPath != result.storagePath) {
      await _storage.deleteByPath(previousPath);
    }

    return updated;
  }

  Future<void> _commitUserFields(
    String uid,
    Map<String, dynamic> fields, {
    bool updatePhotoUrl = true,
    String? photoUrlUpdate,
  }) async {
    if (_dbCommitOverride != null) {
      await _dbCommitOverride(uid, fields);
      return;
    }
    if (_firebaseReady) {
      if (updatePhotoUrl) {
        try {
          await _currentUser?.updatePhotoURL(photoUrlUpdate);
        } catch (e) {
          debugPrint('Auth updatePhotoURL warning: $e');
        }
      }
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .set(fields, SetOptions(merge: true));
    }
  }

  Future<int> flushOutbox() async {
    final uid = currentUid;
    if (uid == null || uid.isEmpty) return 0;
    return _outbox.flush(
      storage: _storage,
      uid: uid,
      onUploaded: (entry, result) async {
        if (entry.purpose == 'avatar') {
          await _commitUserFields(
            uid,
            {
              'photo_url': result.downloadUrl,
              'avatar_storage_path': result.storagePath,
              'avatar_sha256': entry.sha256,
              'updated_at': DateTime.now().toIso8601String(),
            },
            photoUrlUpdate: result.downloadUrl,
          );
        } else if (entry.purpose == 'export' && _firebaseReady) {
          final exportId = 'exp_${DateTime.now().millisecondsSinceEpoch}';
          final record = CloudExportRecord(
            id: exportId,
            name: entry.customMetadata['export_name'] ?? 'Offline Export',
            source: entry.customMetadata['source'] ?? 'Workspace',
            storagePath: result.storagePath,
            downloadUrl: result.downloadUrl,
            contentType: result.contentType,
            byteCount: result.byteCount,
            createdAt: entry.createdAt,
          );
          await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .collection('exports')
              .doc(exportId)
              .set(record.toJson());
        }
      },
    );
  }

  Future<UserProfileData> removeAvatar(UserProfileData current) async {
    final previousPath = current.avatarStoragePath;

    final updated = current.copyWith(
      clearPhotoUrl: true,
      clearAvatarStoragePath: true,
      clearAvatarSha256: true,
    );

    final uid = currentUid;
    if (uid == null || uid.isEmpty) {
      _saveLocalProfile(_guestProfileKey, updated.copyWith(isGuest: true));
      return updated;
    }

    await _commitUserFields(
      uid,
      {
        'photo_url': null,
        'avatar_storage_path': null,
        'avatar_sha256': null,
        'updated_at': DateTime.now().toIso8601String(),
      },
      photoUrlUpdate: null,
    );
    _saveLocalProfile('${_authProfileCacheKey}_$uid', updated);

    if (previousPath != null && previousPath.isNotEmpty) {
      await _storage.deleteByPath(previousPath);
    }
    return updated;
  }

  Future<UserProfileData> uploadCredential(
    UserProfileData current,
    Uint8List bytes, {
    required String fileName,
    required String contentType,
    void Function(double progress)? onProgress,
  }) async {
    final uid = currentUid;
    final safeName = _sanitizeFileName(fileName);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final id = 'cred_$ts';

    if (uid == null || uid.isEmpty) {
      final record = ProfileCredentialRecord(
        id: id,
        name: fileName,
        storagePath: '',
        downloadUrl: '',
        contentType: contentType,
        byteCount: bytes.length,
        uploadedAt: DateTime.now(),
      );
      final updated = current.copyWith(
        credentials: [record, ...current.credentials],
        isGuest: true,
      );
      _saveLocalProfile(_guestProfileKey, updated);
      return updated;
    }

    final storagePath = 'users/$uid/profile/credentials/${ts}_$safeName';
    final result = await _storage.uploadBytes(
      path: storagePath,
      bytes: bytes,
      contentType: contentType,
      customMetadata: {
        'uid': uid,
        'original_name': fileName,
        'purpose': 'credential',
      },
      onProgress: onProgress,
    );

    final record = ProfileCredentialRecord(
      id: id,
      name: fileName,
      storagePath: result.storagePath,
      downloadUrl: result.downloadUrl,
      contentType: result.contentType,
      byteCount: result.byteCount,
      uploadedAt: DateTime.now(),
    );

    final updatedCreds = [record, ...current.credentials];
    final updated = current.copyWith(credentials: updatedCreds);
    _saveLocalProfile('${_authProfileCacheKey}_$uid', updated);

    if (_firebaseReady) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'credentials': updatedCreds.map((c) => c.toJson()).toList(),
          'updated_at': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Firestore credential save warning: $e');
      }
    }

    return updated;
  }

  Future<UserProfileData> deleteCredential(
    UserProfileData current,
    ProfileCredentialRecord record,
  ) async {
    if (record.storagePath.isNotEmpty) {
      await _storage.deleteByPath(record.storagePath);
    }

    final updatedCreds =
        current.credentials.where((c) => c.id != record.id).toList();
    final updated = current.copyWith(credentials: updatedCreds);

    final uid = currentUid;
    if (uid == null || uid.isEmpty) {
      _saveLocalProfile(_guestProfileKey, updated.copyWith(isGuest: true));
      return updated;
    }

    _saveLocalProfile('${_authProfileCacheKey}_$uid', updated);
    if (_firebaseReady) {
      try {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'credentials': updatedCreds.map((c) => c.toJson()).toList(),
          'updated_at': DateTime.now().toIso8601String(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Firestore credential delete warning: $e');
      }
    }

    return updated;
  }

  Future<CloudExportRecord> saveCloudExport({
    required String name,
    required String source,
    required Uint8List bytes,
    required String contentType,
    void Function(double progress)? onProgress,
  }) async {
    final uid = currentUid;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final safeName = _sanitizeFileName(name);
    final exportId = 'exp_$ts';

    if (uid == null || uid.isEmpty) {
      _outbox.enqueue(
        path:
            'users/${StorageOutboxQueue.guestUidPlaceholder}/exports/${exportId}_$safeName',
        bytes: bytes,
        contentType: contentType,
        purpose: 'export',
        customMetadata: {'source': source, 'export_name': name},
      );
      final record = CloudExportRecord(
        id: exportId,
        name: name,
        source: source,
        storagePath: '',
        downloadUrl: '',
        contentType: contentType,
        byteCount: bytes.length,
        createdAt: DateTime.now(),
      );
      final current = _loadLocalProfile(_guestProfileKey, isGuest: true);
      final updated = current.copyWith(
        exports: [record, ...current.exports],
      );
      _saveLocalProfile(_guestProfileKey, updated);
      return record;
    }

    final storagePath = 'users/$uid/exports/${exportId}_$safeName';
    final StorageUploadResult result;
    try {
      result = await _storage.uploadBytes(
        path: storagePath,
        bytes: bytes,
        contentType: contentType,
        customMetadata: {
          'uid': uid,
          'source': source,
          'export_name': name,
        },
        onProgress: onProgress,
      );
    } catch (e) {
      _outbox.enqueue(
        path: storagePath,
        bytes: bytes,
        contentType: contentType,
        purpose: 'export',
        customMetadata: {'uid': uid, 'source': source, 'export_name': name},
      );
      rethrow;
    }

    final record = CloudExportRecord(
      id: exportId,
      name: name,
      source: source,
      storagePath: result.storagePath,
      downloadUrl: result.downloadUrl,
      contentType: result.contentType,
      byteCount: result.byteCount,
      createdAt: DateTime.now(),
    );

    if (_firebaseReady) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('exports')
            .doc(exportId)
            .set(record.toJson());
      } catch (e) {
        debugPrint('Firestore export metadata save warning: $e');
      }
    }

    final cached = _loadLocalProfile('${_authProfileCacheKey}_$uid', isGuest: false);
    _saveLocalProfile(
      '${_authProfileCacheKey}_$uid',
      cached.copyWith(exports: [record, ...cached.exports]),
    );

    return record;
  }

  Future<UserProfileData> deleteCloudExport(
    UserProfileData current,
    CloudExportRecord record,
  ) async {
    if (record.storagePath.isNotEmpty) {
      await _storage.deleteByPath(record.storagePath);
    }

    final updatedExports =
        current.exports.where((e) => e.id != record.id).toList();
    final updated = current.copyWith(exports: updatedExports);

    final uid = currentUid;
    if (uid == null || uid.isEmpty) {
      _saveLocalProfile(_guestProfileKey, updated.copyWith(isGuest: true));
      return updated;
    }

    _saveLocalProfile('${_authProfileCacheKey}_$uid', updated);
    if (_firebaseReady) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('exports')
            .doc(record.id)
            .delete();
      } catch (e) {
        debugPrint('Firestore export delete warning: $e');
      }
    }

    return updated;
  }

  UserProfileData _loadLocalProfile(String key, {required bool isGuest}) {
    final raw = AppStorage.getString(key);
    if (raw == null || raw.isEmpty) {
      return UserProfileData(isGuest: isGuest);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return UserProfileData.fromJson(decoded).copyWith(isGuest: isGuest);
      }
    } catch (_) {}
    return UserProfileData(isGuest: isGuest);
  }

  void _saveLocalProfile(String key, UserProfileData data) {
    try {
      AppStorage.setString(key, jsonEncode(data.toJson()));
    } catch (_) {}
  }

  static String _sanitizeFileName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.isEmpty ? 'file.bin' : cleaned;
  }
}
