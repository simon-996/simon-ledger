import 'person.dart';

Map<String, Person> peopleByUuid(Iterable<Person> people) {
  final lookup = <String, Person>{};
  for (final person in people) {
    lookup[person.uuid] = person;
  }
  for (final person in people) {
    final syncedRemoteUuid = person.syncedRemoteUuid;
    if (syncedRemoteUuid == null || syncedRemoteUuid.isEmpty) {
      continue;
    }
    lookup.putIfAbsent(syncedRemoteUuid, () => person);
  }
  for (final person in people) {
    final linkedUserUuid = person.linkedUserUuid;
    if (linkedUserUuid == null || linkedUserUuid.isEmpty) {
      continue;
    }
    lookup.putIfAbsent(linkedUserUuid, () => person);
  }
  return lookup;
}

Person personOrFallback(
  Map<String, Person> peopleByUuid,
  String uuid, {
  String name = '未知',
  String avatar = '👤',
}) {
  return peopleByUuid[uuid] ??
      (Person()
        ..uuid = uuid
        ..name = name
        ..avatar = avatar);
}

/// Stable identity for balance and settlement aggregation.
///
/// A person record may exist several times while a local self row, its
/// pending-upload copy and its remote copy coexist. The linked account UUID
/// identifies all of them as the same person, even when only some rows have a
/// synced remote UUID yet.
String canonicalPersonUuidFor(Person? person, String fallback) {
  final linkedUserUuid = person?.linkedUserUuid;
  if (linkedUserUuid != null && linkedUserUuid.isNotEmpty) {
    return linkedUserUuid;
  }
  final remoteUuid = person?.syncedRemoteUuid;
  if (remoteUuid != null && remoteUuid.isNotEmpty) {
    return remoteUuid;
  }
  return person?.uuid ?? fallback;
}

/// Reads a balance calculated with canonical person keys while still
/// supporting legacy local-only people keys.
double personBalanceAmount(Map<String, double> balances, Person person) {
  final canonical = canonicalPersonUuidFor(person, person.uuid);
  final canonicalBalance = balances[canonical];
  if (canonicalBalance != null) return canonicalBalance;
  final remoteUuid = person.syncedRemoteUuid;
  if (remoteUuid != null && remoteUuid.isNotEmpty) {
    final remoteBalance = balances[remoteUuid];
    if (remoteBalance != null) return remoteBalance;
  }
  return balances[person.uuid] ?? 0.0;
}

/// Resolves a canonical aggregation key back to the local person row UUID used
/// by transaction persistence. Aggregation may key people by their linked
/// account UUID, while the API only accepts ledger person UUIDs.
///
/// Prefers an exact UUID match, then a synced remote copy, then a non-local
/// placeholder. This keeps settlements valid when duplicate person rows for the
/// same account still exist in the local cache.
Person? localPersonForCanonical(
  Iterable<Person> people,
  String canonicalUuid,
) {
  final candidates = people
      .where(
        (person) =>
            person.uuid == canonicalUuid ||
            person.syncedRemoteUuid == canonicalUuid ||
            person.linkedUserUuid == canonicalUuid,
      )
      .toList();
  if (candidates.isEmpty) return null;
  int priority(Person person) {
    if (person.uuid == canonicalUuid) return 4;
    if (person.syncedRemoteUuid == canonicalUuid) return 3;
    if (person.syncedRemoteUuid != null &&
        person.syncedRemoteUuid!.isNotEmpty) {
      return 2;
    }
    return person.isLocalSelf ? 0 : 1;
  }

  var best = candidates.first;
  for (final candidate in candidates.skip(1)) {
    if (priority(candidate) > priority(best)) best = candidate;
  }
  return best;
}

String localPersonUuidForCanonical(
  Iterable<Person> people,
  String canonicalUuid,
) {
  return localPersonForCanonical(people, canonicalUuid)?.uuid ?? canonicalUuid;
}

String avatarsForPeople(
  Map<String, Person> peopleByUuid,
  Iterable<String> uuids, {
  String fallbackAvatar = '?',
}) {
  return uuids
      .map((uuid) => peopleByUuid[uuid]?.avatar ?? fallbackAvatar)
      .join();
}
