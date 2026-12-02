import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database_service.dart';
import '../database/local_data_scope.dart';
import '../models/conflict_record.dart';
import '../models/ledger.dart';
import '../models/local_profile.dart';
import '../network/api_client.dart';
import '../network/token_store.dart';
import '../preferences/local_profile_store.dart';
import '../repositories/auth_repository.dart';
import '../repositories/ai_bookkeeping_repository.dart';
import '../repositories/invite_repository.dart';
import '../repositories/ledger_repository.dart';
import '../repositories/member_repository.dart';
import '../repositories/person_repository.dart';
import '../repositories/transaction_repository.dart';
import '../services/cloud_import_service.dart';
import '../services/ai_draft_queue.dart';
import '../services/conflict_coordinator.dart';
import '../services/conflict_snapshot_codec.dart';
import '../services/conflict_store.dart';
import '../services/profile_sync_service.dart';
import '../services/profile_projection_service.dart';
import '../services/sync_coordinator.dart';
import '../services/sync_identity_resolver.dart';
import '../services/sync_overview_service.dart';

/// Provides the global instance of DatabaseService.
/// This acts as our base Dependency Injection for the database layer.
/// Other providers will watch this to perform DB operations.
final databaseProvider = Provider<DatabaseService>((ref) {
  return DatabaseService(scope: ref.watch(activeLocalDataScopeProvider));
});

final tokenStoreProvider = Provider<TokenStore>((ref) {
  return TokenStore();
});

final localProfileStoreProvider = Provider<LocalProfileStore>((ref) {
  return LocalProfileStore(scope: ref.watch(activeLocalDataScopeProvider));
});

final localProfileProvider = FutureProvider<LocalProfile>((ref) {
  return ref.watch(localProfileStoreProvider).read();
});

class AuthSessionExpiredNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void markExpired() {
    state++;
  }
}

final authSessionExpiredProvider =
    NotifierProvider<AuthSessionExpiredNotifier, int>(
      AuthSessionExpiredNotifier.new,
    );

final syncIdentityResolverProvider = Provider<SyncIdentityResolver>((ref) {
  return SyncIdentityResolver(ref.watch(databaseProvider));
});

final profileProjectionServiceProvider = Provider<ProfileProjectionService>((
  ref,
) {
  return ProfileProjectionService(ref.watch(databaseProvider));
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    tokenStore: ref.watch(tokenStoreProvider),
    onUnauthorized: () {
      ref.read(authSessionExpiredProvider.notifier).markExpired();
    },
  );
});

final aiBookkeepingRepositoryProvider = Provider<AiBookkeepingRepository>((
  ref,
) {
  return AiBookkeepingRepository(ref.watch(apiClientProvider));
});

final aiDraftQueueProvider = Provider<AiDraftQueue>((ref) {
  final database = ref.watch(databaseProvider);
  return AiDraftQueue(
    scope: ref.watch(activeLocalDataScopeProvider),
    loadTransactions: (ledgerUuid) =>
        database.getTransactionsForLedger(ledgerUuid, includeDeleted: true),
  );
});

final aiCapabilityProvider = FutureProvider.family<AiCapability, String>((
  ref,
  ledgerUuid,
) {
  ref.watch(activeLocalDataScopeProvider);
  return ref.watch(aiBookkeepingRepositoryProvider).capability(ledgerUuid);
});

final aiPendingDraftsProvider =
    FutureProvider.family<List<AiDraftItem>, String>((ref, ledgerUuid) {
      return ref.watch(aiDraftQueueProvider).load(ledgerUuid);
    });

final conflictStoreProvider = Provider<ConflictStore>((ref) {
  return ConflictStore(scope: ref.watch(activeLocalDataScopeProvider));
});

final conflictSnapshotCodecProvider = Provider<ConflictSnapshotCodec>((ref) {
  return ConflictSnapshotCodec(
    database: ref.watch(databaseProvider),
    profileStore: ref.watch(localProfileStoreProvider),
    identityResolver: ref.watch(syncIdentityResolverProvider),
    profileProjection: ref.watch(profileProjectionServiceProvider),
  );
});

final conflictResolutionGatewayProvider = Provider<ConflictResolutionGateway>((
  ref,
) {
  return ApiConflictResolutionGateway(
    apiClient: ref.watch(apiClientProvider),
    codec: ref.watch(conflictSnapshotCodecProvider),
    identityResolver: ref.watch(syncIdentityResolverProvider),
  );
});

final conflictCoordinatorProvider = Provider<ConflictCoordinator>((ref) {
  return ConflictCoordinator(
    store: ref.watch(conflictStoreProvider),
    codec: ref.watch(conflictSnapshotCodecProvider),
    gateway: ref.watch(conflictResolutionGatewayProvider),
    tokenStore: ref.watch(tokenStoreProvider),
  );
});

final conflictStoreRevisionProvider = StreamProvider<int>((ref) {
  return ref.watch(conflictStoreProvider).watchChanges();
});

final authAccountUuidProvider = FutureProvider<String?>((ref) async {
  final token = await ref.watch(authTokenProvider.future);
  if (token == null || !token.isValid) return null;
  return ref.watch(tokenStoreProvider).readAccountUuid();
});

final activeLocalDataScopeProvider = Provider<LocalDataScope>((ref) {
  final accountUuid = ref.watch(authAccountUuidProvider).value;
  if (accountUuid == null || accountUuid.isEmpty) {
    return const LocalDataScope.guest();
  }
  return LocalDataScope.account(accountUuid);
});

