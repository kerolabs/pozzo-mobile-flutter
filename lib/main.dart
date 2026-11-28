import 'package:flutter/material.dart';
import 'package:pozzo/core/service_locator.dart';
import 'package:pozzo/core/theme.dart';
import 'package:pozzo/core/widgets/pozzo_components.dart';
import 'package:pozzo/features/iam/domain/profile.dart';
import 'package:pozzo/features/iam/infrastructure/local/session_manager.dart';
import 'package:pozzo/features/iam/presentation/access/welcome_page.dart';
import 'package:pozzo/features/main/main_page.dart';
import 'package:pozzo/features/savings_groups/domain/invitation_link.dart';
import 'package:pozzo/features/savings_groups/presentation/join_group/join_preview_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  setupDependencies();
  getIt<SessionManager>().load();
  runApp(const PozzoApp());
}

/// The root of the application. It listens to the session: without one it shows the welcome, with one
/// the groups of the member; when the session opens or closes (sign in, sign out, or a token the
/// backend no longer accepts) every screen above is closed. It also applies the theme the member chose
/// and opens the invitation of a link to kerolabs.github.io/unirme, once there is a session.
class PozzoApp extends StatefulWidget {
  const PozzoApp({super.key});

  @override
  State<PozzoApp> createState() => _PozzoAppState();
}

class _PozzoAppState extends State<PozzoApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final SessionManager session = getIt<SessionManager>();
  late SessionStatus _status;

  /// The code of the invitation link the app was opened with, kept until there is a session to join with.
  String? _pendingInvitation =
      invitationCodeOf(Uri.parse(WidgetsBinding.instance.platformDispatcher.defaultRouteName));

  @override
  void initState() {
    super.initState();
    // Read now, not on first use: the session may finish loading before the first change is heard.
    _status = session.status;
    WidgetsBinding.instance.addObserver(this);
    session.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onSessionChanged() {
    if (session.status != _status) {
      _status = session.status;
      _navigator.currentState?.popUntil((route) => route.isFirst);
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingInvitation());
    }
    setState(() {});
  }

  /// A link the app receives while it is open.
  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final code = invitationCodeOf(routeInformation.uri);
    if (code == null) return false;
    _pendingInvitation = code;
    _openPendingInvitation();
    return true;
  }

  void _openPendingInvitation() {
    final code = _pendingInvitation;
    final navigator = _navigator.currentState;
    if (code == null || navigator == null || session.status != SessionStatus.signedIn) return;
    _pendingInvitation = null;
    navigator.push(MaterialPageRoute(builder: (context) => JoinPreviewPage(code: code)));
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
