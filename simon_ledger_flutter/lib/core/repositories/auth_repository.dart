import '../models/account_deletion.dart';
import '../network/api_client.dart';
import '../network/token_store.dart';

class AuthUser {
  const AuthUser({
    required this.uuid,
    required this.nickname,
    this.email,
    this.phone,
    this.avatar,
    this.status,
    this.version = 1,
  });

  final String uuid;
  final String nickname;
  final String? email;
  final String? phone;
  final String? avatar;
  final int? status;
  final int version;

  factory AuthUser.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return AuthUser(
      uuid: map['uuid'].toString(),
      nickname: map['nickname'].toString(),
      email: map['email']?.toString(),
      phone: map['phone']?.toString(),
      avatar: map['avatar']?.toString(),
      status: (map['status'] as num?)?.toInt(),
      version: (map['version'] as num?)?.toInt() ?? 1,
    );
  }
}

class AuthLoginResult {
  const AuthLoginResult({required this.token, required this.user});

  final AuthToken token;
  final AuthUser user;

  factory AuthLoginResult.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return AuthLoginResult(
      token: AuthToken(
        name: map['tokenName'].toString(),
        value: map['tokenValue'].toString(),
      ),
      user: AuthUser.fromJson(map['user']),
    );
  }
}

abstract class AuthRepository {
  Future<AuthUser> register({
    String? email,
    String? phone,
    required String password,
    required String nickname,
    String? avatar,
  });

  Future<AuthLoginResult> login({
    required String account,
    required String password,
  });

  Future<void> logout();

  Future<AuthUser> me();

  Future<AuthUser> updateProfile({
    required String nickname,
    String? avatar,
    required int version,
  });

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  });

  Future<AccountDeletionPreview> accountDeletionPreview();

  Future<void> deleteAccount({
    required String fingerprint,
    required String confirmUuid,
    required List<AccountDeletionSuccessor> successors,
    required String password,
  });
}

class AccountDeletionSuccessor {
  const AccountDeletionSuccessor({
    required this.ledgerUuid,
    required this.userUuid,
  });

  final String ledgerUuid;
  final String userUuid;

  Map<String, dynamic> toJson() => {
    'ledgerUuid': ledgerUuid,
    'userUuid': userUuid,
  };
}

class RemoteAuthRepository implements AuthRepository {
  const RemoteAuthRepository({
    required ApiClient apiClient,
    required TokenStore tokenStore,
  }) : _apiClient = apiClient,
       _tokenStore = tokenStore;

  final ApiClient _apiClient;
  final TokenStore _tokenStore;

  @override
  Future<AuthUser> register({
    String? email,
    String? phone,
    required String password,
    required String nickname,
    String? avatar,
  }) {
    return _apiClient.post<AuthUser>(
      '/api/auth/register',
      data: {
        'email': email,
        'phone': phone,
        'password': password,
        'nickname': nickname,
        'avatar': avatar,
      },
      fromJson: AuthUser.fromJson,
    );
  }

  @override
  Future<AuthLoginResult> login({
    required String account,
    required String password,
  }) async {
    final result = await _apiClient.post<AuthLoginResult>(
      '/api/auth/login',
      data: {'account': account, 'password': password},
      fromJson: AuthLoginResult.fromJson,
    );
    await _tokenStore.save(result.token);
    await _tokenStore.saveAccountUuid(result.user.uuid);
    return result;
  }

  @override
  Future<void> logout() async {
    await _apiClient.post<Object?>(
      '/api/auth/logout',
      fromJson: (json) => json,
    );
    await _tokenStore.clear();
  }

  @override
  Future<AuthUser> me() async {
    final user = await _apiClient.get<AuthUser>(
      '/api/auth/me',
      fromJson: AuthUser.fromJson,
    );
    await _tokenStore.saveAccountUuid(user.uuid);
    return user;
  }

  @override
  Future<AuthUser> updateProfile({
    required String nickname,
    String? avatar,
    required int version,
  }) {
    return _apiClient.put<AuthUser>(
      '/api/auth/me',
      data: {'nickname': nickname, 'avatar': avatar, 'version': version},
      fromJson: AuthUser.fromJson,
    );
  }

  @override
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _apiClient.put<void>(
      '/api/auth/password',
      data: {'oldPassword': oldPassword, 'newPassword': newPassword},
      fromJson: (_) {},
    );
  }

  @override
  Future<AccountDeletionPreview> accountDeletionPreview() {
    return _apiClient.get<AccountDeletionPreview>(
      '/api/auth/me/deletion-preview',
      fromJson: AccountDeletionPreview.fromJson,
    );
  }

  @override
  Future<void> deleteAccount({
    required String fingerprint,
    required String confirmUuid,
    required List<AccountDeletionSuccessor> successors,
    required String password,
  }) async {
    await _apiClient.deleteVoid(
      '/api/auth/me',
      data: {
        'fingerprint': fingerprint,
        'confirmUuid': confirmUuid,
        'successors': successors.map((item) => item.toJson()).toList(),
        'password': password,
      },
    );
    await _tokenStore.clear();
  }
}
