import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'academics.dart';
import 'admin_extra.dart';
import 'grading_page.dart';
import 'home.dart';
import 'misc.dart';
import 'people.dart';

class NavItem {
  const NavItem(this.label, this.icon, this.build);
  final String label;
  final IconData icon;
  final Widget Function(HubStore) build;
}

List<NavItem> navItemsFor(Role role) {
  final dashboard = NavItem('Dashboard', Icons.space_dashboard_rounded, (s) => HomePage(store: s));
  final students = NavItem('Students', Icons.groups_rounded, (s) => StudentsPage(store: s));
  final attendance = NavItem('Attendance', Icons.fact_check_rounded, (s) => AttendancePage(store: s));
  final notices = NavItem('Announcements', Icons.campaign_rounded, (s) => AnnouncementsPage(store: s));
  final classes = NavItem('Classes', Icons.class_rounded, (s) => ClassesPage(store: s));
  final calendar = NavItem('Calendar', Icons.calendar_month_rounded, (s) => CalendarPage(store: s));
  final data = NavItem('Data & export', Icons.cloud_sync_rounded, (s) => DataPage(store: s));
  final profile = NavItem('Profile', Icons.person_rounded, (s) => ProfilePage(store: s));
  final academics = <NavItem>[
    NavItem('Teachers', Icons.co_present_rounded, (s) => TeachersPage(store: s)),
    classes,
    NavItem('Timetable', Icons.calendar_view_week_rounded, (s) => TimetablePage(store: s)),
    NavItem('Exams', Icons.assignment_rounded, (s) => ExamsPage(store: s)),
    NavItem('Results', Icons.bar_chart_rounded, (s) => ResultsPage(store: s)),
    NavItem('Grading', Icons.tune_rounded, (s) => GradingPage(store: s)),
    NavItem('Terms & years', Icons.event_repeat_rounded, (s) => TermsPage(store: s)),
    calendar,
    NavItem('Analytics', Icons.analytics_rounded, (s) => AnalyticsPage(store: s)),
  ];
  final activity = NavItem('Activity log', Icons.history_rounded, (s) => ActivityLogPage(store: s));
  switch (role) {
    case Role.admin:
      return [
        dashboard, students, attendance, notices,
        ...academics,
        NavItem('Staff roles', Icons.badge_rounded, (s) => StaffPage(store: s)),
        activity,
        data,
        NavItem('Settings', Icons.settings_rounded, (s) => SettingsPage(store: s)),
      ];
    case Role.deputy:
      return [dashboard, students, attendance, notices, ...academics, activity, data, profile];
    case Role.registrar:
      return [dashboard, students, notices, classes, calendar, data, profile];
    case Role.teacher:
      return [
        NavItem('Home', Icons.home_rounded, (s) => HomePage(store: s)),
        attendance,
        NavItem('Marks', Icons.grade_rounded, (s) => ResultsPage(store: s)),
        NavItem('Notices', Icons.campaign_rounded, (s) => AnnouncementsPage(store: s)),
        profile,
      ];
    case Role.parent:
      return [
        NavItem('Home', Icons.home_rounded, (s) => ParentHome(store: s)),
        NavItem('Notices', Icons.campaign_rounded, (s) => AnnouncementsPage(store: s)),
        profile,
        NavItem('Student ID', Icons.badge_rounded, (s) => StudentIdPage(store: s)),
      ];
  }
}

