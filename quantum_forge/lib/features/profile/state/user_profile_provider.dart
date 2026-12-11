import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../data/user_profile_repository.dart';

class UserProfileNotifier extends ChangeNotifier {
  final UserProfileRepository _repository;
  StreamSubscription<User?>? _authSub;

  UserProfileData _profile = const UserProfileData();
  bool _loading = false;
  bool _saving = false;
  double? _uploadProgress;
  String? _error;

  UserProfileNotifier({
    UserProfileRepository? repository,
    bool listenToAuth = true,
  }) : _repository = repository ?? UserProfileRepository() {
    if (listenToAuth) {
      _attachAuthListener();
    }
    unawaited(refresh());
  }

  UserProfileData get profile => _profile;
  bool get isLoading => _loading;
  bool get isSaving => _saving;
  double? get uploadProgress => _uploadProgress;
  String? get error => _error;

  void _attachAuthListener() {
    try {
      if (Firebase.apps.isEmpty) return;
      _authSub = FirebaseAuth.instance.authStateChanges().listen((_) {
        unawaited(refresh());
      });
    } catch (_) {
      // Safe fallback when Firebase is unavailable (e.g. VM tests / offline).
    }
  }

  Future<void> refresh() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      _profile = await _repository.loadProfile();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<bool> updateProfile({
    required String displayName,
    required String institution,
    required String curriculumTrack,
    required String specialty,
    required String bio,
  }) async {
    _saving = true;
    _error = null;
    notifyListeners();
    try {
      _profile = await _repository.updateProfileFields(
        _profile,
        displayName: displayName,
        institution: institution,
        curriculumTrack: curriculumTrack,
        specialty: specialty,
        bio: bio,
      );
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<bool> uploadAvatar(
    Uint8List bytes, {
    String fallbackContentType = 'image/webp',
  }) async {
    _saving = true;
    _uploadProgress = 0.0;
    _error = null;
    notifyListeners();
    try {
      _profile = await _repository.uploadAvatar(
        _profile,
        bytes,
        fallbackContentType: fallbackContentType,
        onProgress: (p) {
          _uploadProgress = p;
          notifyListeners();
        },
      );
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _saving = false;
      _uploadProgress = null;
      notifyListeners();
    }
  }

  Future<bool> removeAvatar() async {
    _saving = true;
    _error = null;
    notifyListeners();
    try {
      _profile = await _repository.removeAvatar(_profile);
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<bool> uploadCredential(
    Uint8List bytes, {
    required String fileName,
    required String contentType,
  }) async {
    _saving = true;
    _uploadProgress = 0.0;
    _error = null;
    notifyListeners();
    try {
      _profile = await _repository.uploadCredential(
        _profile,
        bytes,
        fileName: fileName,
        contentType: contentType,
        onProgress: (p) {
          _uploadProgress = p;
          notifyListeners();
        },
      );
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _saving = false;
      _uploadProgress = null;
      notifyListeners();
    }
  }

  Future<bool> deleteCredential(ProfileCredentialRecord record) async {
    _saving = true;
    _error = null;
    notifyListeners();
    try {
      _profile = await _repository.deleteCredential(_profile, record);
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  Future<CloudExportRecord?> saveExport({
    required String name,
    required String source,
    required Uint8List bytes,
    required String contentType,
  }) async {
    _saving = true;
    _uploadProgress = 0.0;
    _error = null;
    notifyListeners();
    try {
      final record = await _repository.saveCloudExport(
        name: name,
        source: source,
        bytes: bytes,
        contentType: contentType,
        onProgress: (p) {
          _uploadProgress = p;
          notifyListeners();
        },
      );
      _profile = _profile.copyWith(
        exports: [record, ..._profile.exports],
      );
      return record;
    } catch (e) {
      _error = e.toString();
      return null;
    } finally {
      _saving = false;
      _uploadProgress = null;
      notifyListeners();
    }
  }

  Future<bool> deleteExport(CloudExportRecord record) async {
    _saving = true;
    _error = null;
    notifyListeners();
    try {
      _profile = await _repository.deleteCloudExport(_profile, record);
      return true;
    } catch (e) {
      _error = e.toString();
      return false;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(_authSub?.cancel());
    super.dispose();
  }
}
