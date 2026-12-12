import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import '../export.dart';
import '../pdf_report.dart';
import 'home.dart' show rateColor;
import 'report.dart';

// ================================================================ Students

class StudentsPage extends StatefulWidget {
  const StudentsPage({super.key, required this.store});
  final HubStore store;

  @override
  State<StudentsPage> createState() => _StudentsPageState();
}

class _StudentsPageState extends State<StudentsPage> {
  final search = TextEditingController();
  String? classFilter;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final q = search.text.trim().toLowerCase();
    final list = store.students
        .where((s) => (classFilter == null || s.className == classFilter) && (q.isEmpty || s.name.toLowerCase().contains(q) || s.parentName.toLowerCase().contains(q)))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return PageFrame(
      title: 'Students',
      subtitle: '${store.students.length} registered learners',
      action: FilledButton.icon(
        onPressed: () => showFormSheet<void>(context, title: 'Add student', builder: (_) => StudentForm(store: store, host: context)),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      child: Column(children: [
        Row(children: [
          Expanded(
            flex: 3,
            child: TextField(
              controller: search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name or parent'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: ClassDropdown(value: classFilter, label: 'Class', allowAll: true, onChanged: (v) => setState(() => classFilter = v))),
        ]),
        const SizedBox(height: 10),
        if (list.isEmpty) const EmptyState('No students match. Tap Add to register one.', icon: Icons.groups_outlined),
        for (final s in list)
          AppCard(
            padding: const EdgeInsets.all(12),
            onTap: () => showFormSheet<void>(context, title: s.name, builder: (_) => _StudentDetail(store: store, student: s, host: context)),
            child: Row(children: [
              StudentAvatar(s),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('${s.className} • ${s.stream}${s.parentName.isEmpty ? '' : ' • ${s.parentName}'}',
                      style: TextStyle(fontSize: 12, color: mutedText(context)), overflow: TextOverflow.ellipsis),
                ]),
              ),
              Builder(builder: (_) {
                final r = store.attendanceRate(s.id);
                return r == null ? const SizedBox.shrink() : StatusChip('${r.round()}%', rateColor(r));
              }),
              const Icon(Icons.chevron_right),
            ]),
          ),
      ]),
    );
  }
}

class _StudentDetail extends StatelessWidget {
  const _StudentDetail({required this.store, required this.student, required this.host});
  final HubStore store;
  final Student student;
  final BuildContext host;

  @override
  Widget build(BuildContext context) {
    final s = student;
    final rate = store.attendanceRate(s.id);
    final avg = store.studentAverage(s.id);
    final parentAccount = s.parentEmail.isEmpty ? null : store.accountForEmail(s.parentEmail);

    Widget row(IconData i, String k, String v) => ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: Icon(i, color: brandBlue, size: 20),
          title: Text(k, style: TextStyle(fontSize: 12, color: mutedText(context))),
          subtitle: Text(v.isEmpty ? '—' : v, style: const TextStyle(fontSize: 14)),
        );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        StatusChip('${s.className} • ${s.stream}', brandBlue),
        const SizedBox(width: 8),
        StatusChip(s.admissionNo, brandPurple),
        const Spacer(),
        StatusChip(rate == null ? 'Attendance: —' : 'Attendance ${rate.round()}%', rateColor(rate)),
      ]),
      const SizedBox(height: 8),
      row(Icons.grade_outlined, 'Average score', avg == null ? '' : '${avg.round()}%'),
      row(Icons.family_restroom_outlined, 'Parent / guardian', s.parentName),
      row(Icons.mail_outline, 'Parent login email', s.parentEmail),
      row(Icons.phone_outlined, 'Parent phone', s.parentPhone),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              showFormSheet<void>(host, title: 'Edit student', builder: (_) => StudentForm(store: store, host: host, existing: s));
            },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit'),
          ),
        ),
        if (parentAccount != null) ...[
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                final pw = await store.resetPassword(parentAccount);
                if (!context.mounted) return;
                Navigator.pop(context);
                if (pw != null && host.mounted) {
                  showCredentials(host, who: s.parentName.isEmpty ? 'the parent' : s.parentName, email: parentAccount.email, password: pw);
                }
              },
              icon: const Icon(Icons.lock_reset),
              label: const Text('Reset login'),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () {
          Navigator.pop(context);
          if (host.mounted) Navigator.of(host).push(MaterialPageRoute<void>(builder: (_) => ReportCardPage(store: store, student: s)));
        },
        icon: const Icon(Icons.description_outlined),
        label: const Text('Report card'),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => printReports(store, [s]),
            icon: const Icon(Icons.picture_as_pdf_rounded),
            label: const Text('PDF'),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              await shareTextFile('${s.name} - data.csv', learnerCsv(store, s));
            },
            icon: const Icon(Icons.download_rounded),
            label: const Text('Export data'),
          ),
        ),
      ]),
      const SizedBox(height: 4),
      if (store.current!.role.isAdminLike)
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
        onPressed: () async {
          final ok = await confirm(context, 'Delete student', 'Delete ${s.name} and all their attendance and marks? This cannot be undone.');
          if (!ok) return;
          await store.deleteStudent(s);
          if (context.mounted) Navigator.pop(context);
        },
        icon: const Icon(Icons.delete_outline),
        label: const Text('Delete student'),
      ),
    ]);
  }
}