class ShellPage extends StatefulWidget {
  const ShellPage({super.key, required this.store});
  final HubStore store;

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int index = 0;
  static const _primaryCount = 4; // tabs shown in the phone bottom bar when there are many

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_showErrors);
  }

  @override
  void dispose() {
    widget.store.removeListener(_showErrors);
    super.dispose();
  }

  /// Shows a message when the server refused a change (for example "no permission").
  void _showErrors() {
    final e = widget.store.takeError();
    if (e != null && mounted) snack(context, e);
  }

  Future<void> _logout() async {
    if (await confirm(context, 'Sign out', 'Do you want to sign out of SchoolHub?', action: 'Sign out')) {
      await widget.store.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final user = store.current;
    if (user == null) return const SizedBox.shrink();
    final items = navItemsFor(user.role);

    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 850;
      final hasMore = !wide && items.length > 5;
      final moreIndex = _primaryCount;
      var i = index.clamp(0, items.length - 1);
      if (hasMore && i > _primaryCount) i = moreIndex;
      final showingMore = hasMore && i == moreIndex;

      Widget buildBody() {
        if (showingMore) {
          return MoreList(
            items: items.sublist(_primaryCount),
            onOpen: (item) => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                appBar: AppBar(title: Text(item.label)),
                body: ListenableBuilder(listenable: store, builder: (_, __) => item.build(store)),
              ),
            )),
          );
        }
        return items[i].build(store);
      }

      final unread = store.unreadCount;
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          titleSpacing: 16,
          title: Row(children: [
            if (!wide) const Logo(kind: LogoKind.icon, height: 32),
            if (!wide) const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(store.school, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (!wide) Text('SCHOOL MANAGEMENT', style: TextStyle(fontSize: 9, letterSpacing: 1.05, color: mutedText(context), fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ]),
          actions: [
            Center(child: StatusChip(user.role.label.toUpperCase(), brandBlue)),
            IconButton(
              tooltip: 'Notifications',
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => NotificationsPage(store: store))),
              icon: Badge(
                isLabelVisible: unread > 0,
                label: Text(unread > 99 ? '99+' : '$unread'),
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
            IconButton(tooltip: 'Sign out', onPressed: _logout, icon: const Icon(Icons.logout_rounded)),
            const SizedBox(width: 6),
          ],
        ),
        body: Row(children: [
          if (wide) _Sidebar(items: items, selected: i, onSelect: (v) => setState(() => index = v), store: store, onLogout: _logout),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: KeyedSubtree(
                key: ValueKey('${user.id}-$i-$wide'),
                child: ListenableBuilder(listenable: store, builder: (_, __) => buildBody()),
              ),
            ),
          ),
        ]),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: i,
                onDestinationSelected: (v) => setState(() => index = v),
                destinations: [
                  for (final it in (hasMore ? items.sublist(0, _primaryCount) : items))
                    NavigationDestination(icon: Icon(it.icon), label: it.label),
                  if (hasMore) const NavigationDestination(icon: Icon(Icons.apps_rounded), label: 'More'),
                ],
              ),
      );
    });
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.items, required this.selected, required this.onSelect, required this.store, required this.onLogout});
  final List<NavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;
  final HubStore store;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) => Container(
        width: 258,
        color: brandNavy,
        child: Column(children: [
          const SizedBox(height: 26),
          const Logo(kind: LogoKind.white, height: 66),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Text(
              store.school,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: tint(Colors.white, .88), fontSize: 12, fontWeight: FontWeight.w700, height: 1.3),
            ),
          ),
          const SizedBox(height: 20),
          Divider(color: tint(Colors.white, .12), indent: 20, endIndent: 20, height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              itemCount: items.length,
              itemBuilder: (c, i) {
                final on = i == selected;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Material(
                    color: on ? tint(Colors.white, .10) : Colors.transparent,
                    borderRadius: BorderRadius.circular(13),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelect(i),
                      child: Stack(children: [
                        if (on) Positioned(left: 0, top: 9, bottom: 9, child: Container(width: 3, decoration: BoxDecoration(color: accentGold, borderRadius: BorderRadius.circular(3)))),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                          child: Row(children: [
                            Icon(items[i].icon, color: on ? Colors.white : tint(Colors.white, .62), size: 19),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(items[i].label,
                                  style: TextStyle(color: on ? Colors.white : tint(Colors.white, .72), fontWeight: on ? FontWeight.w700 : FontWeight.w500, fontSize: 13)),
                            ),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: tint(Colors.white, .07), borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Avatar(store.current?.name ?? '', radius: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(store.current?.name ?? '', overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                  Text(store.current?.role.label ?? '', style: TextStyle(color: tint(Colors.white, .6), fontSize: 11)),
                ]),
              ),
              IconButton(onPressed: onLogout, icon: Icon(Icons.logout_rounded, color: tint(Colors.white, .7), size: 18)),
            ]),
          ),
        ]),
      );
}

class MoreList extends StatelessWidget {
  const MoreList({super.key, required this.items, required this.onOpen});
  final List<NavItem> items;
  final ValueChanged<NavItem> onOpen;

  @override
  Widget build(BuildContext context) => PageFrame(
        title: 'More',
        subtitle: 'Everything else you can manage',
        child: CardGrid(
          minWidth: 160,
          children: [
            for (final it in items)
              AppCard(
                onTap: () => onOpen(it),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: brandNavy, borderRadius: BorderRadius.circular(13)),
                    child: Icon(it.icon, color: Colors.white, size: 20),
                  ),
                  const SizedBox(height: 12),
                  Text(it.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
              ),
          ],
        ),
      );
}
