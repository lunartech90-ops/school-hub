import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'grading.dart';
import 'models.dart';

typedef Created = ({String? error, String? tempPassword});

enum SessionState { booting, signedOut, needsSchool, ready }

DateTime _day(Object? v) => DateTime.parse(v as String);
DateTime _stamp(Object? v) => DateTime.parse(v as String).toLocal();

/// Single source of truth for the app.
///
/// Records live in the Supabase database. This class keeps a copy in memory so
/// the screens stay fast, writes every change to the server first, and reloads
/// from the server on a timer and when the app returns to the foreground.
/// What each person can read or change is decided by the database (Row Level
/// Security), never by this class: the checks here only keep the screens tidy.
class HubStore extends ChangeNotifier {
  HubStore(this._prefs, this._backend) {
    themeMode = ThemeMode.values.firstWhere((m) => m.name == _prefs.getString(_themeKey), orElse: () => ThemeMode.system);
  }

  final SharedPreferences _prefs;
  final SchoolBackend _backend;
  static const _themeKey = 'schoolhub_theme';
  final _rng = Random.secure();

  SessionState state = SessionState.booting;
  bool get configured => _backend.configured;

  String school = '';
  String? schoolId;
  ThemeMode themeMode = ThemeMode.system;

  final List<Student> students = [];
  final List<Teacher> teachers = [];
  final List<Notice> notices = [];
  final List<Exam> exams = [];
  final List<Slot> slots = [];
  final List<CalEvent> events = [];
  final List<Account> accounts = [];

  /// '2026-11-29|studentId' -> present? (the last 400 days are loaded)
  final Map<String, bool> attendance = {};

  /// 'examId|studentId|subject' -> raw score (out of the scheme's maximum)
  final Map<String, double> marks = {};

  final List<GradingScheme> schemes = defaultSchemes();
  final Map<String, String> levelScheme = {'primary': primaryDefaultId, 'secondary': secondaryDefaultId};
  final Map<String, List<String>> levelSubjects = {
    for (final e in kDefaultSubjects.entries) e.key: List<String>.of(e.value),
  };

  Account? current;

  /// Learners who have graduated or left.
  final List<Student> alumni = [];
  final List<LogEntry> logs = [];
  final List<Notif> notifs = [];
  final List<TermInfo> terms = [];
  String currentTermId = '';

  /// Which exams count in results: '' = current term, 'all', or a term id. Not saved.
  String viewTerm = '';

  String privacyContact = '';
  List<PromoMove> lastPromotion = [];
  DateTime? lastPromotionAt;
  DateTime? lastSyncedAt;

  /// A message the screen should show once (for example a failed save).
  String? errorMessage;
  String? takeError() {
    final e = errorMessage;
    errorMessage = null;
    return e;
  }

  bool _loading = false;
  bool _gradingStored = false;
  Timer? _timer;
  final Map<String, Uint8List?> _photos = {};

  bool get isReady => state == SessionState.ready && current != null;

  // ------------------------------------------------------------ session

  /// Call once at start-up. Restores a saved session if there is one.
  Future<void> init() async {
    studentPhotoLoader = photoBytes;
    if (!_backend.configured || _backend.userId == null) {
      state = SessionState.signedOut;
      notifyListeners();
      return;
    }
    await _bootstrap();
  }

