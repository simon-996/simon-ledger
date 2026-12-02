import 'package:flutter_test/flutter_test.dart';
import 'package:simon_ledger_flutter/core/models/person.dart';
import 'package:simon_ledger_flutter/core/models/person_lookup.dart';

void main() {
  group('person lookup helpers', () {
    test('indexes people by uuid', () {
      final alice = _person('alice', 'Alice', 'A');
      final bob = _person('bob', 'Bob', 'B');

      final lookup = peopleByUuid([alice, bob]);

      expect(lookup['alice'], same(alice));
      expect(lookup['bob'], same(bob));
    });

    test('indexes synced remote uuid as an alias', () {
      final alice = _person('local-alice', 'Alice', 'A')
        ..syncedRemoteUuid = 'remote-alice';

      final lookup = peopleByUuid([alice]);

      expect(lookup['local-alice'], same(alice));
      expect(lookup['remote-alice'], same(alice));
    });

    test('indexes linked user uuid as an alias', () {
      final self = _person('self', 'Simon', 'S')..linkedUserUuid = 'user-simon';

      final lookup = peopleByUuid([self]);

      expect(lookup['self'], same(self));
      expect(lookup['user-simon'], same(self));
    });

    test('keeps direct uuid mapping before synced alias', () {
      final localAlice = _person('local-alice', 'Local Alice', 'L')
        ..syncedRemoteUuid = 'remote-alice';
      final remoteAlice = _person('remote-alice', 'Remote Alice', 'R');

      final lookup = peopleByUuid([localAlice, remoteAlice]);

      expect(lookup['local-alice'], same(localAlice));
      expect(lookup['remote-alice'], same(remoteAlice));
    });

    test('collapses local, pending-copy and remote records of one account', () {
      final localSelf = _person('self:account', 'Simon', 'S')
        ..isLocalSelf = true
        ..linkedUserUuid = 'user-simon';
      final pendingCopy = _person('self', 'Simon', 'S')
        ..isLocalSelf = true
        ..linkedUserUuid = 'user-simon'
        ..syncedRemoteUuid = 'remote-simon';
      final remoteCopy = _person('remote-simon', 'Simon', 'S')
        ..linkedUserUuid = 'user-simon';

      expect(canonicalPersonUuidFor(localSelf, localSelf.uuid), 'user-simon');
      expect(
        canonicalPersonUuidFor(pendingCopy, pendingCopy.uuid),
        'user-simon',
      );
      expect(canonicalPersonUuidFor(remoteCopy, remoteCopy.uuid), 'user-simon');
    });

    test('maps canonical account uuid back to local person row', () {
      final self = _person('self', 'Simon', 'S')
        ..linkedUserUuid = 'user-simon'
        ..syncedRemoteUuid = 'remote-simon';

      expect(localPersonUuidForCanonical([self], 'user-simon'), 'self');
      expect(localPersonUuidForCanonical([self], 'remote-simon'), 'self');
      expect(localPersonUuidForCanonical([self], 'self'), 'self');
      expect(localPersonUuidForCanonical([self], 'missing'), 'missing');
    });

    test('prefers the remote-backed row when account duplicates exist', () {
      final localSelf = _person('self:account', 'Simon', 'S')
        ..isLocalSelf = true
        ..linkedUserUuid = 'user-simon';
      final pendingCopy = _person('self', 'Simon', 'S')
        ..isLocalSelf = true
        ..linkedUserUuid = 'user-simon'
        ..syncedRemoteUuid = 'remote-simon';
      final remoteCopy = _person('remote-simon', 'Simon', 'S')
        ..linkedUserUuid = 'user-simon';

      expect(
        localPersonUuidForCanonical(
          [localSelf, pendingCopy, remoteCopy],
          'user-simon',
        ),
        'self',
      );
      expect(
        localPersonUuidForCanonical(
          [localSelf, pendingCopy, remoteCopy],
          'remote-simon',
        ),
        'remote-simon',
      );
    });

    test('returns fallback person when uuid is missing', () {
      final fallback = personOrFallback(peopleByUuid([]), 'missing');

      expect(fallback.uuid, 'missing');
      expect(fallback.name, '未知');
      expect(fallback.avatar, '👤');
    });

    test('renders avatar string with fallback markers', () {
      final lookup = peopleByUuid([
        _person('alice', 'Alice', 'A'),
        _person('bob', 'Bob', 'B'),
      ]);

      expect(avatarsForPeople(lookup, ['alice', 'missing', 'bob']), 'A?B');
    });
  });
}

Person _person(String uuid, String name, String avatar) {
  return Person()
    ..uuid = uuid
    ..name = name
    ..avatar = avatar;
}
