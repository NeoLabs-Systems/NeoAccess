import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import 'app/app_controller.dart';
import 'app/neoaccess_shell.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/server_setup_screen.dart';
import 'features/oauth/connect_app_screen.dart';
import 'l10n/gen/app_localizations.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NeoAccessApp());
}

class NeoAccessApp extends StatefulWidget {
  const NeoAccessApp({super.key, this.controller});

  final NeoAccessController? controller;

  @override
  State<NeoAccessApp> createState() => _NeoAccessAppState();
}

class _NeoAccessAppState extends State<NeoAccessApp> {
  late final NeoAccessController _controller;
  late final bool _ownsController;
  String? _pendingConnect;
  String? _connectError;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? NeoAccessController();
    final qp = Uri.base.queryParameters;
    if (qp.containsKey('connect')) {
      _pendingConnect = qp['connect'] ?? '';
    }
    if (qp.containsKey('connect_error')) {
      _connectError = qp['connect_error'] ?? '';
    }
    _controller.init();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        _controller,
        _controller.themeController,
      ]),
      builder: (context, _) {
        return MaterialApp(
          title: 'NeoAccess',
          debugShowCheckedModeBanner: false,
          locale: _controller.locale,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppL10n.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            ...AppL10n.localizationsDelegates,
          ],
          supportedLocales: AppL10n.supportedLocales,
          themeMode: _controller.themeController.mode,
          theme: NeoLabsTheme.build(Brightness.light),
          darkTheme: NeoLabsTheme.build(Brightness.dark),
          builder: (context, child) {
            final content = child ?? const SizedBox.shrink();
            final onActiveConsole =
                _controller.suppressFestive ||
                (_controller.activeTab == AppTab.console &&
                    _controller.sessions.isNotEmpty);
            final decorated = onActiveConsole
                ? content
                : NeoFestiveOverlay(
                    controller: _controller.festiveController,
                    palette: paletteOf(context),
                    child: content,
                  );
            return NeoHomeBanner(
              ready: !_controller.initializing && _controller.isAuthenticated,
              child: decorated,
            );
          },
          home: _buildHome(),
        );
      },
    );
  }

  Widget _buildHome() {
    if (_controller.initializing) {
      return const NeoBootSplash(product: 'NeoAccess');
    }
    if (_controller.needsServer || _controller.serverUnreachable) {
      return ServerSetupScreen(controller: _controller);
    }
    if (!_controller.isAuthenticated) {
      return AuthScreen(controller: _controller);
    }
    final user = _controller.user;
    if (user != null && user.mustChangePassword) {
      return NeoForcePasswordChangeScreen(
        username: user.username,
        minLength: neoMinPasswordLength,
        onSignOut: () => _controller.logout(),
        onSubmit: (currentPassword, newPassword) async {
          try {
            await _controller.api.changePassword(
              currentPassword: currentPassword,
              newPassword: newPassword,
            );
            final status = await _controller.api.fetchAuthStatus();
            if (status.user != null) {
              _controller.setCurrentUser(status.user!);
            }
            return null;
          } catch (e) {
            return e is NeoApiException ? e.message : '$e';
          }
        },
      );
    }
    if (_pendingConnect != null || _connectError != null) {
      return ConnectAppScreen(
        controller: _controller,
        initialReference: _pendingConnect,
        initialError: _connectError,
        onDone: () {
          setState(() {
            _pendingConnect = null;
            _connectError = null;
          });
        },
      );
    }
    return NeoAccessShell(controller: _controller);
  }
}
