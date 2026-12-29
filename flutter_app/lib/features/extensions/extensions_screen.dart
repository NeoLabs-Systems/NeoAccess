import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import 'extension_ui_registry.dart';

enum _ExtFilter { all, enabled, available }

class ExtensionsScreen extends StatefulWidget {
  const ExtensionsScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<ExtensionsScreen> createState() => _ExtensionsScreenState();
}

class _ExtensionsScreenState extends State<ExtensionsScreen> {
  final _searchCtrl = TextEditingController();
  _ExtFilter _filter = _ExtFilter.all;
  final Set<String> _busy = <String>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ExtensionItem> _filtered() {
    final q = _searchCtrl.text.trim().toLowerCase();
    return widget.controller.extensions.where((ext) {
      if (_filter == _ExtFilter.enabled && !ext.enabled) return false;
      if (_filter == _ExtFilter.available && ext.enabled) return false;
      if (q.isEmpty) return true;
      return ext.name.toLowerCase().contains(q) ||
          ext.description.toLowerCase().contains(q) ||
          ext.category.toLowerCase().contains(q) ||
          ext.capabilities.any((c) => c.toLowerCase().contains(q));
    }).toList();
  }

  Future<void> _toggle(ExtensionItem ext, bool next) async {
    setState(() => _busy.add(ext.id));
    try {
      await widget.controller.toggleExtension(ext.id, next);
    } catch (e) {
      if (mounted) showNeoToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _busy.remove(ext.id));
    }
  }

  Future<void> _openConfigure(ExtensionItem ext) async {
    final updated = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ExtensionConfigDialog(extension: ext),
    );
    if (updated != null && mounted) {
      setState(() => _busy.add(ext.id));
      try {
        await widget.controller.saveExtensionConfig(ext.id, updated);
        if (mounted) showNeoToast(context, AppL10n.of(context).commonSave);
      } catch (e) {
        if (mounted) showNeoToast(context, e.toString(), isError: true);
      } finally {
        if (mounted) setState(() => _busy.remove(ext.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final items = _filtered();
    final isMobile = MediaQuery.sizeOf(context).width < NeoBreakpoints.mobile;
    final enabledCount = widget.controller.extensions
        .where((e) => e.enabled)
        .length;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kNeoContentMaxWidth),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            isMobile ? 16 : 28,
            isMobile ? 18 : 28,
            isMobile ? 16 : 28,
            40,
          ),
          children: <Widget>[
            NeoAccessPageHeader(
              eyebrow: t.appTitle,
              title: t.extensionsTitle,
              subtitle: t.extensionsSubtitle,
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: isMobile ? double.infinity : 300,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 18,
                        color: p.textMuted,
                      ),
                      hintText: t.commonSearch,
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded, size: 16),
                            )
                          : null,
                    ),
                  ),
                ),
                SegmentedButton<_ExtFilter>(
                  showSelectedIcon: false,
                  segments: <ButtonSegment<_ExtFilter>>[
                    ButtonSegment(
                      value: _ExtFilter.all,
                      label: Text(
                        '${t.extensionsFilterAll} (${widget.controller.extensions.length})',
                      ),
                    ),
                    ButtonSegment(
                      value: _ExtFilter.enabled,
                      label: Text('${t.extensionsFilterEnabled} ($enabledCount)'),
                    ),
                    ButtonSegment(
                      value: _ExtFilter.available,
                      label: Text(t.extensionsFilterAvailable),
                    ),
                  ],
                  selected: <_ExtFilter>{_filter},
                  onSelectionChanged: (s) => setState(() => _filter = s.first),
                ),
              ],
            ),
            const SizedBox(height: 22),
            if (items.isEmpty)
              NeoAccessEmptyState(
                icon: Icons.extension_off_outlined,
                title: t.extensionsTitle,
                description: t.extensionsEmpty,
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 900 ? 2 : 1;
                  const gap = 14.0;
                  final itemWidth =
                      (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: items.map((ext) {
                      final wsBinding = ext.hasWorkspace
                          ? NeoExtensionUiRegistry.workspaceFor(ext.id)
                          : null;
                      final wsLabel = wsBinding?.localizedLabel?.call(t) ??
                          (ext.workspaceLabel.isNotEmpty
                              ? ext.workspaceLabel
                              : ext.name);
                      return SizedBox(
                        width: itemWidth,
                        child: _ExtensionCard(
                          extension: ext,
                          icon: NeoExtensionUiRegistry.resolveIcon(ext.icon),
                          busy: _busy.contains(ext.id),
                          onToggle: (v) => _toggle(ext, v),
                          hasConfig: ext.configSchema.isNotEmpty,
                          onConfigure: ext.enabled && ext.configSchema.isNotEmpty
                              ? () => _openConfigure(ext)
                              : null,
                          hasWorkspace: wsBinding != null,
                          workspaceLabel: wsLabel,
                          workspaceIcon: NeoExtensionUiRegistry.resolveIcon(
                            ext.workspaceIcon,
                          ),
                          onOpenWorkspace: ext.enabled && wsBinding != null
                              ? () => wsBinding.open(context, widget.controller)
                              : null,
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _ExtensionCard extends StatelessWidget {
  const _ExtensionCard({
    required this.extension,
    required this.icon,
    required this.busy,
    required this.onToggle,
    required this.hasConfig,
    required this.hasWorkspace,
    required this.workspaceLabel,
    required this.workspaceIcon,
    this.onConfigure,
    this.onOpenWorkspace,
  });

  final ExtensionItem extension;
  final IconData icon;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final bool hasConfig;
  final bool hasWorkspace;
  final String workspaceLabel;
  final IconData workspaceIcon;
  final VoidCallback? onConfigure;
  final VoidCallback? onOpenWorkspace;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(NeoRadius.card),
        border: Border.all(
          color: extension.enabled
              ? p.accent.withValues(alpha: 0.35)
              : p.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: extension.enabled ? p.accentMuted : p.bgTertiary,
                  borderRadius: BorderRadius.circular(NeoRadius.control),
                  border: Border.all(
                    color: extension.enabled
                        ? p.accent.withValues(alpha: 0.25)
                        : p.border,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: extension.enabled ? p.accent : p.textMuted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            extension.name,
                            style: neoSectionTitleStyle(p).copyWith(fontSize: 16),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: p.bgTertiary,
                            borderRadius: BorderRadius.circular(NeoRadius.tag),
                            border: Border.all(color: p.border),
                          ),
                          child: Text(
                            'v${extension.version}',
                            style: TextStyle(
                              fontFamily: kNeoFontMono,
                              package: kNeoFontPackage,
                              fontSize: 10.5,
                              color: p.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${extension.author} · ${extension.category}',
                      style: TextStyle(fontSize: 12, color: p.textMuted),
                    ),
                  ],
                ),
              ),
              Switch(
                value: extension.enabled,
                onChanged: busy ? null : onToggle,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            extension.description,
            style: TextStyle(fontSize: 13.5, color: p.textSecondary, height: 1.45),
          ),
          if (hasWorkspace || hasConfig) ...<Widget>[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (hasWorkspace)
                  FilledButton.tonalIcon(
                    onPressed: onOpenWorkspace,
                    icon: Icon(workspaceIcon, size: 16),
                    label: Text(workspaceLabel),
                  ),
                if (hasConfig)
                  OutlinedButton.icon(
                    onPressed: onConfigure,
                    icon: const Icon(Icons.tune_rounded, size: 16),
                    label: Text(t.extensionsConfigure),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ExtensionConfigDialog extends StatefulWidget {
  const _ExtensionConfigDialog({required this.extension});

  final ExtensionItem extension;

  @override
  State<_ExtensionConfigDialog> createState() => _ExtensionConfigDialogState();
}

class _ExtensionConfigDialogState extends State<_ExtensionConfigDialog> {
  late final Map<String, dynamic> _values;
  final Map<String, TextEditingController> _ctrls =
      <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _values = Map<String, dynamic>.from(widget.extension.config);
    for (final f in widget.extension.configSchema) {
      if (f.type == 'int' || f.type == 'string') {
        final cur = _values[f.key] ?? f.defaultValue ?? '';
        _ctrls[f.key] = TextEditingController(text: cur.toString());
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, dynamic> _collect() {
    final out = Map<String, dynamic>.from(_values);
    for (final f in widget.extension.configSchema) {
      if (f.type == 'int') {
        final parsed = int.tryParse(_ctrls[f.key]?.text.trim() ?? '');
        if (parsed != null) out[f.key] = parsed;
      } else if (f.type == 'string') {
        out[f.key] = _ctrls[f.key]?.text.trim() ?? '';
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);

    return AlertDialog(
      title: Text('${widget.extension.name} · ${t.extensionsConfigure}'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final f in widget.extension.configSchema) ...<Widget>[
                if (f.type == 'bool')
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(f.label),
                    subtitle: f.description.isNotEmpty
                        ? Text(
                            f.description,
                            style: TextStyle(fontSize: 12, color: p.textSecondary),
                          )
                        : null,
                    value: (_values[f.key] as bool?) ?? (f.defaultValue == true),
                    onChanged: (v) => setState(() => _values[f.key] = v),
                  )
                else if (f.type == 'select' && f.options.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: DropdownButtonFormField<String>(
                      initialValue:
                          f.options.contains(_values[f.key]?.toString())
                          ? _values[f.key].toString()
                          : f.options.first,
                      decoration: InputDecoration(
                        labelText: f.label,
                        helperText: f.description.isNotEmpty
                            ? f.description
                            : null,
                      ),
                      items: f.options
                          .map(
                            (opt) => DropdownMenuItem<String>(
                              value: opt,
                              child: Text(opt),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _values[f.key] = v);
                      },
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: TextField(
                      controller: _ctrls[f.key],
                      keyboardType: f.type == 'int'
                          ? TextInputType.number
                          : TextInputType.text,
                      decoration: InputDecoration(
                        labelText: f.label,
                        helperText: f.description.isNotEmpty
                            ? f.description
                            : null,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_collect()),
          child: Text(t.commonSave),
        ),
      ],
    );
  }
}