class StudentForm extends StatefulWidget {
  const StudentForm({super.key, required this.store, required this.host, this.existing});
  final HubStore store;
  final BuildContext host;
  final Student? existing;

  @override
  State<StudentForm> createState() => _StudentFormState();
}

class _StudentFormState extends State<StudentForm> {
  late final name = TextEditingController(text: widget.existing?.name ?? '');
  late final stream = TextEditingController(text: widget.existing?.stream ?? 'A');
  late final parent = TextEditingController(text: widget.existing?.parentName ?? '');
  late final email = TextEditingController(text: widget.existing?.parentEmail ?? '');
  late final phone = TextEditingController(text: widget.existing?.parentPhone ?? '');
  late String className = widget.existing?.className ?? 'Senior 1';
  Uint8List? newPhoto;
  bool removePhoto = false;
  late bool photoConsent = widget.existing?.photoConsent ?? false;
  String? error;

  bool get hasPhoto => newPhoto != null || (!removePhoto && (widget.existing?.hasPhoto ?? false));

  Future<void> _pick(ImageSource src) async {
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 360, maxHeight: 360, imageQuality: 65);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      setState(() {
        newPhoto = bytes;
        removePhoto = false;
      });
    } catch (_) {
      setState(() => error = 'Could not open the camera or gallery.');
    }
  }

  void _choosePhoto() => showModalBottomSheet<void>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Wrap(children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(ctx);
                _pick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _pick(ImageSource.gallery);
              },
            ),
          ]),
        ),
      );

  @override
  void dispose() {
    for (final c in [name, stream, parent, email, phone]) {
      c.dispose();
    }
    super.dispose();
  }

  bool saving = false;

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Enter the student name.');
      return;
    }
    if (hasPhoto && !photoConsent) {
      setState(() => error = 'Confirm the parent or guardian agreed to the photo.');
      return;
    }
    final host = widget.host;
    final ex = widget.existing;
    setState(() {
      saving = true;
      error = null;
    });
    if (ex != null) {
      final hadEmail = ex.parentEmail.isNotEmpty;
      ex
        ..name = name.text.trim()
        ..className = className
        ..stream = stream.text.trim().isEmpty ? 'A' : stream.text.trim()
        ..parentName = parent.text.trim()
        ..parentPhone = phone.text.trim()
        ..photoConsent = hasPhoto && photoConsent;
      final err = await widget.store.updateStudent(ex, newPhoto, removePhoto);
      if (!mounted) return;
      if (err != null) {
        setState(() {
          saving = false;
          error = err;
        });
        return;
      }
      Created? link;
      if (!hadEmail && email.text.trim().isNotEmpty) link = await widget.store.linkParent(ex, email.text);
      if (!mounted) return;
      if (link?.error != null) {
        setState(() {
          saving = false;
          error = 'Changes saved, but the parent login failed: ${link!.error}';
        });
        return;
      }
      Navigator.pop(context);
      if (link?.tempPassword != null && host.mounted) {
        showCredentials(host, who: parent.text.trim().isEmpty ? 'the parent' : parent.text.trim(), email: email.text.trim().toLowerCase(), password: link!.tempPassword!);
      }
      return;
    }
    final result = await widget.store.addStudent(
      Student(
        id: widget.store.newId(),
        name: name.text.trim(),
        className: className,
        stream: stream.text.trim().isEmpty ? 'A' : stream.text.trim(),
        parentName: parent.text.trim(),
        parentEmail: email.text.trim(),
        parentPhone: phone.text.trim(),
        photoConsent: hasPhoto && photoConsent,
      ),
      photo: newPhoto,
    );
    if (!mounted) return;
    if (result.error != null) {
      setState(() {
        saving = false;
        error = result.error;
      });
      return;
    }
    Navigator.pop(context);
    if (result.tempPassword != null && host.mounted) {
      showCredentials(host, who: parent.text.trim().isEmpty ? 'the parent' : parent.text.trim(), email: email.text.trim().toLowerCase(), password: result.tempPassword!);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          newPhoto != null
              ? CircleAvatar(radius: 34, backgroundImage: MemoryImage(newPhoto!))
              : (hasPhoto && widget.existing != null
                  ? StudentAvatar(widget.existing!, radius: 34)
                  : Avatar(name.text.trim().isEmpty ? 'New learner' : name.text, radius: 34)),
          const SizedBox(width: 14),
          Expanded(
            child: Wrap(spacing: 8, children: [
              OutlinedButton.icon(onPressed: _choosePhoto, icon: const Icon(Icons.add_a_photo_outlined, size: 18), label: Text(!hasPhoto ? 'Add photo' : 'Change')),
              if (hasPhoto)
                TextButton(
                    onPressed: () => setState(() {
                          newPhoto = null;
                          removePhoto = true;
                        }),
                    child: const Text('Remove')),
            ]),
          ),
        ]),
        if (hasPhoto)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: photoConsent,
            onChanged: (v) => setState(() => photoConsent = v ?? false),
            title: const Text('The parent or guardian agreed to this photo', style: TextStyle(fontSize: 13)),
          ),
        const SizedBox(height: 6),
        TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Student name')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(flex: 3, child: ClassDropdown(value: className, onChanged: (v) => setState(() => className = v ?? className))),
          const SizedBox(width: 10),
          Expanded(flex: 1, child: TextField(controller: stream, decoration: const InputDecoration(labelText: 'Stream'))),
        ]),
        const SizedBox(height: 10),
        TextField(controller: parent, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Parent name')),
        const SizedBox(height: 10),
        TextField(
          controller: email,
          enabled: widget.existing == null || widget.existing!.parentEmail.isEmpty,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(
            labelText: 'Parent email (creates a parent login)',
            helperText: widget.existing == null ? 'Leave blank if the parent does not need app access.' : null,
          ),
        ),
        const SizedBox(height: 10),
        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Parent phone')),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(onPressed: saving ? null : _save, child: Text(widget.existing == null ? 'Save student' : 'Save changes')),
      ]);
}

