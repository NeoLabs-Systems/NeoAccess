import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/api_client.dart';
import '../../core/server_address.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';

/// Asks native apps which NeoAccess server to use. The web client never shows
/// this: it always talks to the server that delivered it.
class ServerSetupScreen extends StatefulWidget {
  const ServerSetupScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<ServerSetupScreen> createState() => _ServerSetupScreenState();
}

class _ServerSetupScreenState extends State<ServerSetupScreen> {
  late final TextEditingController _addressCtrl = TextEditingController(
    text: widget.controller.serverUnreachable
        ? widget.controller.serverAddress
        : widget.controller.previousServer,
  );
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_error == null && widget.controller.serverUnreachable) {
      _error = AppL10n.of(
        context,
      ).serverConnectFailed(widget.controller.serverAddress);
    }
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final t = AppL10n.of(context);
    final address = normalizeServerAddress(_addressCtrl.text);
    if (address == null) {
      setState(() => _error = t.serverAddressInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.connectToServer(address);
    } on NotNeoAccessServerException {
      if (mounted) setState(() => _error = t.serverNotNeoAccess(address));
    } catch (_) {
      if (mounted) setState(() => _error = t.serverConnectFailed(address));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final compact = MediaQuery.sizeOf(context).width < NeoBreakpoints.mobile;
    return NeoAuthBackdrop(
      palette: p,
      child: NeoAuthPage(
        palette: p,
        compact: compact,
        children: <Widget>[
          NeoAuthCard(
            palette: p,
            compact: compact,
            mark: const NeoAccessBrandMark(size: 52),
            markSize: 52,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                NeoAuthHeading(
                  palette: p,
                  title: t.serverSetupTitle,
                  subtitle: t.serverSetupSubtitle,
                ),
                const SizedBox(height: 20),
                if (_error != null) ...<Widget>[
                  Text(
                    _error!,
                    style: TextStyle(color: p.danger, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                ],
                NeoLabeledField(
                  palette: p,
                  label: t.serverAddress,
                  field: TextField(
                    controller: _addressCtrl,
                    autofocus: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => _submit(),
                    decoration: neoAuthInputDecoration(
                      p,
                    ).copyWith(hintText: 'https://access.example.com'),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: p.onAccent,
                          ),
                        )
                      : Text(t.serverConnect),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
