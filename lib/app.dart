import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'data/auth_repository.dart';
import 'data/fake_step_sensor_service.dart';
import 'data/friends_repository.dart';
import 'data/in_memory_auth_repository.dart';
import 'data/in_memory_step_repository.dart';
import 'data/sqlite_step_repository.dart';
import 'data/step_repository.dart';
import 'data/step_sensor_service.dart';
import 'logic/auth_controller.dart';
import 'logic/steps_controller.dart';
import 'services/notification_service.dart';
import 'ui/auth_screen.dart';
import 'ui/chart_screen.dart';
import 'ui/friends_screen.dart';
import 'ui/home_screen.dart';
import 'ui/profile_screen.dart';
import 'ui/stepflow_theme.dart';

class StepTrackerApp extends StatefulWidget {
  const StepTrackerApp({
    super.key,
    this.sensor,
    this.repository,
    this.friendsRepository,
    this.authRepository,
    this.controller,
    this.authController,
    this.notifier,
  });

  final StepSensorService? sensor;
  final StepRepository? repository;
  final FriendsRepository? friendsRepository;
  final AuthRepository? authRepository;
  final StepsController? controller;
  final AuthController? authController;

  final GoalNotifier? notifier;

  @override
  State<StepTrackerApp> createState() => _StepTrackerAppState();
}

class _StepTrackerAppState extends State<StepTrackerApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  AuthController? _authCtrl;
  StepsController? _stepsCtrl;
  StepRepository? _activeStepRepo;
  String? _lastBoundUserId;
  bool _initializedSession = false;
  bool _hadUser = false;

  void _syncStepRepoWithUser(String? userId) {
    final normalizedId =
        (userId == null || userId.isEmpty) ? 'default' : userId;
    if (_lastBoundUserId == normalizedId) return;
    _lastBoundUserId = normalizedId;

    final repo = _activeStepRepo;
    if (repo is SqliteStepRepository) {
      repo.setCurrentUser(normalizedId);
    }
    _stepsCtrl?.start();
  }

  void _onAuthChanged() {
    final user = _authCtrl?.user;
    _syncStepRepoWithUser(user?.id);

    if (!_initializedSession) {
      _initializedSession = true;
      _hadUser = user != null;
      if (mounted) setState(() {});
      return;
    }

    if (user != null) {
      if (!_hadUser) {
        _hadUser = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _navigatorKey.currentState?.pushAndRemoveUntil(
            MaterialPageRoute<void>(
              builder: (_) => const StepFlowShell(),
            ),
            (route) => false,
          );
        });
      }
    } else if (_hadUser && user == null) {
      final reason = _authCtrl?.kickOutMessage;
      _authCtrl?.clearKickOutMessage();
      _hadUser = false;

      _navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => const AuthScreen(),
        ),
        (route) => false,
      );

      if (reason != null && reason.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _navigatorKey.currentContext;
          if (ctx != null) {
            ScaffoldMessenger.of(ctx).showSnackBar(
              SnackBar(
                content: Text(reason),
                backgroundColor: Colors.orange.shade800,
              ),
            );
          }
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final actualAuthRepo = widget.authRepository ?? InMemoryAuthRepository();
    _authCtrl = widget.authController ?? AuthController(repository: actualAuthRepo);
    _authCtrl!.addListener(_onAuthChanged);
    _initSession();
  }

  Future<void> _initSession() async {
    await _authCtrl!.start();
    if (!mounted) return;
    setState(() {
      _initializedSession = true;
      _hadUser = _authCtrl!.user != null;
      _syncStepRepoWithUser(_authCtrl!.user?.id);
    });
  }

  @override
  void dispose() {
    _authCtrl?.removeListener(_onAuthChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final actualSensor = widget.sensor ?? FakeStepSensorService();
    final actualRepository = widget.repository ?? InMemoryStepRepository();
    _activeStepRepo = actualRepository;

    final actualFriendsRepo =
        widget.friendsRepository ?? FakeFriendsRepository();
    final actualAuthRepo = widget.authRepository ?? InMemoryAuthRepository();

    final currentUser = _authCtrl?.user;
    final Widget homeWidget = !_initializedSession
        ? const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          )
        : (currentUser != null
            ? const StepFlowShell()
            : const AuthScreen());

    return MultiProvider(
      providers: [
        Provider<StepSensorService>.value(value: actualSensor),
        Provider<StepRepository>.value(value: actualRepository),
        Provider<FriendsRepository>.value(value: actualFriendsRepo),
        Provider<AuthRepository>.value(value: actualAuthRepo),
        ChangeNotifierProvider<AuthController>.value(value: _authCtrl!),
        ChangeNotifierProvider<StepsController>(
          create: (_) {
            if (widget.controller != null) {
              _stepsCtrl = widget.controller!;
              return _stepsCtrl!;
            }
            final c = StepsController(
              sensor: actualSensor,
              repository: actualRepository,
              notifier: widget.notifier,
            );
            _stepsCtrl = c;
            try {
              c.start();
            } catch (_) {}
            return c;
          },
        ),
      ],
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: 'StepFlow',
        debugShowCheckedModeBanner: false,
        theme: StepFlowTheme.buildTheme(),
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: homeWidget,
      ),
    );
  }
}

class StepFlowShell extends StatefulWidget {
  const StepFlowShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<StepFlowShell> createState() => _StepFlowShellState();
}

class _StepFlowShellState extends State<StepFlowShell> {
  late int _currentIndex;

  static const int _statsTab = 1;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomeScreen(
        onOpenStats: () => setState(() => _currentIndex = _statsTab),
      ),
      const ChartScreen(),
      const FriendsScreen(),
      const ProfileScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        type: BottomNavigationBarType.fixed,
        backgroundColor: Colors.white,
        selectedItemColor: StepFlowTheme.primaryDark,
        unselectedItemColor: StepFlowTheme.textSecondary,
        selectedFontSize: 11,
        unselectedFontSize: 11,
        onTap: (index) => setState(() => _currentIndex = index),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.directions_walk_rounded),
            label: 'Hôm nay',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.bar_chart_rounded),
            label: 'Thống kê',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.emoji_events_outlined),
            label: 'Thử thách',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline_rounded),
            label: 'Cá nhân',
          ),
        ],
      ),
    );
  }
}