// ================================================================ Teachers

class TeachersPage extends StatelessWidget {
  const TeachersPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) => PageFrame(
        title: 'Teachers',
        subtitle: '${store.teachers.length} teaching staff',
        action: FilledButton.icon(
          onPressed: () => showFormSheet<void>(context, title: 'Add teacher', builder: (_) => TeacherForm(store: store, host: context)),
          icon: const Icon(Icons.add),
          label: const Text('Add'),
        ),
        child: Column(children: [
          if (store.teachers.isEmpty) const EmptyState('No teachers yet. Tap Add to create one with a login.', icon: Icons.co_present_outlined),
          for (final t in store.teachers)
            AppCard(
              padding: const EdgeInsets.all(12),
              onTap: () => showFormSheet<void>(context, title: t.name, builder: (_) => _TeacherDetail(store: store, teacher: t, host: context)),
              child: Row(children: [
                Avatar(t.name),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${t.subject.isEmpty ? 'No subject' : t.subject} • ${t.className}', style: TextStyle(fontSize: 12, color: mutedText(context))),
                    Text(t.email, style: TextStyle(fontSize: 11, color: mutedText(context))),
                  ]),
                ),
                const Icon(Icons.chevron_right),
              ]),
            ),
        ]),
      );
}

class _TeacherDetail extends StatelessWidget {
  const _TeacherDetail({required this.store, required this.teacher, required this.host});
  final HubStore store;
  final Teacher teacher;
  final BuildContext host;

  @override
  Widget build(BuildContext context) {
    final t = teacher;
    final account = store.accountForTeacher(t.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, children: [StatusChip(t.className, brandBlue), StatusChip(t.subject.isEmpty ? 'No subject' : t.subject, brandPurple)]),
      ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.mail_outline, color: brandBlue), title: Text(t.email)),
      ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.phone_outlined, color: brandBlue), title: Text(t.phone.isEmpty ? '—' : t.phone)),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              showFormSheet<void>(host, title: 'Edit teacher', builder: (_) => TeacherForm(store: store, host: host, existing: t));
            },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Edit'),
          ),
        ),
        if (account != null) ...[
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                final pw = await store.resetPassword(account);
                if (!context.mounted) return;
                Navigator.pop(context);
                if (pw != null && host.mounted) showCredentials(host, who: t.name, email: account.email, password: pw);
              },
              icon: const Icon(Icons.lock_reset),
              label: const Text('Reset login'),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 8),
      TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
        onPressed: () async {
          final ok = await confirm(context, 'Delete teacher', 'Delete ${t.name} and their login?');
          if (!ok) return;
          await store.deleteTeacher(t);
          if (context.mounted) Navigator.pop(context);
        },
        icon: const Icon(Icons.delete_outline),
        label: const Text('Delete teacher'),
      ),
    ]);
  }
}

