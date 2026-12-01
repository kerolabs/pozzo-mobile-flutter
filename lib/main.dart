import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pozzo/core/service_locator.dart';
import 'package:pozzo/core/theme.dart';
import 'package:pozzo/core/widgets/pozzo_components.dart';
import 'package:pozzo/features/iam/domain/profile.dart';
import 'package:pozzo/features/iam/infrastructure/local/session_manager.dart';
import 'package:pozzo/features/iam/presentation/access/welcome_page.dart';
import 'package:pozzo/features/main/deep_links.dart';
import 'package:pozzo/features/main/main_page.dart';
import 'package:pozzo/features/notifications/application/notification_use_cases.dart';
import 'package:pozzo/features/notifications/infrastructure/push/push_messages.dart';
import 'package:pozzo/features/savings_groups/domain/invitation_link.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupDependencies();
  await getIt<PushMessages>().start();
  getIt<SessionManager>().load();
  runApp(const PozzoApp());
}

/// The root of the application. It listens to the session: without one it shows the welcome, with one
/// the groups of the member; when the session opens or closes (sign in, sign out, or a token the
/// backend no longer accepts) every screen above is closed. It also applies the theme the member chose
/// and, once there is a session, registers the phone for the push notifications and opens the screen of
/// an invitation link to kerolabs.github.io/unirme or of a tapped notice.
class PozzoApp extends StatefulWidget {
  const PozzoApp({super.key});

  @override
  State<PozzoApp> createState() => _PozzoAppState();
}

class _PozzoAppState extends State<PozzoApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final SessionManager session = getIt<SessionManager>();
  final PushMessages push = getIt<PushMessages>();
  late SessionStatus _status;
  late final StreamSubscription<String> _taps;
  late final StreamSubscription<String> _tokens;

  /// The screen to open once there is a session, as "pozzo://invitations/{code}": the one of the
  /// invitation link or of the notice the app was opened with, or of a later one.
  String? _pendingDeepLink;

  @override
  void initState() {
    super.initState();
    // Read now, not on first use: the session may finish loading before the first change is heard.
    _status = session.status;
    final code = invitationCodeOf(Uri.parse(WidgetsBinding.instance.platformDispatcher.defaultRouteName));
    _pendingDeepLink = code == null ? push.takeLaunchDeepLink() : 'pozzo://invitations/$code';
    WidgetsBinding.instance.addObserver(this);
    session.addListener(_onSessionChanged);
    _taps = push.taps.listen(_open);
    _tokens = push.tokenRefresh.listen((_) => _registerDevice());
    WidgetsBinding.instance.addPostFrameCallback((_) => _onSignedIn());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(_onSessionChanged);
    _taps.cancel();
    _tokens.cancel();
    super.dispose();
  }

  void _onSessionChanged() {
    if (session.status != _status) {
      _status = session.status;
      _navigator.currentState?.popUntil((route) => route.isFirst);
      WidgetsBinding.instance.addPostFrameCallback((_) => _onSignedIn());
    }
    setState(() {});
  }

  void _onSignedIn() {
    if (session.status != SessionStatus.signedIn) return;
    _openPendingDeepLink();
    push.requestPermission().then((_) => _registerDevice());
  }

  Future<void> _registerDevice() async {
    if (session.status != SessionStatus.signedIn) return;
    try {
      await getIt<RegisterDeviceUseCase>().execute();
    } catch (error) {
      // The notices stay in the "Avisos" tab; the phone registers again with the next session or token.
      debugPrint('The phone could not be registered for push notifications: $error');
    }
  }

  /// A link the app receives while it is open.
  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final code = invitationCodeOf(routeInformation.uri);
    if (code == null) return false;
    _open('pozzo://invitations/$code');
    return true;
  }

  void _open(String deepLink) {
    _pendingDeepLink = deepLink;
    _openPendingDeepLink();
  }

  void _openPendingDeepLink() {
    final deepLink = _pendingDeepLink;
    final context = _navigator.currentContext;
    if (deepLink == null || context == null || session.status != SessionStatus.signedIn) return;
    _pendingDeepLink = null;
    openDeepLink(context, deepLink);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pozzo',
      navigatorKey: _navigator,
      theme: PozzoTheme.light(),
      darkTheme: PozzoTheme.dark(),
      themeMode: switch (session.theme) {
        ThemePreference.system => ThemeMode.system,
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
      },
      debugShowCheckedModeBanner: false,
      // A link opens the app with its path as the initial route; the invitation is taken above instead.
      initialRoute: '/',
      home: const _SessionGate(),
    );
  }
}

/// The first screen of the navigator, which follows the session: the logo while it is read from the
/// phone, the welcome without one and the groups with one. A new key per state builds the screen from
/// zero, so nothing of the previous account remains.
class _SessionGate extends StatelessWidget {
  const _SessionGate();

  @override
  Widget build(BuildContext context) {
    final session = getIt<SessionManager>();
    return ListenableBuilder(
      listenable: session,
      builder: (context, child) => KeyedSubtree(
        key: ValueKey(session.status),
        child: switch (session.status) {
          SessionStatus.unknown => const Scaffold(body: Center(child: PozzoLogo())),
          SessionStatus.signedIn => const MainPage(),
          SessionStatus.signedOut => const WelcomePage(),
        },
      ),
    );
  }
}
