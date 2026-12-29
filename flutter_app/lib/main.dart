import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import 'app/app_controller.dart';
import 'app/neoaccess_shell.dart';
import 'features/auth/auth_screen.dart';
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

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? NeoAccessController();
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
    if (!_controller.isAuthenticated) {
      return AuthScreen(controller: _controller);
    }
    return NeoAccessShell(controller: _controller);
  }
}