class TeacherForm extends StatefulWidget {
  const TeacherForm({super.key, required this.store, required this.host, this.existing});
  final HubStore store;
  final BuildContext host;
  final Teacher? existing;

  @override
  State<TeacherForm> createState() => _TeacherFormState();
}

class _TeacherFormState extends State<TeacherForm> {
  late final name = TextEditingController(text: widget.existing?.name ?? '');
  late final email = TextEditingController(text: widget.existing?.email ?? '');
  late final subject = TextEditingController(text: widget.existing?.subject ?? '');
  late final phone = TextEditingController(text: widget.existing?.phone ?? '');
  late String className = widget.existing?.className ?? 'Senior 1';
  String? error;

  @override
  void dispose() {
    for (final c in [name, email, subject, phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = 'Enter the teacher name.');
      return;
    }
    final host = widget.host;
    final ex = widget.existing;
    if (ex != null) {
      ex
        ..name = name.text.trim()
        ..subject = subject.text.trim()
        ..className = className
        ..phone = phone.text.trim();
      final err = await widget.store.updateTeacher(ex);
      if (!mounted) return;
      if (err != null) {
        setState(() => error = err);
        return;
      }
      Navigator.pop(context);
      return;
    }
    final result = await widget.store.addTeacher(Teacher(
      id: widget.store.newId(),
      name: name.text.trim(),
      email: email.text.trim(),
      subject: subject.text.trim(),
      className: className,
      phone: phone.text.trim(),
    ));
    if (!mounted) return;
    if (result.error != null) {
      setState(() => error = result.error);
      return;
    }
    Navigator.pop(context);
    if (result.tempPassword != null && host.mounted) {
      showCredentials(host, who: name.text.trim(), email: email.text.trim().toLowerCase(), password: result.tempPassword!);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Teacher name')),
        const SizedBox(height: 10),
        TextField(
          controller: email,
          enabled: widget.existing == null,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Email (used to sign in)'),
        ),
        const SizedBox(height: 10),
        TextField(controller: subject, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Subject')),
        const SizedBox(height: 10),
        ClassDropdown(value: className, label: 'Assigned class', onChanged: (v) => setState(() => className = v ?? className)),
        const SizedBox(height: 10),
        TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 14),
        FilledButton(onPressed: _save, child: Text(widget.existing == null ? 'Save teacher' : 'Save changes')),
      ]);
}

// ================================================================= Classes

class ClassesPage extends StatelessWidget {
  const ClassesPage({super.key, required this.store});
  final HubStore store;

  @override
  Widget build(BuildContext context) => PageFrame(
        title: 'Classes',
        subtitle: 'Learners and class teachers',
        child: CardGrid(minWidth: 200, children: [
          for (final c in kClasses)
            Builder(builder: (_) {
              final kids = store.studentsOfClass(c);
              final ts = store.teachers.where((t) => t.className == c).toList();
              return AppCard(
                onTap: () => showFormSheet<void>(
                  context,
                  title: c,
                  builder: (_) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(ts.isEmpty ? 'No teacher assigned' : 'Teacher: ${ts.map((t) => t.name).join(', ')}', style: TextStyle(color: mutedText(context))),
                    const SizedBox(height: 8),
                    if (kids.isEmpty) const EmptyState('No learners in this class yet.', icon: Icons.groups_outlined),
                    for (final s in kids) ListTile(contentPadding: EdgeInsets.zero, dense: true, leading: StudentAvatar(s, radius: 16), title: Text(s.name), subtitle: Text('Stream ${s.stream}')),
                  ]),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.class_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(height: 10),
                  Text(c, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${kids.length} learner${kids.length == 1 ? '' : 's'}', style: TextStyle(fontSize: 12, color: mutedText(context))),
                  Text(ts.isEmpty ? 'No teacher' : ts.first.name, style: const TextStyle(fontSize: 11, color: brandBlue)),
                ]),
              );
            }),
        ]),
      );
}
