import 'package:flutter/material.dart';

import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import 'calendar_screen.dart';
import 'home_screen.dart';
import 'more_profile_screen.dart';
import 'project_milestones_screen.dart';
import 'tasks_screen.dart';

/// Main 5-tab mobile shell (`m_home.dc.html`, `m_tasks.dc.html`):
/// Home | Project | Tasks | Calendar | More.
class MainShellScreen extends StatefulWidget {
  const MainShellScreen({
    super.key,
    required this.session,
    required this.workspace,
  });

  final SessionController session;
  final WorkspaceController workspace;

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _index = 0;
  final GlobalKey<TasksScreenState> _tasksKey = GlobalKey<TasksScreenState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.workspace.ensureLoaded();
      }
    });
  }

  void _openAddTask() {
    setState(() => _index = 2);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tasksKey.currentState?.openCreateTaskSheet();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _index,
          children: [
            HomeScreen(
              session: widget.session,
              workspace: widget.workspace,
              onOpenProjectTab: () => setState(() => _index = 1),
              onOpenTasksTab: () => setState(() => _index = 2),
              onOpenAddTask: _openAddTask,
            ),
            ProjectMilestonesScreen(
              session: widget.session,
              workspace: widget.workspace,
            ),
            TasksScreen(
              key: _tasksKey,
              session: widget.session,
              workspace: widget.workspace,
            ),
            CalendarScreen(
              session: widget.session,
              workspace: widget.workspace,
            ),
            MoreProfileScreen(
              session: widget.session,
              workspace: widget.workspace,
            ),
          ],
        ),
      ),
      bottomNavigationBar: _GtBottomNav(
        selectedIndex: _index,
        onSelect: (i) => setState(() => _index = i),
      ),
    );
  }
}

class _GtBottomNav extends StatelessWidget {
  const _GtBottomNav({required this.selectedIndex, required this.onSelect});

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const _items = <(IconData, String)>[
    (Icons.home_outlined, 'Home'),
    (Icons.folder_outlined, 'Project'),
    (Icons.check_box_outlined, 'Tasks'),
    (Icons.calendar_today_outlined, 'Calendar'),
    (Icons.more_horiz_rounded, 'More'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: GtColors.surfaceWhite,
        border: Border(top: BorderSide(color: GtColors.cardBorder)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 70,
          child: Row(
            children: List.generate(_items.length, (i) {
              final item = _items[i];
              final selected = i == selectedIndex;
              return Expanded(
                child: InkWell(
                  onTap: () => onSelect(i),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 56,
                        height: 30,
                        decoration: BoxDecoration(
                          color: selected
                              ? GtColors.softBlush
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Icon(
                          item.$1,
                          size: 20,
                          color: selected
                              ? GtColors.burgundy
                              : GtColors.mutedInk,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.$2,
                        style: GtTheme.body(
                          size: 11,
                          weight: selected ? FontWeight.w700 : FontWeight.w600,
                          color: selected
                              ? GtColors.burgundy
                              : GtColors.mutedInk,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
