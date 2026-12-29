import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import 'host_editor_dialog.dart';

class HostsScreen extends StatefulWidget {
  const HostsScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<HostsScreen> createState() => _HostsScreenState();
}

class _HostsScreenState extends State<HostsScreen> {
  final _searchCtrl = TextEditingController();
  String? _selectedGroupId;
  HostCategory? _selectedCategory;
  bool _compactList = false;
  final Set<String> _testingIds = <String>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<HostItem> _filteredHosts() {
    final q = _searchCtrl.text.trim().toLowerCase();
    return widget.controller.hosts.where((h) {
      if (_selectedGroupId != null && h.groupId != _selectedGroupId) {
        return false;
      }
      if (_selectedCategory != null && h.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      return h.name.toLowerCase().contains(q) ||
          h.hostname.toLowerCase().contains(q) ||
          h.username.toLowerCase().contains(q) ||
          h.protocol.label.toLowerCase().contains(q) ||
          h.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  Future<void> _openEditor([HostItem? host]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => HostEditorDialog(
        controller: widget.controller,
        existing: host,
      ),
    );
    if (saved == true && mounted) {
      showNeoToast(context, AppL10n.of(context).commonSave);
    }
  }

  Future<void> _createGroup() async {
    final t = AppL10n.of(context);
    final ctrl = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.hostsNewGroup),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: t.hostsGroupName,
            hintText: 'Homelab, Production',
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text(t.commonCreate),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (created != null && created.isNotEmpty) {
      try {
        await widget.controller.createGroup(created);
        if (mounted) showNeoToast(context, created);
      } catch (e) {
        if (mounted) showNeoToast(context, e.toString(), isError: true);
      }
    }
  }

  Future<void> _testHost(HostItem host) async {
    final t = AppL10n.of(context);
    setState(() => _testingIds.add(host.id));
    try {
      final res = await widget.controller.testHostConnection(host.id);
      if (mounted) {
        showNeoToast(
          context,
          res.reachable
              ? '${host.name}: ${t.hostsTestOk(res.latencyMs)}'
              : '${host.name}: ${res.error ?? t.hostsTestFailed}',
          isError: !res.reachable,
        );
      }
    } catch (e) {
      if (mounted) showNeoToast(context, e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _testingIds.remove(host.id));
    }
  }

  Future<void> _deleteHost(HostItem host) async {
    final t = AppL10n.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.hostsDeleteConfirmTitle),
        content: Text(t.hostsDeleteConfirmBody(host.name)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(t.commonDelete),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await widget.controller.deleteHost(host.id);
      if (mounted) showNeoToast(context, t.commonDelete);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final hosts = _filteredHosts();
    final groups = widget.controller.groups;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kNeoContentMaxWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 40),
          children: <Widget>[
            NeoAccessPageHeader(
              eyebrow: t.appTitle,
              title: t.hostsTitle,
              subtitle: t.hostsSubtitle,
              actions: <Widget>[
                OutlinedButton.icon(
                  onPressed: _createGroup,
                  icon: const Icon(Icons.create_new_folder_outlined, size: 17),
                  label: Text(t.hostsNewGroup),
                ),
                FilledButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(t.hostsAddServer),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: p.textMuted,
                        size: 19,
                      ),
                      hintText: t.commonSearch,
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded, size: 17),
                            )
                          : null,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SegmentedButton<bool>(
                  segments: const <ButtonSegment<bool>>[
                    ButtonSegment<bool>(
                      value: false,
                      icon: Icon(Icons.grid_view_rounded, size: 16),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      icon: Icon(Icons.view_list_rounded, size: 16),
                    ),
                  ],
                  selected: <bool>{_compactList},
                  onSelectionChanged: (s) =>
                      setState(() => _compactList = s.first),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilterChip(
                  label: Text('${t.hostsFilterAll} (${widget.controller.hosts.length})'),
                  selected:
                      _selectedGroupId == null && _selectedCategory == null,
                  onSelected: (_) => setState(() {
                    _selectedGroupId = null;
                    _selectedCategory = null;
                  }),
                ),
                FilterChip(
                  label: Text(t.hostsFilterRemote),
                  selected: _selectedCategory == HostCategory.remote,
                  onSelected: (sel) => setState(
                    () => _selectedCategory = sel ? HostCategory.remote : null,
                  ),
                ),
                FilterChip(
                  label: Text(t.hostsFilterPlatforms),
                  selected: _selectedCategory == HostCategory.platform,
                  onSelected: (sel) => setState(
                    () =>
                        _selectedCategory = sel ? HostCategory.platform : null,
                  ),
                ),
                for (final g in groups)
                  FilterChip(
                    avatar: Icon(
                      Icons.folder_outlined,
                      size: 15,
                      color: p.textSecondary,
                    ),
                    label: Text(g.name),
                    selected: _selectedGroupId == g.id,
                    onSelected: (sel) =>
                        setState(() => _selectedGroupId = sel ? g.id : null),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (hosts.isEmpty)
              NeoAccessEmptyState(
                icon: Icons.dns_outlined,
                title: widget.controller.hosts.isEmpty
                    ? t.hostsEmptyTitle
                    : t.hostsNoMatches,
                description: t.hostsEmptyDescription,
                action: widget.controller.hosts.isEmpty
                    ? FilledButton.icon(
                        onPressed: () => _openEditor(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(t.hostsAddServer),
                      )
                    : null,
              )
            else if (_compactList)
              _HostListView(
                hosts: hosts,
                controller: widget.controller,
                testingIds: _testingIds,
                onConnect: widget.controller.openHostSession,
                onTest: _testHost,
                onEdit: _openEditor,
                onDelete: _deleteHost,
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 960
                      ? 3
                      : (constraints.maxWidth >= 600 ? 2 : 1);
                  const gap = 14.0;
                  const cardHeight = 204.0;
                  final itemWidth =
                      (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: hosts
                        .map(
                          (h) => SizedBox(
                            width: itemWidth,
                            height: cardHeight,
                            child: _HostCard(
                              host: h,
                              controller: widget.controller,
                              testing: _testingIds.contains(h.id),
                              onConnect: () =>
                                  widget.controller.openHostSession(h),
                              onTest: () => _testHost(h),
                              onEdit: () => _openEditor(h),
                              onDelete: () => _deleteHost(h),
                            ),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _HostCard extends StatelessWidget {
  const _HostCard({
    required this.host,
    required this.controller,
    required this.testing,
    required this.onConnect,
    required this.onTest,
    required this.onEdit,
    required this.onDelete,
  });

  final HostItem host;
  final NeoAccessController controller;
  final bool testing;
  final VoidCallback onConnect;
  final VoidCallback onTest;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    final group = controller.groupById(host.groupId);
    final testRes = controller.testResultFor(host.id);

    final chips = <Widget>[
      if (group != null) _MetaTag(icon: Icons.folder_outlined, label: group.name),
      if (host.authType != HostAuthType.none)
        _MetaTag(
          icon: host.authType == HostAuthType.sshKey
              ? Icons.vpn_key_outlined
              : Icons.lock_outline_rounded,
          label: switch (host.authType) {
            HostAuthType.password => t.hostEditorAuthPassword,
            HostAuthType.sshKey => t.hostEditorAuthKey,
            HostAuthType.apiToken => t.hostEditorAuthToken,
            HostAuthType.none => t.hostEditorAuthNone,
          },
        ),
      for (final tag in host.tags.take(2)) _MetaTag(label: '#$tag'),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(NeoRadius.card),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              ProtocolBadge(protocol: host.protocol, compact: true),
              const SizedBox(width: 8),
              if (testRes != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: testRes.reachable ? p.success : p.danger,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      testRes.reachable ? '${testRes.latencyMs}ms' : 'offline',
                      style: TextStyle(
                        fontFamily: kNeoFontMono,
                        package: kNeoFontPackage,
                        fontSize: 11,
                        color: testRes.reachable ? p.success : p.danger,
                      ),
                    ),
                  ],
                ),
              const Spacer(),
              SizedBox(
                width: 28,
                height: 28,
                child: PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.more_horiz_rounded,
                    size: 18,
                    color: p.textMuted,
                  ),
                  onSelected: (v) {
                    if (v == 'ssh') {
                      controller.openHostSession(
                        host,
                        protocolOverride: HostProtocol.ssh,
                      );
                    }
                    if (v == 'test') onTest();
                    if (v == 'edit') onEdit();
                    if (v == 'delete') onDelete();
                  },
                  itemBuilder: (_) => <PopupMenuEntry<String>>[
                    if (host.protocol == HostProtocol.proxmox)
                      PopupMenuItem(
                        value: 'ssh',
                        child: Text(t.proxmoxOpenSsh),
                      ),
                    PopupMenuItem(
                      value: 'test',
                      child: Text(t.hostEditorTestConnection),
                    ),
                    PopupMenuItem(value: 'edit', child: Text(t.commonEdit)),
                    PopupMenuItem(value: 'delete', child: Text(t.commonDelete)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            host.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: neoSectionTitleStyle(p).copyWith(fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            host.addressDisplay,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: kNeoFontMono,
              package: kNeoFontPackage,
              fontSize: 12.5,
              color: p.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 24,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: chips.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) => chips[i],
            ),
          ),
          const Spacer(),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: onConnect,
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                  label: Text(t.commonConnect),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: t.hostEditorTestConnection,
                onPressed: testing ? null : onTest,
                icon: testing
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.network_check_rounded, size: 17),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HostListView extends StatelessWidget {
  const _HostListView({
    required this.hosts,
    required this.controller,
    required this.testingIds,
    required this.onConnect,
    required this.onTest,
    required this.onEdit,
    required this.onDelete,
  });

  final List<HostItem> hosts;
  final NeoAccessController controller;
  final Set<String> testingIds;
  final ValueChanged<HostItem> onConnect;
  final ValueChanged<HostItem> onTest;
  final ValueChanged<HostItem> onEdit;
  final ValueChanged<HostItem> onDelete;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.bgCard,
        borderRadius: BorderRadius.circular(NeoRadius.card),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: <Widget>[
          for (int i = 0; i < hosts.length; i++) ...<Widget>[
            if (i > 0) Divider(height: 1, color: p.border),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: ProtocolBadge(protocol: hosts[i].protocol, compact: true),
              title: Text(hosts[i].name, style: neoSectionTitleStyle(p)),
              subtitle: Text(
                hosts[i].addressDisplay,
                style: TextStyle(
                  fontFamily: kNeoFontMono,
                  package: kNeoFontPackage,
                  fontSize: 12,
                  color: p.textSecondary,
                ),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  FilledButton(
                    onPressed: () => onConnect(hosts[i]),
                    child: Text(t.commonConnect),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: t.commonTest,
                    onPressed: testingIds.contains(hosts[i].id)
                        ? null
                        : () => onTest(hosts[i]),
                    icon: const Icon(Icons.network_check_rounded, size: 18),
                  ),
                  IconButton(
                    tooltip: t.commonEdit,
                    onPressed: () => onEdit(hosts[i]),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                  IconButton(
                    tooltip: t.commonDelete,
                    onPressed: () => onDelete(hosts[i]),
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: p.danger,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaTag extends StatelessWidget {
  const _MetaTag({this.icon, required this.label});

  final IconData? icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: p.bgTertiary,
        borderRadius: BorderRadius.circular(NeoRadius.tag),
        border: Border.all(color: p.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 12, color: p.textMuted),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: kNeoFontSans,
              package: kNeoFontPackage,
              fontSize: 11.5,
              color: p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
