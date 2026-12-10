import 'package:flutter/material.dart';

import 'core/config/app_config.dart';
import 'core/motion/gt_motion.dart';
import 'core/storage/preferences_storage.dart';
import 'core/storage/token_storage.dart';
import 'core/theme/gt_theme.dart';
import 'state/session_controller.dart';
import 'state/workspace_controller.dart';
import 'ui/screens/auth_screen.dart';
import 'ui/screens/main_shell_screen.dart';
import 'ui/screens/onboarding_complete_screen.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/screens/splash_screen.dart';
import 'ui/screens/supervisor_workspace_screen.dart';
import 'ui/screens/team_setup_screen.dart';
import 'ui/screens/unsupported_role_screen.dart';
import 'ui/screens/welcome_screen.dart';

/// Root GradTrack Mobile Companion widget.
class GradTrackApp extends StatefulWidget {
  const GradTrackApp({
    super.key,
    this.sessionController,
    this.workspaceController,
    this.autoBootstrap = true,
  });

  final SessionController? sessionController;
  final WorkspaceController? workspaceController;
  final bool autoBootstrap;

  @override
  State<GradTrackApp> createState() => _GradTrackAppState();
}

class _GradTrackAppState extends State<GradTrackApp> {
  late final SessionController _session;
  late final WorkspaceController _workspace;
  late final bool _ownsControllers;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late SessionPhase _lastSessionPhase;

  @override
  void initState() {
    super.initState();
    if (widget.sessionController != null) {
      _session = widget.sessionController!;
      _workspace = widget.workspaceController ?? WorkspaceController(_session);
      _ownsControllers = false;
    } else {
      _session = SessionController(
        initialConfig: AppConfig.fromEnvironment(),
        tokenStorage: SecureTokenStorage(),
        preferencesStorage: SharedPreferencesStorage(),
      );
      _workspace = WorkspaceController(_session);
      _ownsControllers = true;
    }
    _lastSessionPhase = _session.phase;
    _session.addListener(_handleSessionPhaseChange);
  }

  bool _isAuthenticatedPhase(SessionPhase phase) =>
      phase == SessionPhase.needsTeam ||
      phase == SessionPhase.onboardingComplete ||
      phase == SessionPhase.unsupportedRole ||
      phase == SessionPhase.ready;

  void _handleSessionPhaseChange() {
    final previous = _lastSessionPhase;
    final current = _session.phase;
    _lastSessionPhase = current;

    if (_isAuthenticatedPhase(previous) &&
        current == SessionPhase.unauthenticated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final navigator = _navigatorKey.currentState;
        if (navigator?.canPop() ?? false) {
          navigator!.popUntil((route) => route.isFirst);
        }
      });
    }
  }

  @override
  void dispose() {
    _session.removeListener(_handleSessionPhaseChange);
    if (_ownsControllers) {
      _workspace.dispose();
      _session.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'GradTrack',
      debugShowCheckedModeBanner: false,
      theme: GtTheme.light(),
      home: ListenableBuilder(
        listenable: _session,
        builder: (context, _) {
          final Widget screen;
          switch (_session.phase) {
            case SessionPhase.splash:
              screen = SplashScreen(
                key: const ValueKey('phase_splash'),
                session: _session,
                autoBootstrap: widget.autoBootstrap,
              );
            case SessionPhase.onboarding:
              screen = OnboardingScreen(
                key: const ValueKey('phase_onboarding'),
                onComplete: _session.completeOnboarding,
              );
            case SessionPhase.welcome:
              screen = WelcomeScreen(
                key: const ValueKey('phase_welcome'),
                session: _session,
              );
            case SessionPhase.unauthenticated:
              screen = AuthScreen(
                key: const ValueKey('phase_auth'),
                session: _session,
                initialRegisterMode: _session.preferRegisterOnAuth,
              );
            case SessionPhase.needsTeam:
              if (_session.currentUser != null &&
                  !_session.currentUser!.isSupportedAccount) {
                screen = UnsupportedRoleScreen(
                  key: const ValueKey('phase_unsupported_role'),
                  session: _session,
                );
              } else {
                screen = TeamSetupScreen(
                  key: const ValueKey('phase_needs_team'),
                  session: _session,
                );
              }
            case SessionPhase.onboardingComplete:
              final user = _session.currentUser;
              if (user != null && !user.isSupportedAccount) {
                screen = UnsupportedRoleScreen(
                  key: const ValueKey('phase_unsupported_role'),
                  session: _session,
                );
              } else {
                final team = _session.selectedTeam;
                screen = OnboardingCompleteScreen(
                  key: const ValueKey('phase_onboarding_complete'),
                  displayName: user?.displayName ?? 'Student',
                  teamName: team?.name ?? 'Your Team',
                  isTeamLeader: _session.isCurrentUserTeamLeader,
                  onContinue: _session.enterWorkspaceAfterCelebration,
                );
              }
            case SessionPhase.unsupportedRole:
              screen = UnsupportedRoleScreen(
                key: const ValueKey('phase_unsupported_role'),
                session: _session,
              );
            case SessionPhase.ready:
              final user = _session.currentUser;
              if (user == null) {
                screen = AuthScreen(
                  key: const ValueKey('phase_auth'),
                  session: _session,
                );
              } else if (!user.isSupportedAccount) {
                screen = UnsupportedRoleScreen(
                  key: const ValueKey('phase_unsupported_role'),
                  session: _session,
                );
              } else if (user.isSupervisor) {
                screen = SupervisorWorkspaceScreen(
                  key: const ValueKey('phase_supervisor_ready'),
                  session: _session,
                );
              } else {
                screen = MainShellScreen(
                  key: const ValueKey('phase_ready'),
                  session: _session,
                  workspace: _workspace,
                );
              }
          }

          return AnimatedSwitcher(
            duration: GtMotion.durationOrZero(
              context,
              const Duration(milliseconds: 240),
            ),
            switchInCurve: GtMotion.standard,
            child: screen,
          );
        },
      ),
    );
  }
}
