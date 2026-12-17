import 'dart:async';

import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/domain/repositories/friends_repository.dart';

class InMemoryFriendsRepository implements FriendsRepository {
  final List<Friend> _friends = [];
  final _controller = StreamController<List<Friend>>.broadcast();

  InMemoryFriendsRepository({List<Friend>? initial}) {
    if (initial != null) {
      _friends.addAll(initial);
    }
  }

  void _notify() {
    _controller.add(List.unmodifiable(_friends));
  }

  void _assertNoDuplicate(Friend candidate, {String? excludeId}) {
    for (final existing in _friends) {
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
    return List.unmodifiable(_friends);
  }

  @override
  Future<Friend?> getFriendById(String id) async {
    try {
      return _friends.firstWhere((f) => f.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Friend> addFriend(Friend friend) async {
    _assertNoDuplicate(friend);
    _friends.add(friend);
    _notify();
    return friend;
  }

  @override
  Future<Friend> updateFriend(Friend friend) async {
    final index = _friends.indexWhere((f) => f.id == friend.id);
    if (index == -1) {
      throw const NotFoundFailure('Friend not found');
    }
    _assertNoDuplicate(friend, excludeId: friend.id);
    _friends[index] = friend;
    _notify();
    return friend;
  }

  @override
  Future<void> deleteFriend(String id) async {
    _friends.removeWhere((f) => f.id == id);
    _notify();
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
  Future<void> replaceAll(List<Friend> friends) async {
    _assertNoDuplicatesInBatch(friends);
    _friends
      ..clear()
      ..addAll(friends);
    _notify();
  }

  @override
  Future<void> clearAll() async {
    _friends.clear();
    _notify();
  }

  @override
  Stream<List<Friend>> watchFriends() {
    return _controller.stream;
  }

  void dispose() {
    _controller.close();
  }
}