  Future<String?> _bootstrap() async {
    try {
      await _loadAll();
      if (current == null) {
        final meta = _backend.userMetadata;
        final sn = (meta['school_name'] ?? '').toString().trim();
        final an = (meta['admin_name'] ?? '').toString().trim();
        if (sn.isNotEmpty && an.isNotEmpty) {
          await _backend.rpc('create_school', {'school_name': sn, 'admin_name': an});
          await _loadAll();
        }
      }
      state = current == null ? SessionState.needsSchool : SessionState.ready;
      if (current != null) {
        await _seedDefaults();
        _startTimer();
      }
      notifyListeners();
      return null;
    } on BackendException catch (e) {
      state = SessionState.signedOut;
      _clearMemory();
      try {
        await _backend.signOut();
      } catch (_) {}
      notifyListeners();
      return e.message;
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 90), (_) => refresh());
  }

  /// Reloads everything from the server. Safe to call at any time.
  Future<void> refresh() async {
    if (!isReady || _loading) return;
    try {
      await _loadAll();
      if (current == null) {
        await _expire('Your account is no longer part of a school.');
        return;
      }
      notifyListeners();
    } on BackendException catch (e) {
      if (e.authExpired) await _expire(e.message);
    } catch (_) {}
  }

  Future<void> _expire(String message) async {
    _timer?.cancel();
    _clearMemory();
    state = SessionState.signedOut;
    errorMessage = message;
    try {
      await _backend.signOut();
    } catch (_) {}
    notifyListeners();
  }

  void _clearMemory() {
    school = '';
    schoolId = null;
    students.clear();
    teachers.clear();
    notices.clear();
    exams.clear();
    slots.clear();
    events.clear();
    accounts.clear();
    attendance.clear();
    marks.clear();
    alumni.clear();
    logs.clear();
    notifs.clear();
    terms.clear();
    currentTermId = '';
    viewTerm = '';
    privacyContact = '';
    lastPromotion = [];
    lastPromotionAt = null;
    _photos.clear();
    _gradingStored = false;
    schemes
      ..clear()
      ..addAll(defaultSchemes());
    levelScheme
      ..clear()
      ..addAll({'primary': primaryDefaultId, 'secondary': secondaryDefaultId});
    levelSubjects
      ..clear()
      ..addAll({for (final e in kDefaultSubjects.entries) e.key: List<String>.of(e.value)});
    current = null;
  }

  Future<void> _loadAll() async {
    if (_loading) return;
    _loading = true;
    try {
      final uid = _backend.userId;
      if (uid == null) throw BackendException('Please sign in.', authExpired: true);
      final prof = await _backend.select('profiles', eq: {'id': uid});
      if (prof.isEmpty) {
        _clearMemory();
        return;
      }
      final sid = prof.first['school_id'] as String;
      final role = Role.values.firstWhere((r) => r.name == prof.first['role']);
      final cutoff = dateKey(DateTime.now().subtract(const Duration(days: 400)));
      const none = <Map<String, dynamic>>[];
      final r = await Future.wait<List<Map<String, dynamic>>>([
        _backend.select('schools', eq: {'id': sid}), // 0
        _backend.select('grading_config', eq: {'school_id': sid}, orderBy: 'school_id'), // 1
        _backend.select('terms', orderBy: 'starts_on,id'), // 2
        _backend.select('students'), // 3
        _backend.select('teachers'), // 4
        _backend.select('notices', orderBy: 'created_at', descending: true), // 5
        _backend.select('events', orderBy: 'event_date,id'), // 6
        _backend.select('slots'), // 7
        _backend.select('exams', orderBy: 'held_on,id'), // 8
        _backend.select('scores', orderBy: 'exam_id,student_id,subject'), // 9
        _backend.select('attendance', gte: {'day': cutoff}, orderBy: 'student_id,day'), // 10
        _backend.select('parent_students', orderBy: 'parent_id,student_id'), // 11
        _backend.select('profiles'), // 12
        _backend.select('notifications', eq: {'user_id': uid}, orderBy: 'created_at', descending: true, limit: 200), // 13
        role.isAdminLike ? _backend.select('activity_log', orderBy: 'id', descending: true, limit: 400) : Future.value(none), // 14
        _backend.select('student_photos', columns: 'student_id', orderBy: 'student_id'), // 15
      ]);

      final sch = r[0].isEmpty ? null : r[0].first;
      if (sch == null) {
        _clearMemory();
        return;
      }
      final keepView = viewTerm;
      schoolId = sid;
      school = sch['name'] as String;
      privacyContact = (sch['privacy_contact'] ?? '') as String;
      currentTermId = (sch['current_term_id'] ?? '') as String;
      lastPromotion = ((sch['last_promotion'] ?? const []) as List).map((e) => PromoMove.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      lastPromotionAt = sch['last_promotion_at'] == null ? null : _stamp(sch['last_promotion_at']);

      schemes
        ..clear()
        ..addAll(defaultSchemes());
      levelScheme
        ..clear()
        ..addAll({'primary': primaryDefaultId, 'secondary': secondaryDefaultId});
      levelSubjects
        ..clear()
        ..addAll({for (final e in kDefaultSubjects.entries) e.key: List<String>.of(e.value)});
      _gradingStored = r[1].isNotEmpty;
      if (_gradingStored) {
        final cfg = Map<String, dynamic>.from(r[1].first['config'] as Map);
        final loaded = ((cfg['schemes'] ?? const []) as List).map((e) => GradingScheme.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        if (loaded.isNotEmpty) {
          schemes
            ..clear()
            ..addAll(loaded);
        }
        final ls = cfg['levelScheme'];
        if (ls is Map) levelScheme.addAll(ls.map((k, v) => MapEntry(k as String, v as String)));
        final lsub = cfg['levelSubjects'];
        if (lsub is Map) lsub.forEach((k, v) => levelSubjects[k as String] = List<String>.from(v as List));
      }

      terms
        ..clear()
        ..addAll(r[2].map((x) => TermInfo(
              id: x['id'] as String,
              year: (x['year'] as num).toInt(),
              number: (x['number'] as num).toInt(),
              start: _day(x['starts_on']),
              end: _day(x['ends_on']),
            )));
      _sortTerms();

      final photoIds = r[15].map((x) => x['student_id'] as String).toSet();
      students.clear();
      alumni.clear();
      for (final x in r[3]) {
        final s = Student.fromRow(x)..hasPhoto = photoIds.contains(x['id']);
        (x['status'] == 'alumni' ? alumni : students).add(s);
      }
      teachers
        ..clear()
        ..addAll(r[4].map(Teacher.fromRow));
      notices
        ..clear()
        ..addAll(r[5].map((x) => Notice(
              id: x['id'] as String,
              title: x['title'] as String,
              body: (x['body'] ?? '') as String,
              author: (x['author'] ?? '') as String,
              date: _stamp(x['created_at']),
            )));
      events
        ..clear()
        ..addAll(r[6].map((x) => CalEvent(id: x['id'] as String, title: x['title'] as String, date: _day(x['event_date']))));
      slots
        ..clear()
        ..addAll(r[7].map((x) => Slot(
              id: x['id'] as String,
              className: x['class_name'] as String,
              day: x['day'] as String,
              start: x['start_time'] as String,
              end: x['end_time'] as String,
              subject: x['subject'] as String,
              teacher: (x['teacher'] ?? '') as String,
            )));
      exams
        ..clear()
        ..addAll(r[8].map((x) => Exam(
              id: x['id'] as String,
              name: x['name'] as String,
              date: _day(x['held_on']),
              weight: (x['weight'] as num).toDouble(),
              termId: (x['term_id'] ?? '') as String,
            )));
      marks
        ..clear()
        ..addEntries(r[9].map((x) => MapEntry('${x['exam_id']}|${x['student_id']}|${x['subject']}', (x['score'] as num).toDouble())));
      attendance
        ..clear()
        ..addEntries(r[10].map((x) => MapEntry('${x['day']}|${x['student_id']}', x['present'] as bool)));

      final links = <String, List<String>>{};
      for (final x in r[11]) {
        links.putIfAbsent(x['parent_id'] as String, () => []).add(x['student_id'] as String);
      }
      accounts
        ..clear()
        ..addAll(r[12].map((x) {
          final a = Account.fromRow(x);
          a.studentIds = links[a.id] ?? <String>[];
          return a;
        }));
      current = null;
      for (final a in accounts) {
        if (a.id == uid) current = a;
      }
      notifs
        ..clear()
        ..addAll(r[13].map((x) => Notif(
              id: x['id'] as String,
              accountId: x['user_id'] as String,
              at: _stamp(x['created_at']),
              title: (x['title'] ?? '') as String,
              body: (x['body'] ?? '') as String,
              kind: (x['kind'] ?? 'info') as String,
              read: (x['read'] ?? false) as bool,
            )));
      logs
        ..clear()
        ..addAll(r[14].map((x) => LogEntry(
              id: '${x['id']}',
              at: _stamp(x['at']),
              who: (x['who'] ?? '') as String,
              role: (x['role'] ?? '') as String,
              kind: (x['kind'] ?? 'academic') as String,
              action: (x['action'] ?? '') as String,
              detail: (x['detail'] ?? '') as String,
            )));
      viewTerm = keepView;
      lastSyncedAt = DateTime.now();
    } finally {
      _loading = false;
    }
  }

  /// First sign-in of a new school: store the default terms and grading scheme.
  Future<void> _seedDefaults() async {
    final me = current;
    if (me == null) return;
    if (!me.role.isAdminLike) {
      if (termById(currentTermId) == null) _pickCurrentTerm();
      return;
    }
    try {
      if (terms.isEmpty) {
        final t = _defaultTermsFor(DateTime.now().year);
        await _backend.insert('terms', [for (final x in t) _termRow(x)]);
        terms.addAll(t);
        _sortTerms();
      }
      if (termById(currentTermId) == null && terms.isNotEmpty) {
        _pickCurrentTerm();
        if (currentTermId.isNotEmpty) await _backend.rpc('set_current_term', {'term': currentTermId});
      }
      if (!_gradingStored) await _saveGradingRaw();
    } catch (_) {
      // Not fatal: the next sign-in tries again.
    }
  }

  /// Exports what this person can see (no passwords are ever held by the app).
  Map<String, dynamic> snapshot() => {
        'school': school,
        'students': students.map((e) => e.toJson()).toList(),
        'alumni': alumni.map((e) => e.toJson()).toList(),
        'teachers': teachers.map((e) => e.toJson()).toList(),
        'notices': notices.map((e) => e.toJson()).toList(),
        'exams': exams.map((e) => e.toJson()).toList(),
        'slots': slots.map((e) => e.toJson()).toList(),
        'events': events.map((e) => e.toJson()).toList(),
        'terms': terms.map((e) => e.toJson()).toList(),
        'currentTermId': currentTermId,
        'attendance': attendance,
        'marks': marks,
        'schemes': schemes.map((e) => e.toJson()).toList(),
        'levelScheme': levelScheme,
        'levelSubjects': levelSubjects,
      };

  /// A full export file for the administrator. Real backups are handled by the database host.
  String exportBackupJson() => jsonEncode({
        'app': 'SchoolHub',
        'format': 4,
        'createdAt': DateTime.now().toIso8601String(),
        'data': snapshot(),
      });

  /// A random version-4 UUID (the id format the database uses).
  String newId() {
    final b = List<int>.generate(16, (_) => _rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  // ---------------------------------------------------------------- writes

  Future<String?> _write(Future<void> Function() op, {bool quiet = false}) async {
    try {
      await op();
      return null;
    } on BackendException catch (e) {
      if (e.authExpired) {
        unawaited(_expire(e.message));
      } else {
        if (!quiet) {
          errorMessage = e.message;
          notifyListeners();
        }
        unawaited(refresh());
      }
      return e.message;
    } catch (_) {
      const m = 'Something went wrong. Please try again.';
      if (!quiet) {
        errorMessage = m;
        notifyListeners();
      }
      unawaited(refresh());
      return m;
    }
  }

  String get _sid => schoolId ?? '';

  // ------------------------------------------------------------------- auth

  /// Creates a new school and its administrator login.
  Future<({String? error, String? info})> registerSchool({
    required String schoolName,
    required String adminName,
    required String email,
    required String password,
  }) async {
    if (schoolName.trim().isEmpty) return (error: 'Enter your school name.', info: null);
    if (adminName.trim().isEmpty) return (error: 'Enter the administrator name.', info: null);
    if (!isValidEmail(email)) return (error: 'Enter a valid email address.', info: null);
    if (password.length < 8) return (error: 'Password must be at least 8 characters.', info: null);
    try {
      final signedIn = await _backend.signUp(email, password, data: {'school_name': schoolName.trim(), 'admin_name': adminName.trim()});
      if (!signedIn) {
        return (error: null, info: 'Account created. Open the confirmation email we sent, then sign in to finish setting up ${schoolName.trim()}.');
      }
      final err = await _bootstrap();
      return (error: err, info: null);
    } on BackendException catch (e) {
      return (error: e.message, info: null);
    }
  }

  /// For a signed-in person whose account is not linked to a school yet.
  Future<String?> createSchoolForCurrentUser(String schoolName, String adminName) async {
    if (schoolName.trim().isEmpty) return 'Enter your school name.';
    if (adminName.trim().isEmpty) return 'Enter the administrator name.';
    try {
      await _backend.rpc('create_school', {'school_name': schoolName.trim(), 'admin_name': adminName.trim()});
      return await _bootstrap();
    } on BackendException catch (e) {
      return e.message;
    }
  }

  Future<String?> login(String email, String password) async {
    if (!isValidEmail(email)) return 'Enter a valid email address.';
    if (password.isEmpty) return 'Enter your password.';
    try {
      await _backend.signIn(email, password);
    } on BackendException catch (e) {
      return e.message;
    }
    final err = await _bootstrap();
    if (err == null && current != null) _log('security', 'Signed in');
    return err;
  }

  Future<void> logout() async {
    _timer?.cancel();
    try {
      await _backend.signOut();
    } catch (_) {}
    _clearMemory();
    state = SessionState.signedOut;
    notifyListeners();
  }

  Future<String?> changePassword(String oldPw, String newPw) async {
    final a = current;
    if (a == null) return 'Not signed in.';
    if (newPw.length < 8) return 'New password must be at least 8 characters.';
    if (newPw == oldPw) return 'Choose a password that is different from the current one.';
    try {
      await _backend.signIn(a.email, oldPw);
    } on BackendException {
      return 'Current password is wrong.';
    }
    final err = await _write(() async {
      await _backend.updatePassword(newPw);
      await _backend.rpc('clear_must_change_password');
    }, quiet: true);
    if (err != null) return err;
    a.mustChangePassword = false;
    _log('security', 'Password changed');
    notifyListeners();
    return null;
  }

  /// First sign-in with a temporary password: the person must choose their own.
  Future<String?> setNewPassword(String newPw) async {
    final a = current;
    if (a == null) return 'Not signed in.';
    if (newPw.length < 8) return 'Password must be at least 8 characters.';
    final err = await _write(() async {
      await _backend.updatePassword(newPw);
      await _backend.rpc('clear_must_change_password');
    }, quiet: true);
    if (err != null) return err;
    a.mustChangePassword = false;
    _log('security', 'Password set after first sign-in');
    notifyListeners();
    return null;
  }

  Future<String?> sendResetCode(String email) async {
    if (!isValidEmail(email)) return 'Enter a valid email address.';
    try {
      await _backend.sendRecoveryCode(email);
      return null;
    } on BackendException catch (e) {
      return e.message;
    }
  }

  /// Verifies the emailed code and sets a new password. The person signs in afterwards.
  Future<String?> resetWithCode(String email, String code, String newPw) async {
    if (!isValidEmail(email)) return 'Enter a valid email address.';
    if (code.trim().isEmpty) return 'Enter the code from the email.';
    if (newPw.length < 8) return 'New password must be at least 8 characters.';
    try {
      await _backend.verifyRecoveryCode(email, code);
      await _backend.updatePassword(newPw);
      await _backend.signOut();
      return null;
    } on BackendException catch (e) {
      try {
        await _backend.signOut();
      } catch (_) {}
      return e.message;
    }
  }

  Account? accountForTeacher(String teacherId) {
    for (final a in accounts) {
      if (a.teacherId == teacherId) return a;
    }
    return null;
  }

  Account? accountForEmail(String email) {
    final e = email.trim().toLowerCase();
    for (final a in accounts) {
      if (a.email == e) return a;
    }
    return null;
  }

  /// Issues a new temporary password (shown once). Returns null if it failed.
  Future<String?> resetPassword(Account a) async {
    String? pw;
    final err = await _write(() async {
      final r = await _backend.adminUsers({'action': 'reset_password', 'userId': a.id});
      pw = r['tempPassword'] as String?;
    });
    if (err != null || pw == null) return null;
    _log('security', 'Login reset', a.name);
    return pw;
  }

  // --------------------------------------------------------------- settings

  Future<String?> updateSchool(String name) async {
    if (name.trim().isEmpty) return 'School name cannot be empty.';
    if (current?.role != Role.admin) return 'Only the administrator can change this.';
    final err = await _write(() => _backend.update('schools', {'name': name.trim()}, eq: {'id': _sid}), quiet: true);
    if (err != null) return err;
    school = name.trim();
    _log('data', 'School name changed', name.trim());
    notifyListeners();
    return null;
  }

  Future<String?> updateAdminName(String name) async {
    if (name.trim().isEmpty) return 'Name cannot be empty.';
    final err = await _write(() async {
      await _backend.rpc('set_my_name', {'new_name': name.trim()});
    }, quiet: true);
    if (err != null) return err;
    current?.name = name.trim();
    notifyListeners();
    return null;
  }

  Future<void> setThemeMode(ThemeMode m) async {
    themeMode = m;
    await _prefs.setString(_themeKey, m.name);
    notifyListeners();
  }

  /// Permanently deletes the school, every record and every login in it.
  Future<String?> deleteSchool() async {
    if (current?.role != Role.admin) return 'Only the administrator can delete the school.';
    final err = await _write(() async {
      await _backend.adminUsers({'action': 'delete_school'});
    }, quiet: true);
    if (err != null) return err;
    _timer?.cancel();
    try {
      await _backend.signOut();
    } catch (_) {}
    _clearMemory();
    state = SessionState.signedOut;
    notifyListeners();
    return null;
  }

  // --------------------------------------------------------------- students

  Student? studentById(String id) {
    for (final s in students) {
      if (s.id == id) return s;
    }
    return null;
  }

  List<Student> studentsOfClass(String className) => students.where((s) => s.className == className).toList();

  /// Students the signed-in user is allowed to see (the server enforces the same rule).
  List<Student> get visibleStudents {
    final a = current;
    if (a == null) return const [];
    switch (a.role) {
      case Role.admin:
      case Role.deputy:
      case Role.registrar:
        return List.of(students);
      case Role.teacher:
        final t = teacherOf(a);
        return t == null ? const [] : studentsOfClass(t.className);
      case Role.parent:
        return students.where((s) => a.studentIds.contains(s.id)).toList();
    }
  }

  Teacher? teacherOf(Account a) {
    for (final t in teachers) {
      if (t.id == a.teacherId) return t;
    }
    return null;
  }

  Future<Uint8List?> photoBytes(Student s) async {
    if (!s.hasPhoto || !s.photoConsent) return null;
    if (_photos.containsKey(s.id)) return _photos[s.id];
    try {
      final rows = await _backend.select('student_photos', eq: {'student_id': s.id}, orderBy: 'student_id');
      final bytes = rows.isEmpty ? null : base64Decode(rows.first['data'] as String);
      _photos[s.id] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _storePhoto(Student s, Uint8List? bytes, bool remove) async {
    if (bytes != null) {
      await _backend.upsert('student_photos', [
        {'student_id': s.id, 'school_id': _sid, 'data': base64Encode(bytes)},
      ], onConflict: 'student_id');
      s.hasPhoto = true;
      _photos[s.id] = bytes;
    } else if (remove && s.hasPhoto) {
      await _backend.delete('student_photos', eq: {'student_id': s.id});
      s.hasPhoto = false;
      _photos.remove(s.id);
    }
  }

  /// Adds a student. If the parent email is given a parent login is created
  /// (or the student is linked to the existing parent login) and the temporary
  /// password is returned so it can be handed over.
  Future<Created> addStudent(Student s, {Uint8List? photo}) async {
    final email = s.parentEmail.trim().toLowerCase();
    if (s.name.trim().isEmpty) return (error: 'Enter the student name.', tempPassword: null);
    if (email.isNotEmpty) {
      if (!isValidEmail(email)) return (error: 'Parent email is not valid.', tempPassword: null);
      final existing = accountForEmail(email);
      if (existing != null && existing.role != Role.parent) {
        return (error: 'That email already belongs to a staff account.', tempPassword: null);
      }
    }
    if (photo != null && !s.photoConsent) return (error: 'Confirm the parent or guardian agreed to the photo.', tempPassword: null);
    s.parentEmail = email;
    final err = await _write(() async {
      final rows = await _backend.insert('students', [s.toRow(_sid)]);
      if (rows.isNotEmpty) s.admission = (rows.first['admission_no'] ?? '') as String;
      await _storePhoto(s, photo, false);
    }, quiet: true);
    if (err != null) return (error: err, tempPassword: null);
    students.add(s);
    _log('people', 'Student added', '${s.name} · ${s.className}');
    notifyListeners();
    if (email.isEmpty) return (error: null, tempPassword: null);
    final link = await linkParent(s, email);
    if (link.error != null) {
      return (error: 'The student was saved, but the parent login failed: ${link.error} Close this form and use Edit to try again.', tempPassword: null);
    }
    return link;
  }

  /// Links a student to a parent login, creating the login when needed.
  Future<Created> linkParent(Student s, String rawEmail) async {
    final email = rawEmail.trim().toLowerCase();
    if (!isValidEmail(email)) return (error: 'Parent email is not valid.', tempPassword: null);
    final existing = accountForEmail(email);
    if (existing != null && existing.role != Role.parent) {
      return (error: 'That email already belongs to a staff account.', tempPassword: null);
    }
    String? temp;
    final err = await _write(() async {
      if (existing != null) {
        if (!existing.studentIds.contains(s.id)) {
          await _backend.insert('parent_students', [
            {'parent_id': existing.id, 'student_id': s.id, 'school_id': _sid},
          ]);
          existing.studentIds.add(s.id);
        }
      } else {
        final r = await _backend.adminUsers({
          'action': 'create_user',
          'role': 'parent',
          'email': email,
          'name': s.parentName.trim().isEmpty ? 'Parent' : s.parentName.trim(),
          'studentIds': [s.id],
        });
        temp = r['tempPassword'] as String?;
        accounts.add(Account(
          id: r['userId'] as String,
          name: s.parentName.trim().isEmpty ? 'Parent' : s.parentName.trim(),
          email: email,
          role: Role.parent,
          studentIds: [s.id],
          mustChangePassword: true,
        ));
      }
      if (s.parentEmail != email) {
        s.parentEmail = email;
        await _backend.update('students', {'parent_email': email}, eq: {'id': s.id});
      }
    }, quiet: true);
    if (err != null) return (error: err, tempPassword: null);
    _log('people', 'Parent login linked', s.name);
    notifyListeners();
    return (error: null, tempPassword: temp);
  }

  /// Saves a student that was edited in place. A new photo can be passed in.
  Future<String?> updateStudent([Student? s, Uint8List? newPhoto, bool removePhoto = false]) async {
    if (s == null) return null;
    final err = await _write(() async {
      await _backend.upsert('students', [s.toRow(_sid)], onConflict: 'id');
      await _storePhoto(s, newPhoto, removePhoto || !s.photoConsent);
    }, quiet: true);
    if (err != null) return err;
    _log('people', 'Student updated', s.name);
    notifyListeners();
    return null;
  }

  Future<void> deleteStudent(Student s) async {
    final err = await _write(() => _backend.delete('students', eq: {'id': s.id}));
    if (err != null) return;
    students.removeWhere((x) => x.id == s.id);
    attendance.removeWhere((k, _) => k.endsWith('|${s.id}'));
    marks.removeWhere((k, _) => k.split('|')[1] == s.id);
    for (final a in accounts) {
      a.studentIds.remove(s.id);
    }
    _photos.remove(s.id);
    _log('people', 'Student deleted', s.name);
    notifyListeners();
  }

  // --------------------------------------------------------------- teachers

  Future<Created> addTeacher(Teacher t) async {
    if (t.name.trim().isEmpty) return (error: 'Enter the teacher name.', tempPassword: null);
    if (!isValidEmail(t.email)) return (error: 'Enter a valid teacher email.', tempPassword: null);
    if (accountForEmail(t.email) != null) return (error: 'That email is already in use.', tempPassword: null);
    t.email = t.email.trim().toLowerCase();
    String? temp;
    String? userId;
    final err = await _write(() async {
      await _backend.insert('teachers', [t.toRow(_sid)]);
      try {
        final r = await _backend.adminUsers({'action': 'create_user', 'role': 'teacher', 'email': t.email, 'name': t.name.trim(), 'teacherId': t.id});
        temp = r['tempPassword'] as String?;
        userId = r['userId'] as String?;
      } catch (_) {
        await _backend.delete('teachers', eq: {'id': t.id});
        rethrow;
      }
    }, quiet: true);
    if (err != null) return (error: err, tempPassword: null);
    teachers.add(t);
    accounts.add(Account(id: userId ?? newId(), name: t.name, email: t.email, role: Role.teacher, teacherId: t.id, mustChangePassword: true));
    _log('people', 'Teacher added', t.name);
    notifyListeners();
    return (error: null, tempPassword: temp);
  }

  Future<String?> updateTeacher([Teacher? t]) async {
    if (t == null) return null;
    final err = await _write(() => _backend.upsert('teachers', [t.toRow(_sid)], onConflict: 'id'), quiet: true);
    if (err != null) return err;
    final a = accountForTeacher(t.id);
    if (a != null) a.name = t.name;
    _log('people', 'Teacher updated', t.name);
    notifyListeners();
    return null;
  }

  Future<void> deleteTeacher(Teacher t) async {
    final a = accountForTeacher(t.id);
    final err = await _write(() async {
      if (a != null) await _backend.adminUsers({'action': 'delete_user', 'userId': a.id});
      await _backend.delete('teachers', eq: {'id': t.id});
    });
    if (err != null) return;
    teachers.removeWhere((x) => x.id == t.id);
    accounts.removeWhere((x) => x.teacherId == t.id);
    _log('people', 'Teacher deleted', t.name);
    notifyListeners();
  }

  // ------------------------------------------------------------- announcements

  Future<void> addNotice(String title, String body) async {
    final n = Notice(id: newId(), title: title.trim(), body: body.trim(), date: DateTime.now(), author: current?.name ?? '');
    final err = await _write(() => _backend.insert('notices', [
          {'id': n.id, 'school_id': _sid, 'title': n.title, 'body': n.body, 'author': n.author},
        ]));
    if (err != null) return;
    notices.insert(0, n);
    _log('comms', 'Announcement posted', n.title);
    notifyListeners();
  }

  Future<void> deleteNotice(Notice n) async {
    final err = await _write(() => _backend.delete('notices', eq: {'id': n.id}));
    if (err != null) return;
    notices.removeWhere((x) => x.id == n.id);
    _log('comms', 'Announcement deleted', n.title);
    notifyListeners();
  }

  // --------------------------------------------------------------- attendance

  bool? attendanceOf(DateTime d, String studentId) => attendance['${dateKey(d)}|$studentId'];

  /// Saves a whole class register for a day in one go.
  Future<String?> submitAttendance(DateTime d, Map<String, bool> register) async {
    if (register.isEmpty) return null;
    final rows = [
      for (final e in register.entries) {'student_id': e.key, 'day': dateKey(d), 'school_id': _sid, 'present': e.value},
    ];
    final err = await _write(() => _backend.upsert('attendance', rows, onConflict: 'student_id,day'), quiet: true);
    if (err != null) return err;
    var present = 0;
    register.forEach((studentId, isPresent) {
      attendance['${dateKey(d)}|$studentId'] = isPresent;
      if (isPresent) present++;
    });
    final first = studentById(register.keys.first);
    _log('academic', 'Attendance saved', '${first?.className ?? ''} · ${fmtDate(d)} · $present/${register.length} present');
    notifyListeners();
    return null;
  }

  // -------------------------------------------------------------------- exams

  Future<void> addExam(String name, DateTime date, {double weight = 100}) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError('Exam name cannot be empty.');
    if (!weight.isFinite || weight <= 0) throw ArgumentError('Exam weight must be a finite number greater than 0.');
    final e = Exam(id: newId(), name: cleanName, date: date, weight: weight, termId: currentTermId);
    final err = await _write(() => _backend.insert('exams', [
          {'id': e.id, 'school_id': _sid, 'name': e.name, 'held_on': dateKey(date), 'weight': weight, 'term_id': currentTermId.isEmpty ? null : currentTermId},
        ]));
    if (err != null) return;
    exams.add(e);
    _log('academic', 'Exam created', cleanName);
    notifyListeners();
  }

  Future<void> deleteExam(Exam e) async {
    final err = await _write(() => _backend.delete('exams', eq: {'id': e.id}));
    if (err != null) return;
    exams.removeWhere((x) => x.id == e.id);
    marks.removeWhere((k, _) => k.startsWith('${e.id}|'));
    _log('academic', 'Exam deleted', e.name);
    notifyListeners();
  }

  // ------------------------------------------------------------------ grading

  GradingScheme schemeById(String id) => schemes.firstWhere((x) => x.id == id, orElse: () => schemes.first);

  GradingScheme schemeForClass(String className) =>
      schemeById(levelScheme[levelOf(className)] ?? schemes.first.id);

  List<String> subjectsForClass(String className) => levelSubjects[levelOf(className)] ?? const [];

  Future<void> _saveGradingRaw() async {
    await _backend.upsert('grading_config', [
      {
        'school_id': _sid,
        'config': {
          'schemes': schemes.map((e) => e.toJson()).toList(),
          'levelScheme': levelScheme,
          'levelSubjects': levelSubjects,
        },
      },
    ], onConflict: 'school_id');
    _gradingStored = true;
  }

  Future<String?> _saveGrading() => _write(_saveGradingRaw, quiet: true);

  /// Saves a new or edited scheme. Returns an error message when invalid.
  Future<String?> saveScheme(GradingScheme scheme) async {
    scheme.name = scheme.name.trim();
    final err = scheme.validate();
    if (err != null) return err;
    if (schemes.any((x) => x.id != scheme.id && x.name.toLowerCase() == scheme.name.toLowerCase())) {
      return 'Another scheme already uses that name.';
    }
    scheme.sortBands();
    final i = schemes.indexWhere((x) => x.id == scheme.id);
    final before = i >= 0 ? schemes[i] : null;
    if (i >= 0) {
      schemes[i] = scheme;
    } else {
      schemes.add(scheme);
    }
    final e = await _saveGrading();
    if (e != null) {
      if (before != null) {
        schemes[i] = before;
      } else {
        schemes.remove(scheme);
      }
      notifyListeners();
      return e;
    }
    _log('academic', 'Grading scheme saved', scheme.name);
    notifyListeners();
    return null;
  }

  Future<String?> deleteScheme(GradingScheme scheme) async {
    if (levelScheme.values.contains(scheme.id)) return 'This scheme is in use. Choose another for that level first.';
    if (schemes.length <= 1) return 'Keep at least one scheme.';
    final i = schemes.indexWhere((x) => x.id == scheme.id);
    if (i < 0) return null;
    schemes.removeAt(i);
    final e = await _saveGrading();
    if (e != null) {
      schemes.insert(i, scheme);
      notifyListeners();
      return e;
    }
    _log('academic', 'Grading scheme deleted', scheme.name);
    notifyListeners();
    return null;
  }

  Future<void> assignScheme(String level, String schemeId) async {
    final before = levelScheme[level];
    levelScheme[level] = schemeId;
    final e = await _saveGrading();
    if (e != null) {
      if (before != null) levelScheme[level] = before;
      notifyListeners();
      return;
    }
    _log('academic', 'Grading scheme assigned', '$level: ${schemeById(schemeId).name}');
    notifyListeners();
  }

  Future<String?> setSubjects(String level, List<String> subjects) async {
    final clean = <String>[];
    for (final raw in subjects) {
      final n = raw.replaceAll('|', '/').trim();
      if (n.isNotEmpty && !clean.any((c) => c.toLowerCase() == n.toLowerCase())) clean.add(n);
    }
    if (clean.isEmpty) return 'Keep at least one subject.';
    final before = levelSubjects[level];
    levelSubjects[level] = clean;
    final e = await _saveGrading();
    if (e != null) {
      if (before != null) levelSubjects[level] = before;
      notifyListeners();
      return e;
    }
    _log('academic', 'Subjects changed', level);
    notifyListeners();
    return null;
  }

  Future<void> resetGrading() async {
    final s = List<GradingScheme>.of(schemes);
    final ls = Map<String, String>.of(levelScheme);
    final lsub = {for (final e in levelSubjects.entries) e.key: List<String>.of(e.value)};
    schemes
      ..clear()
      ..addAll(defaultSchemes());
    levelScheme
      ..clear()
      ..addAll({'primary': primaryDefaultId, 'secondary': secondaryDefaultId});
    levelSubjects
      ..clear()
      ..addAll({for (final e in kDefaultSubjects.entries) e.key: List<String>.of(e.value)});
    final e = await _saveGrading();
    if (e != null) {
      schemes
        ..clear()
        ..addAll(s);
      levelScheme
        ..clear()
        ..addAll(ls);
      levelSubjects
        ..clear()
        ..addAll(lsub);
      notifyListeners();
      return;
    }
    _log('academic', 'Grading reset to defaults');
    notifyListeners();
  }

  // -------------------------------------------------------------------- marks

  double? scoreOf(String examId, String studentId, String subject) => marks['$examId|$studentId|$subject'];

  Future<String?> setScore(String examId, String studentId, String subject, double? score) async {
    final examMatches = exams.where((e) => e.id == examId);
    if (examMatches.isEmpty) return 'The selected exam no longer exists. Refresh and try again.';
    final st = studentById(studentId);
    if (st == null) return 'The selected learner no longer exists. Refresh and try again.';
    final cleanSubject = subject.trim();
    if (cleanSubject.isEmpty || !subjectsForClass(st.className).any((s) => s.toLowerCase() == cleanSubject.toLowerCase())) {
      return 'This subject is not assigned to the learner’s class.';
    }
    final scheme = schemeForClass(st.className);
    final schemeError = scheme.validate();
    if (schemeError != null) return 'Fix the grading scheme before entering marks: $schemeError';
    if (score != null && (!score.isFinite || score < 0 || score > scheme.outOf)) {
      return 'Mark must be a finite number from 0 to ${fmtNum(scheme.outOf)}.';
    }
    final key = '$examId|$studentId|$cleanSubject';
    final err = await _write(() async {
      if (score == null) {
        await _backend.delete('scores', eq: {'exam_id': examId, 'student_id': studentId, 'subject': cleanSubject});
      } else {
        await _backend.upsert('scores', [
          {'exam_id': examId, 'student_id': studentId, 'subject': cleanSubject, 'school_id': _sid, 'score': score},
        ], onConflict: 'exam_id,student_id,subject');
      }
    }, quiet: true);
    if (err != null) return err;
    if (score == null) {
      marks.remove(key);
    } else {
      marks[key] = score;
    }
    _log('academic', score == null ? 'Mark cleared' : 'Mark entered',
        '${st.name} · $cleanSubject · ${examMatches.first.name}${score == null ? '' : ' · ${fmtNum(score)}'}');
    notifyListeners();
    return null;
  }

  /// Percentage for one subject. With [examId] only that exam counts; without
  /// it, every exam that has a mark is combined using the exams' weights.
  double? _subjectPct(String studentId, String subject, GradingScheme scheme, {String? examId}) {
    var sum = 0.0, weight = 0.0;
    for (final e in _scope(examId)) {
      if (examId != null && e.id != examId) continue;
      final v = marks['${e.id}|$studentId|$subject'];
      if (v == null || !v.isFinite || v < 0 || v > scheme.outOf) continue;
      final w = e.weight.isFinite && e.weight > 0 ? e.weight : 1.0;
      sum += scheme.pct(v) * w;
      weight += w;
    }
    return weight == 0 ? null : sum / weight;
  }

  double? _average(Student s, {String? examId}) {
    final scheme = schemeForClass(s.className);
    final pcts = <double>[];
    for (final sub in subjectsForClass(s.className)) {
      final p = _subjectPct(s.id, sub, scheme, examId: examId);
      if (p != null) pcts.add(p);
    }
    return pcts.isEmpty ? null : pcts.reduce((a, b) => a + b) / pcts.length;
  }

  /// Overall average percentage across all subjects (and exams unless [examId]).
  double? studentAverage(String studentId, {String? examId}) {
    final s = studentById(studentId);
    return s == null ? null : _average(s, examId: examId);
  }

  GradeBand? overallBand(Student s, {String? examId}) {
    final avg = _average(s, examId: examId);
    return avg == null ? null : schemeForClass(s.className).bandFor(avg);
  }

  /// Everything needed for a report card, calculated automatically.
  ReportData report(Student s, {String? examId}) {
    final scheme = schemeForClass(s.className);
    final rows = <SubjectRow>[];
    for (final sub in subjectsForClass(s.className)) {
      final p = _subjectPct(s.id, sub, scheme, examId: examId);
      rows.add(SubjectRow(
        subject: sub,
        scores: {
          for (final e in _scope(examId))
            if ((examId == null || e.id == examId) && marks['${e.id}|${s.id}|$sub'] != null && marks['${e.id}|${s.id}|$sub']!.isFinite && marks['${e.id}|${s.id}|$sub']! >= 0 && marks['${e.id}|${s.id}|$sub']! <= scheme.outOf) e.id: marks['${e.id}|${s.id}|$sub']!,
        },
        pct: p,
        band: p == null ? null : scheme.bandFor(p),
      ));
    }
    final done = rows.where((r) => r.pct != null).toList();
    final avg = done.isEmpty ? null : done.map((r) => r.pct!).reduce((a, b) => a + b) / done.length;
    final total = done.isEmpty ? null : done.map((r) => r.pct! / 100 * scheme.outOf).reduce((a, b) => a + b);
    final points = done.isEmpty ? null : done.map((r) => r.band!.points).reduce((a, b) => a + b);

    int? position;
    var size = 0;
    if (avg != null) {
      final classmates = studentsOfClass(s.className).map((x) => _average(x, examId: examId)).whereType<double>().toList();
      size = classmates.length;
      position = 1 + classmates.where((v) => v > avg + 1e-9).length;
    }
    return ReportData(
      scheme: scheme,
      rows: rows,
      average: avg,
      total: total,
      totalOutOf: done.length * scheme.outOf,
      points: points,
      overall: avg == null ? null : scheme.bandFor(avg),
      position: position,
      classSize: size,
    );
  }

  // ----------------------------------------------------------------- timetable

  Future<void> addSlot(Slot s) async {
    final err = await _write(() => _backend.insert('slots', [
          {'id': s.id, 'school_id': _sid, 'class_name': s.className, 'day': s.day, 'start_time': s.start, 'end_time': s.end, 'subject': s.subject, 'teacher': s.teacher},
        ]));
    if (err != null) return;
    slots.add(s);
    _log('academic', 'Lesson added', '${s.className} · ${s.day} · ${s.subject}');
    notifyListeners();
  }

  Future<void> deleteSlot(Slot s) async {
    final err = await _write(() => _backend.delete('slots', eq: {'id': s.id}));
    if (err != null) return;
    slots.removeWhere((x) => x.id == s.id);
    _log('academic', 'Lesson removed', '${s.className} · ${s.day}');
    notifyListeners();
  }

  // ------------------------------------------------------------------ calendar

  Future<void> addEvent(String title, DateTime date) async {
    final ev = CalEvent(id: newId(), title: title.trim(), date: date);
    final err = await _write(() => _backend.insert('events', [
          {'id': ev.id, 'school_id': _sid, 'title': ev.title, 'event_date': dateKey(date)},
        ]));
    if (err != null) return;
    events.add(ev);
    events.sort((a, b) => a.date.compareTo(b.date));
    _log('comms', 'Event added', ev.title);
    notifyListeners();
  }

  Future<void> deleteEvent(CalEvent e) async {
    final err = await _write(() => _backend.delete('events', eq: {'id': e.id}));
    if (err != null) return;
    events.removeWhere((x) => x.id == e.id);
    _log('comms', 'Event deleted', e.title);
    notifyListeners();
  }

  // ------------------------------------------------------------- activity log

  /// Records what the signed-in person did. Sent to the server in the background.
  void _log(String kind, String action, [String detail = '']) {
    final a = current;
    if (a == null || schoolId == null) return;
    if (a.role.isAdminLike) {
      logs.insert(0, LogEntry(id: newId(), at: DateTime.now(), who: a.name, role: a.role.label, kind: kind, action: action, detail: detail));
      if (logs.length > 400) logs.removeRange(400, logs.length);
    }
    unawaited(_backend.insert('activity_log', [
      {'school_id': _sid, 'who': a.name, 'role': a.role.label, 'kind': kind, 'action': action, 'detail': detail},
    ]).then<void>((_) {}, onError: (Object _) {}));
  }

  // ----------------------------------------------------------- notifications

  List<Notif> get myNotifs {
    final id = current?.id;
    return id == null ? <Notif>[] : notifs.where((n) => n.accountId == id).toList();
  }

  int get unreadCount => myNotifs.where((n) => !n.read).length;

  Future<void> markAllRead() async {
    final me = current?.id;
    if (me == null) return;
    final err = await _write(() => _backend.update('notifications', {'read': true}, eq: {'user_id': me, 'read': false}));
    if (err != null) return;
    for (final n in myNotifs) {
      n.read = true;
    }
    notifyListeners();
  }

  Future<void> markRead(Notif n) async {
    if (n.read) return;
    final err = await _write(() => _backend.update('notifications', {'read': true}, eq: {'id': n.id}));
    if (err != null) return;
    n.read = true;
    notifyListeners();
  }

  // ------------------------------------------------------------------- terms

  TermInfo? termById(String id) {
    for (final t in terms) {
      if (t.id == id) return t;
    }
    return null;
  }

  TermInfo? get currentTerm => termById(currentTermId);

  String termLabel(String termId) => termById(termId)?.name ?? 'No term';

  List<TermInfo> _defaultTermsFor(int y) => [
        TermInfo(id: newId(), year: y, number: 1, start: DateTime(y, 2, 3), end: DateTime(y, 5, 2)),
        TermInfo(id: newId(), year: y, number: 2, start: DateTime(y, 5, 26), end: DateTime(y, 8, 29)),
        TermInfo(id: newId(), year: y, number: 3, start: DateTime(y, 9, 15), end: DateTime(y, 12, 5)),
      ];

  Map<String, dynamic> _termRow(TermInfo t) => {
        'id': t.id,
        'school_id': _sid,
        'year': t.year,
        'number': t.number,
        'starts_on': dateKey(t.start),
        'ends_on': dateKey(t.end),
      };

  void _sortTerms() => terms.sort((a, b) => a.start.compareTo(b.start));

  void _pickCurrentTerm() {
    final now = DateTime.now();
    TermInfo? best;
    for (final t in terms) {
      if (!now.isBefore(t.start) && !now.isAfter(t.end.add(const Duration(days: 1)))) best = t;
    }
    if (best == null) {
      for (final t in terms) {
        if (!t.start.isAfter(now)) best = t;
      }
    }
    best ??= terms.isEmpty ? null : terms.first;
    currentTermId = best?.id ?? '';
  }

  Future<String?> addYear(int year) async {
    if (terms.any((t) => t.year == year)) return 'Year $year already exists.';
    final added = _defaultTermsFor(year);
    final err = await _write(() => _backend.insert('terms', [for (final t in added) _termRow(t)]), quiet: true);
    if (err != null) return err;
    terms.addAll(added);
    _sortTerms();
    _log('academic', 'Academic year added', '$year');
    notifyListeners();
    return null;
  }

  /// Call after editing a term's dates.
  Future<void> saveTerms() async {
    _sortTerms();
    final err = await _write(() => _backend.upsert('terms', [for (final t in terms) _termRow(t)], onConflict: 'id'));
    if (err != null) return;
    _log('academic', 'Term dates changed');
    notifyListeners();
  }

  Future<void> setCurrentTerm(String id) async {
    if (termById(id) == null) return;
    final err = await _write(() async {
      await _backend.rpc('set_current_term', {'term': id});
    });
    if (err != null) return;
    currentTermId = id;
    viewTerm = '';
    _log('academic', 'Current term set', termLabel(id));
    notifyListeners();
  }

  void setViewTerm(String v) {
    viewTerm = v;
    notifyListeners();
  }

  /// Attendance % for a student across all days that were recorded, or null.
  double? attendanceRate(String studentId) {
    var total = 0, present = 0;
    attendance.forEach((k, v) {
      if (k.endsWith('|$studentId')) {
        total++;
        if (v) present++;
      }
    });
    return total == 0 ? null : present * 100 / total;
  }

  /// Present / recorded counts for a given day, optionally limited to some students.
  ({int present, int total}) dayTotals(DateTime d, {Iterable<Student>? only}) {
    final ids = (only ?? students).map((s) => s.id).toSet();
    var total = 0, present = 0;
    for (final id in ids) {
      final v = attendanceOf(d, id);
      if (v != null) {
        total++;
        if (v) present++;
      }
    }
    return (present: present, total: total);
  }

  /// Daily attendance % for the last [days] days (null where nothing recorded).
  List<({DateTime day, double? rate})> trend({int days = 7, Iterable<Student>? only}) {
    final now = DateTime.now();
    final out = <({DateTime day, double? rate})>[];
    for (var i = days - 1; i >= 0; i--) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: i));
      final t = dayTotals(d, only: only);
      out.add((day: d, rate: t.total == 0 ? null : t.present * 100 / t.total));
    }
    return out;
  }


  /// Exams that count when no single exam is chosen.
  Iterable<Exam> _scope(String? examId) {
    if (examId != null) return exams;
    if (viewTerm == 'all' || (viewTerm.isEmpty && currentTermId.isEmpty)) return exams;
    final tid = viewTerm.isEmpty ? currentTermId : viewTerm;
    return exams.where((e) => e.termId == tid || (e.termId.isEmpty && viewTerm.isEmpty));
  }

  // --------------------------------------------------------------- promotion

  static const graduated = 'Graduated';

  String nextClassOf(String c) {
    final i = kClasses.indexOf(c);
    if (i < 0) return c;
    if (c == 'Primary 7' || c == 'Senior 6') return graduated;
    return kClasses[i + 1];
  }

  Map<String, String> defaultPromotionPlan() => {for (final c in kClasses) c: nextClassOf(c)};

  /// Moves learners up. [plan] maps each class to its next class (or [graduated]);
  /// [overrides] maps a learner id to a different target (their own class = repeat).
  /// The whole promotion is applied by the server in one step so it can be undone.
  Future<int> runPromotion(Map<String, String> plan, Map<String, String> overrides) async {
    final moves = <PromoMove>[];
    for (final s in List.of(students)) {
      final target = overrides[s.id] ?? plan[s.className] ?? s.className;
      if (target == s.className) continue;
      moves.add(PromoMove(studentId: s.id, from: s.className, to: target));
    }
    if (moves.isEmpty) return 0;
    var n = 0;
    final err = await _write(() async {
      final r = await _backend.rpc('promote_students', {'moves': moves.map((m) => m.toJson()).toList()});
      n = r is num ? r.toInt() : moves.length;
    });
    if (err != null) return 0;
    _log('academic', 'Year-end promotion', '$n learners moved');
    await refresh();
    return n;
  }

  Future<String?> undoPromotion() async {
    if (lastPromotion.isEmpty) return 'There is no promotion to undo.';
    final count = lastPromotion.length;
    final err = await _write(() async {
      await _backend.rpc('undo_promotion');
    }, quiet: true);
    if (err != null) return err;
    _log('academic', 'Promotion undone', '$count learners restored');
    await refresh();
    return null;
  }

  // ------------------------------------------------------------- staff roles

  List<Account> get staffAccounts => accounts.where((a) => a.role == Role.deputy || a.role == Role.registrar).toList();

  Future<Created> addStaff(String name, String email, Role role) async {
    if (current?.role != Role.admin) return (error: 'Only the administrator can add staff.', tempPassword: null);
    if (role != Role.deputy && role != Role.registrar) return (error: 'Choose Deputy head or Registrar.', tempPassword: null);
    if (name.trim().isEmpty) return (error: 'Enter the name.', tempPassword: null);
    if (!isValidEmail(email)) return (error: 'Enter a valid email address.', tempPassword: null);
    if (accountForEmail(email) != null) return (error: 'That email is already in use.', tempPassword: null);
    String? temp;
    String? uid;
    final err = await _write(() async {
      final r = await _backend.adminUsers({'action': 'create_user', 'role': role.name, 'email': email.trim().toLowerCase(), 'name': name.trim()});
      temp = r['tempPassword'] as String?;
      uid = r['userId'] as String?;
    }, quiet: true);
    if (err != null) return (error: err, tempPassword: null);
    accounts.add(Account(id: uid ?? newId(), name: name.trim(), email: email.trim().toLowerCase(), role: role, mustChangePassword: true));
    _log('people', 'Staff login created', '${name.trim()} (${role.label})');
    notifyListeners();
    return (error: null, tempPassword: temp);
  }

  Future<void> deleteStaff(Account a) async {
    if (current?.role != Role.admin) return;
    if (a.role != Role.deputy && a.role != Role.registrar) return;
    final err = await _write(() async {
      await _backend.adminUsers({'action': 'delete_user', 'userId': a.id});
    });
    if (err != null) return;
    accounts.removeWhere((x) => x.id == a.id);
    _log('people', 'Staff login deleted', a.name);
    notifyListeners();
  }

  // ------------------------------------------------------------------ privacy

  bool get needsNewPassword => current?.mustChangePassword ?? false;

  bool get needsConsent {
    final a = current;
    return a != null && a.role != Role.admin && a.consentAt == null;
  }

  Future<void> acceptPrivacy() async {
    final a = current;
    if (a == null) return;
    final err = await _write(() async {
      await _backend.rpc('accept_privacy');
    });
    if (err != null) return;
    a.consentAt = DateTime.now();
    _log('security', 'Privacy notice accepted');
    notifyListeners();
  }

  Future<void> setPrivacyContact(String v) async {
    final err = await _write(() => _backend.update('schools', {'privacy_contact': v.trim()}, eq: {'id': _sid}));
    if (err != null) return;
    privacyContact = v.trim();
    _log('security', 'Privacy contact updated');
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
