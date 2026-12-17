import 'package:flutter_test/flutter_test.dart';
import 'package:bookkeeping_app/core/errors/failures.dart';
import 'package:bookkeeping_app/domain/entities/friend.dart';
import 'package:bookkeeping_app/data/repositories/in_memory_friends_repository.dart';

import '../fixtures/sample_data.dart';

void main() {
  late InMemoryFriendsRepository repository;

  setUp(() {
    repository = InMemoryFriendsRepository(initial: SampleData.friends);
  });

  group('FriendsRepository CRUD & Persistence Tests', () {
    test('retrieves all friends correctly', () async {
      final list = await repository.getFriends();
      expect(list.length, equals(3));
      expect(
        list.map((f) => f.name),
        containsAll(['Alice Johnson', 'Bob Smith', 'Charlie Brown']),
      );
    });

    test('retrieves friend by ID and handles missing ID', () async {
      final friend = await repository.getFriendById('f1');
      expect(friend, isNotNull);
      expect(friend!.name, equals('Alice Johnson'));

      final missing = await repository.getFriendById('unknown');
      expect(missing, isNull);
    });

    test('adds new friend successfully', () async {
      final newFriend = Friend(
        id: 'f4',
        name: 'David Miller',
        createdAt: DateTime.now(),
      );
      final added = await repository.addFriend(newFriend);
      expect(added.id, equals('f4'));

      final list = await repository.getFriends();
      expect(list.length, equals(4));
    });

    test('rejects duplicate friend names, emails, and phones with DuplicateFailure', () async {
      final duplicateName = Friend(
        id: 'f4',
        name: '  ALICE johnson  ',
        createdAt: DateTime.now(),
      );
      await expectLater(
        () => repository.addFriend(duplicateName),
        throwsA(isA<DuplicateFailure>()),
      );

      final duplicateEmail = Friend(
        id: 'f5',
        name: 'Someone Else',
        email: '  ALICE@EXAMPLE.COM ',
        createdAt: DateTime.now(),
      );
      await expectLater(
        () => repository.addFriend(duplicateEmail),
        throwsA(isA<DuplicateFailure>()),
      );

      final duplicatePhone = Friend(
        id: 'f6',
        name: 'Phone Twin',
        phone: '(555) 0101',
        createdAt: DateTime.now(),
      );
      await expectLater(
        () => repository.addFriend(duplicatePhone),
        throwsA(isA<DuplicateFailure>()),
      );

      // Multiple friends with empty/null email & phone are allowed.
      final blankContacts = Friend(
        id: 'f7',
        name: 'Dana White',
        email: '   ',
        phone: '',
        createdAt: DateTime.now(),
      );
      await repository.addFriend(blankContacts);
      expect((await repository.getFriends()).length, equals(4));
    });

    test('updates friend allowing self-contact while rejecting other friend duplicates', () async {
      // Updating self without changing email/phone/name succeeds.
      final selfUpdate = SampleData.friendAlice.copyWith(
        name: 'Alice Johnson',
        email: 'alice@example.com',
        phone: '555-0101',
      );
      await repository.updateFriend(selfUpdate);
      expect(
        (await repository.getFriendById('f1'))?.name,
        equals('Alice Johnson'),
      );

      // Updating self to match Bob's name or email fails.
      await expectLater(
        () => repository.updateFriend(
          SampleData.friendAlice.copyWith(name: '  bob smith '),
        ),
        throwsA(isA<DuplicateFailure>()),
      );
      await expectLater(
        () => repository.updateFriend(
          SampleData.friendAlice.copyWith(email: 'BOB@EXAMPLE.COM'),
        ),
        throwsA(isA<DuplicateFailure>()),
      );

      // Updating non-existent friend throws NotFoundFailure.
      await expectLater(
        () => repository.updateFriend(
          Friend(id: 'missing', name: 'Ghost', createdAt: DateTime.now()),
        ),
        throwsA(isA<NotFoundFailure>()),
      );
    });

    test('updates friend correctly', () async {
      final updated = SampleData.friendAlice.copyWith(name: 'Alice Cooper');
      await repository.updateFriend(updated);

      final fetched = await repository.getFriendById('f1');
      expect(fetched?.name, equals('Alice Cooper'));
    });

    test('deletes friend correctly', () async {
      await repository.deleteFriend('f3');
      final list = await repository.getFriends();
      expect(list.length, equals(2));
      expect(await repository.getFriendById('f3'), isNull);
    });

    test('clearAll empties repository and notifies stream listeners', () async {
      final emitted = <List<Friend>>[];
      final sub = repository.watchFriends().listen(emitted.add);

      await repository.clearAll();
      await Future<void>.delayed(Duration.zero);

      expect(await repository.getFriends(), isEmpty);
      expect(emitted.last, isEmpty);
      await sub.cancel();
    });
  });
}
