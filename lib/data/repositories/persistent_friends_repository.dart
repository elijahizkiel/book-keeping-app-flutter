import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/data/models/friend_model.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/repositories/friends_repository.dart';

class PersistentFriendsRepository implements FriendsRepository {
  static const _keyFriends = 'bookkeeping_friends_store_v1';
  final SharedPreferences _prefs;
  final List<Friend> _cache = [];
  final _controller = StreamController<List<Friend>>.broadcast();

  PersistentFriendsRepository(this._prefs) {
    _load();
  }

  void _load() {
    final raw = _prefs.getString(_keyFriends);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          _cache.clear();
          for (final item in decoded) {
            if (item is Map) {
              try {
                _cache.add(
                  FriendModel.fromJson(Map<String, dynamic>.from(item)),
                );
              } catch (_) {
                // Skip corrupt entry without discarding valid friends
              }
            }
          }
        }
      } catch (_) {
        _cache.clear();
      }
    }
    _notify();
  }

  Future<void> _persistWithRollback(List<Friend> snapshot) async {
    try {
      final list = _cache.map((f) => FriendModel.toJson(f)).toList();
      final ok = await _prefs.setString(_keyFriends, jsonEncode(list));
      if (!ok) {
        throw const StorageFailure(
          'Failed to persist friends to local storage',
        );
      }
      _notify();
    } catch (e) {
      _cache
        ..clear()
        ..addAll(snapshot);
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to persist friends: $e');
    }
  }

  void _notify() {
    _controller.add(List.unmodifiable(_cache));
  }

  void _assertNoDuplicate(Friend candidate, {String? excludeId}) {
    for (final existing in _cache) {
      if (excludeId != null && existing.id == excludeId) continue;
      if (existing.normalizedName == candidate.normalizedName) {
        throw const DuplicateFailure('A friend with this name already exists');
      }
      if (candidate.normalizedEmail != null &&
          existing.normalizedEmail == candidate.normalizedEmail) {
        throw const DuplicateFailure('A friend with this email already exists');
      }
      if (candidate.normalizedPhone != null &&
          existing.normalizedPhone == candidate.normalizedPhone) {
        throw const DuplicateFailure(
          'A friend with this phone number already exists',
        );
      }
    }
  }

  @override
  Future<List<Friend>> getFriends() async {
    return List.unmodifiable(_cache);
  }

  @override
  Future<Friend?> getFriendById(String id) async {
    try {
      return _cache.firstWhere((f) => f.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Friend> addFriend(Friend friend) async {
    _assertNoDuplicate(friend);
    final snapshot = List<Friend>.from(_cache);
    _cache.add(friend);
    await _persistWithRollback(snapshot);
    return friend;
  }

  @override
  Future<Friend> updateFriend(Friend friend) async {
    final index = _cache.indexWhere((f) => f.id == friend.id);
    if (index == -1) {
      throw const NotFoundFailure('Friend not found');
    }
    _assertNoDuplicate(friend, excludeId: friend.id);
    final snapshot = List<Friend>.from(_cache);
    _cache[index] = friend;
    await _persistWithRollback(snapshot);
    return friend;
  }

  void _assertNoDuplicatesInBatch(List<Friend> friends) {
    final seenIds = <String>{};
    final seenNames = <String>{};
    final seenEmails = <String>{};
    final seenPhones = <String>{};

    for (final friend in friends) {
      if (!seenIds.add(friend.id)) {
        throw const DuplicateFailure('A friend with this ID already exists');
      }
      if (!seenNames.add(friend.normalizedName)) {
        throw const DuplicateFailure('A friend with this name already exists');
      }
      final email = friend.normalizedEmail;
      if (email != null && !seenEmails.add(email)) {
        throw const DuplicateFailure('A friend with this email already exists');
      }
      final phone = friend.normalizedPhone;
      if (phone != null && !seenPhones.add(phone)) {
        throw const DuplicateFailure(
          'A friend with this phone number already exists',
        );
      }
    }
  }

  @override
  Future<void> deleteFriend(String id) async {
    final snapshot = List<Friend>.from(_cache);
    _cache.removeWhere((f) => f.id == id);
    await _persistWithRollback(snapshot);
  }

  @override
  Future<void> replaceAll(List<Friend> friends) async {
    _assertNoDuplicatesInBatch(friends);
    final snapshot = List<Friend>.from(_cache);
    _cache
      ..clear()
      ..addAll(friends);
    await _persistWithRollback(snapshot);
  }

  @override
  Stream<List<Friend>> watchFriends() {
    return _controller.stream;
  }

  @override
  Future<void> clearAll() async {
    try {
      final ok = await _prefs.remove(_keyFriends);
      if (!ok) {
        throw const StorageFailure(
          'Failed to clear friends from local storage',
        );
      }
      _cache.clear();
      _notify();
    } catch (e) {
      if (e is Failure) rethrow;
      throw StorageFailure('Failed to clear friends: $e');
    }
  }
}
