import 'package:supabase_flutter/supabase_flutter.dart';

/// A failure from the server, already worded for the person using the app.
class BackendException implements Exception {
  BackendException(this.message, {this.authExpired = false});
  final String message;

  /// The session is no longer valid and the person must sign in again.
  final bool authExpired;

  @override
  String toString() => message;
}

/// Everything HubStore needs from the server. The app uses [SupabaseBackend];
/// tests use an in-memory fake so the business rules can be tested without a network.
abstract class SchoolBackend {
  bool get configured;
  String? get userId;
  String? get userEmail;
  Map<String, dynamic> get userMetadata;

  /// Signs in. Throws [BackendException].
  Future<void> signIn(String email, String password);

  /// Creates an account. Returns true when a session started straight away
  /// (false when the email must be confirmed first).
  Future<bool> signUp(String email, String password, {Map<String, dynamic>? data});
  Future<void> signOut();
  Future<void> sendRecoveryCode(String email);
  Future<void> verifyRecoveryCode(String email, String code);
  Future<void> updatePassword(String newPassword);

  Future<List<Map<String, dynamic>>> select(
    String table, {
    String columns = '*',
    Map<String, Object>? eq,
    Map<String, Object>? gte,
    String? orderBy,
    bool descending = false,
    int? limit,
  });
  Future<List<Map<String, dynamic>>> insert(String table, List<Map<String, dynamic>> rows);
  Future<void> upsert(String table, List<Map<String, dynamic>> rows, {String? onConflict});
  Future<void> update(String table, Map<String, dynamic> values, {required Map<String, Object> eq});
  Future<void> delete(String table, {required Map<String, Object> eq});
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]);

  /// Calls the `admin-users` Edge Function (create / reset / delete logins).
  Future<Map<String, dynamic>> adminUsers(Map<String, dynamic> body);
}

class SupabaseBackend implements SchoolBackend {
  static const url = https://birrucfuyjqeqhelwtao.supabase.co
  static const anonKey = sb_publishable_wkHzvZEhm_Tqr6kxg8BUOA_EBw80aTz

  @override
  bool get configured => url.isNotEmpty && anonKey.isNotEmpty;

  /// Call once from main() before runApp.
  static Future<void> init() async {
    if (url.isEmpty || anonKey.isEmpty) return;
    await Supabase.initialize(url: url, anonKey: anonKey);
  }

  SupabaseClient get _c => Supabase.instance.client;

  @override
  String? get userId => _c.auth.currentUser?.id;

  @override
  String? get userEmail => _c.auth.currentUser?.email;

  @override
  Map<String, dynamic> get userMetadata => _c.auth.currentUser?.userMetadata ?? <String, dynamic>{};

  static const _pageSize = 1000;