final conflictRecordsProvider = FutureProvider<List<ConflictRecord>>((
  ref,
) async {
  ref.listen<AsyncValue<int>>(conflictStoreRevisionProvider, (previous, next) {
    if (previous?.hasValue == true &&
        next.hasValue &&
        previous?.value != next.value) {
      ref.invalidateSelf();
    }
  });
  final accountUuid = await ref.watch(authAccountUuidProvider.future);
  if (accountUuid == null || accountUuid.isEmpty) return const [];
  return ref.watch(conflictStoreProvider).readAll(accountUuid: accountUuid);
});

final conflictLedgerNamesProvider = FutureProvider<Map<String, String>>((
  ref,
) async {
  final ledgers = await ref
      .watch(databaseProvider)
      .getAllLedgers(includeDeleted: true);
  return {
    for (final ledger in ledgers) ledger.uuid: ledger.name,
    for (final ledger in ledgers) ledger.remoteSyncUuid: ledger.name,
  };
});

final conflictCountProvider = Provider<int>((ref) {
  return ref.watch(conflictRecordsProvider).value?.length ?? 0;
});

final ledgerConflictCountProvider = Provider.family<int, String>((
  ref,
  ledgerUuid,
) {
  final records = ref.watch(conflictRecordsProvider).value ?? const [];
  return records.where((record) => record.ledgerUuid == ledgerUuid).length;
});

final authTokenProvider = FutureProvider<AuthToken?>((ref) {
  return ref.watch(tokenStoreProvider).read();
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return RemoteAuthRepository(
    apiClient: ref.watch(apiClientProvider),
    tokenStore: ref.watch(tokenStoreProvider),
  );
});

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  final token = ref.watch(authTokenProvider).value;
  if (token != null && token.isValid) {
    return RemoteLedgerRepository(
      apiClient: ref.watch(apiClientProvider),
      database: ref.watch(databaseProvider),
      tokenStore: ref.watch(tokenStoreProvider),
      identityResolver: ref.watch(syncIdentityResolverProvider),
      conflictCoordinator: ref.watch(conflictCoordinatorProvider),
      conflictCodec: ref.watch(conflictSnapshotCodecProvider),
    );
  }
  return LocalLedgerRepository(ref.watch(databaseProvider));
});

final memberRepositoryProvider = Provider<MemberRepository>((ref) {
  return MemberRepository(ref.watch(apiClientProvider));
});

final ledgerMembersProvider =
    FutureProvider.family<List<LedgerMemberSummary>, String>((ref, ledgerUuid) {
      return ref.watch(memberRepositoryProvider).list(ledgerUuid);
    });

final inviteRepositoryProvider = Provider<InviteRepository>((ref) {
  return InviteRepository(
    ref.watch(apiClientProvider),
    database: ref.watch(databaseProvider),
    tokenStore: ref.watch(tokenStoreProvider),
  );
});

final personRepositoryProvider = Provider<PersonRepository>((ref) {
  final token = ref.watch(authTokenProvider).value;
  if (token != null && token.isValid) {
    return RemotePersonRepository(
      apiClient: ref.watch(apiClientProvider),
      ledgerRepository: ref.watch(ledgerRepositoryProvider),
      database: ref.watch(databaseProvider),
      identityResolver: ref.watch(syncIdentityResolverProvider),
      conflictCoordinator: ref.watch(conflictCoordinatorProvider),
      conflictCodec: ref.watch(conflictSnapshotCodecProvider),
    );
  }
  return LocalPersonRepository(ref.watch(databaseProvider));
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  final token = ref.watch(authTokenProvider).value;
  if (token != null && token.isValid) {
    return RemoteTransactionRepository(
      apiClient: ref.watch(apiClientProvider),
      database: ref.watch(databaseProvider),
      identityResolver: ref.watch(syncIdentityResolverProvider),
      conflictCoordinator: ref.watch(conflictCoordinatorProvider),
      conflictCodec: ref.watch(conflictSnapshotCodecProvider),
    );
  }
  return LocalTransactionRepository(ref.watch(databaseProvider));
});

final syncCoordinatorProvider = Provider<SyncCoordinator>((ref) {
  return SyncCoordinator(
    ledgerRepository: ref.watch(ledgerRepositoryProvider),
    personRepository: ref.watch(personRepositoryProvider),
    transactionRepository: ref.watch(transactionRepositoryProvider),
    database: ref.watch(databaseProvider),
    syncOverviewService: ref.watch(syncOverviewServiceProvider),
    conflictCoordinator: ref.watch(conflictCoordinatorProvider),
  );
});

final syncOverviewServiceProvider = Provider<SyncOverviewService>((ref) {
  return SyncOverviewService(
    ref.watch(databaseProvider),
    conflictStore: ref.watch(conflictStoreProvider),
    tokenStore: ref.watch(tokenStoreProvider),
  );
});

final syncOverviewProvider = FutureProvider<SyncOverview>((ref) {
  return ref.watch(syncOverviewServiceProvider).read();
});

final cloudImportServiceProvider = Provider<CloudImportService>((ref) {
  return CloudImportService(
    database: ref.watch(databaseProvider),
    syncCoordinator: ref.watch(syncCoordinatorProvider),
  );
});

final profileSyncServiceProvider = Provider<ProfileSyncService>((ref) {
  return ProfileSyncService(
    localProfileStore: ref.watch(localProfileStoreProvider),
    tokenStore: ref.watch(tokenStoreProvider),
    authRepository: ref.watch(authRepositoryProvider),
    database: ref.watch(databaseProvider),
    conflictCoordinator: ref.watch(conflictCoordinatorProvider),
    conflictCodec: ref.watch(conflictSnapshotCodecProvider),
    profileProjection: ref.watch(profileProjectionServiceProvider),
  );
});