  BackendException _map(Object e) {
    if (e is BackendException) return e;
    if (e is AuthException) {
      final m = e.message;
      final low = m.toLowerCase();
      if (low.contains('invalid login') || low.contains('invalid credentials')) {
        return BackendException('Wrong email or password.');
      }
      if (low.contains('email not confirmed')) return BackendException('Confirm your email first, then sign in.');
      if (low.contains('already registered') || low.contains('already been registered')) {
        return BackendException('That email is already registered. Sign in instead.');
      }
      if (low.contains('expired') || (low.contains('invalid') && low.contains('token'))) {
        return BackendException('That code is wrong or has expired.');
      }
      if (low.contains('rate limit')) return BackendException('Too many attempts. Wait a few minutes and try again.');
      if (low.contains('password')) return BackendException(m);
      return BackendException(m.isEmpty ? 'Authentication failed.' : m);
    }
    if (e is PostgrestException) {
      final m = e.message;
      final low = m.toLowerCase();
      if (low.contains('jwt')) return BackendException('Your session has expired. Sign in again.', authExpired: true);
      if (low.contains('row-level security') || low.contains('permission denied')) {
        return BackendException('You do not have permission to do that.');
      }
      if (low.contains('duplicate key')) return BackendException('That record already exists.');
      if (low.contains('violates foreign key')) return BackendException('That record is linked to other data.');
      return BackendException(m.isEmpty ? 'The server rejected the request.' : m);
    }
    if (e is FunctionException) {
      final d = e.details;
      if (e.status == 401) return BackendException('Your session has expired. Sign in again.', authExpired: true);
      if (d is Map && d['error'] is String) return BackendException(d['error'] as String);
      if (e.status == 404) {
        return BackendException('The admin-users function is not deployed on the server yet.');
      }
      return BackendException('The server could not complete that.');
    }
    return BackendException('Could not reach the server. Check the connection and try again.');
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } catch (e) {
      throw _map(e);
    }
  }

  @override
  Future<void> signIn(String email, String password) => _guard(() async {
        await _c.auth.signInWithPassword(email: email.trim(), password: password);
      });

  @override
  Future<bool> signUp(String email, String password, {Map<String, dynamic>? data}) => _guard(() async {
        final r = await _c.auth.signUp(email: email.trim(), password: password, data: data);
        return r.session != null;
      });

  @override
  Future<void> signOut() => _guard(() async {
        await _c.auth.signOut();
      });

  @override
  Future<void> sendRecoveryCode(String email) => _guard(() async {
        await _c.auth.resetPasswordForEmail(email.trim());
      });

  @override
  Future<void> verifyRecoveryCode(String email, String code) => _guard(() async {
        await _c.auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.recovery);
      });

  @override
  Future<void> updatePassword(String newPassword) => _guard(() async {
        await _c.auth.updateUser(UserAttributes(password: newPassword));
      });

  @override
  Future<List<Map<String, dynamic>>> select(
    String table, {
    String columns = '*',
    Map<String, Object>? eq,
    Map<String, Object>? gte,
    String? orderBy,
    bool descending = false,
    int? limit,
  }) =>
      _guard(() async {
        final out = <Map<String, dynamic>>[];
        var from = 0;
        while (true) {
          var q = _c.from(table).select(columns);
          eq?.forEach((k, v) => q = q.eq(k, v));
          gte?.forEach((k, v) => q = q.gte(k, v));
          final want = limit == null ? _pageSize : (limit - out.length).clamp(0, _pageSize);
          if (want == 0) break;
          final cols = (orderBy ?? 'id').split(',');
          var t = q.order(cols.first, ascending: !descending);
          for (final c in cols.skip(1)) {
            t = t.order(c, ascending: !descending);
          }
          final page = await t.range(from, from + want - 1);
          out.addAll(List<Map<String, dynamic>>.from(page));
          if (page.length < want || (limit != null && out.length >= limit)) break;
          from += want;
        }
        return out;
      });

  @override
  Future<List<Map<String, dynamic>>> insert(String table, List<Map<String, dynamic>> rows) => _guard(() async {
        if (rows.isEmpty) return <Map<String, dynamic>>[];
        final r = await _c.from(table).insert(rows).select();
        return List<Map<String, dynamic>>.from(r);
      });

  @override
  Future<void> upsert(String table, List<Map<String, dynamic>> rows, {String? onConflict}) => _guard(() async {
        if (rows.isEmpty) return;
        await _c.from(table).upsert(rows, onConflict: onConflict);
      });

  @override
  Future<void> update(String table, Map<String, dynamic> values, {required Map<String, Object> eq}) => _guard(() async {
        var q = _c.from(table).update(values);
        eq.forEach((k, v) => q = q.eq(k, v));
        await q;
      });

  @override
  Future<void> delete(String table, {required Map<String, Object> eq}) => _guard(() async {
        var q = _c.from(table).delete();
        eq.forEach((k, v) => q = q.eq(k, v));
        await q;
      });

  @override
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) => _guard(() => _c.rpc(fn, params: params));

  @override
  Future<Map<String, dynamic>> adminUsers(Map<String, dynamic> body) => _guard(() async {
        final r = await _c.functions.invoke('admin-users', body: body);
        final d = r.data;
        if (d is Map && d['error'] is String) throw BackendException(d['error'] as String);
        if (d is Map) return Map<String, dynamic>.from(d);
        return <String, dynamic>{};
      });
}
