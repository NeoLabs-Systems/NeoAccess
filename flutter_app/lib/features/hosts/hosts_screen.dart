import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';
import '../../l10n/gen/app_localizations.dart';
import 'host_editor_dialog.dart';
import 'host_stats_dialog.dart';

enum _HostSort { name, protocol }

class HostsScreen extends StatefulWidget {
  const HostsScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<HostsScreen> createState() => _HostsScreenState();
}

class _HostsScreenState extends State<HostsScreen> {
  final _searchCtrl = TextEditingController();
  HostCategory? _selectedCategory;
  _HostSort _sort = _HostSort.name;
  bool _compactList = false;
  final Set<String> _collapsedFolders = <String>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<HostItem> _filteredAndSortedHosts() {
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = widget.controller.hosts.where((h) {
      if (_selectedCategory != null && h.category != _selectedCategory) {
        return false;
      }
      if (q.isEmpty) return true;
      final groupName = widget.controller.groupById(h.groupId)?.name ?? '';
      return h.name.toLowerCase().contains(q) ||
          h.hostname.toLowerCase().contains(q) ||
          h.username.toLowerCase().contains(q) ||
          h.protocol.label.toLowerCase().contains(q) ||
          groupName.toLowerCase().contains(q) ||
          h.tags.any((tag) => tag.toLowerCase().contains(q));
    }).toList();

    list.sort((a, b) {
      if (_sort == _HostSort.protocol) {
        final cmp = a.protocol.label.compareTo(b.protocol.label);
        if (cmp != 0) return cmp;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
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

  List<HostProtocol> _availableProtocols(HostItem host) {
    final active = host.enabledProtocols.where((proto) {
      final extId = proto.requiredExtensionId;
      return extId == null || widget.controller.isExtensionEnabled(extId);
    }).toList();
    return active.isEmpty ? <HostProtocol>[host.protocol] : active;
  }

  Future<void> _connectHost(HostItem host) async {
    final protos = _availableProtocols(host);
    if (protos.length <= 1) {
      widget.controller.openHostSession(
        host,
        protocolOverride: protos.first,
      );
      return;
    }
    final picked = await showDialog<HostProtocol>(
      context: context,
      builder: (ctx) {
        final p = paletteOf(ctx);
        final t = AppL10n.of(ctx);
        return AlertDialog(
          title: Text('${t.commonConnect} · ${host.name}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < protos.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(protos[i]),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 14,
                      ),
                    ),
                    child: Row(
                      children: <Widget>[
                        ProtocolBadge(protocol: protos[i], compact: true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            protos[i].label,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: p.textMuted,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(t.commonCancel),
            ),
          ],
        );
      },
    );
    if (picked != null && mounted) {
      widget.controller.openHostSession(host, protocolOverride: picked);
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
    final hosts = _filteredAndSortedHosts();
    final groups = List<HostGroup>.from(widget.controller.groups)
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    // Organize hosts into sections: ungrouped servers first at the top,
    // followed by folders alphabetically below.
    final sections = <({String id, String title, bool isFolder, List<HostItem> items})>[];
    final knownGroupIds = groups.map((g) => g.id).toSet();
    final ungrouped = hosts
        .where((h) => h.groupId == null || !knownGroupIds.contains(h.groupId))
        .toList();
    if (ungrouped.isNotEmpty) {
      sections.add((
        id: '__ungrouped__',
        title: t.hostsUngrouped,
        isFolder: false,
        items: ungrouped,
      ));
    }
    for (final g in groups) {
      final items = hosts.where((h) => h.groupId == g.id).toList();
      if (items.isNotEmpty) {
        sections.add((id: g.id, title: g.name, isFolder: true, items: items));
      }
    }
    final showSectionHeaders =
        groups.isNotEmpty &&
        (sections.length > 1 || (sections.length == 1 && sections.first.isFolder));
    final isMobile = MediaQuery.sizeOf(context).width < NeoBreakpoints.mobile;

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
            const SizedBox(height: 20),
            // Unified toolbar: Search + Category Filter + Sort + View Mode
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
                        color: p.textMuted,
                        size: 18,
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
                SegmentedButton<HostCategory?>(
                  showSelectedIcon: false,
                  segments: <ButtonSegment<HostCategory?>>[
                    ButtonSegment<HostCategory?>(
                      value: null,
                      label: Text('${t.hostsFilterAll} (${widget.controller.hosts.length})'),
                    ),
                    ButtonSegment<HostCategory?>(
                      value: HostCategory.remote,
                      label: Text(t.hostsFilterRemote),
                    ),
                    ButtonSegment<HostCategory?>(
                      value: HostCategory.platform,
                      label: Text(t.hostsFilterPlatforms),
                    ),
                  ],
                  selected: <HostCategory?>{_selectedCategory},
                  onSelectionChanged: (s) =>
                      setState(() => _selectedCategory = s.first),
                ),
                SegmentedButton<_HostSort>(
                  showSelectedIcon: false,
                  segments: <ButtonSegment<_HostSort>>[
                    ButtonSegment<_HostSort>(
                      value: _HostSort.name,
                      label: Text(t.hostsSortName),
                    ),
                    ButtonSegment<_HostSort>(
                      value: _HostSort.protocol,
                      label: Text(t.hostsSortProtocol),
                    ),
                  ],
                  selected: <_HostSort>{_sort},
                  onSelectionChanged: (s) =>
                      setState(() => _sort = s.first),
                ),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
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
            const SizedBox(height: 22),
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
            else
              for (int idx = 0; idx < sections.length; idx++) ...<Widget>[
                if (idx > 0) const SizedBox(height: 24),
                if (showSectionHeaders) ...<Widget>[
                  _FolderHeader(
                    title: sections[idx].title,
                    count: sections[idx].items.length,
                    isFolder: sections[idx].isFolder,
                    collapsed: _collapsedFolders.contains(sections[idx].id),
                    onToggle: () => setState(() {
                      final id = sections[idx].id;
                      if (_collapsedFolders.contains(id)) {
                        _collapsedFolders.remove(id);
                      } else {
                        _collapsedFolders.add(id);
                      }
                    }),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!_collapsedFolders.contains(sections[idx].id))
                  if (_compactList)
                    _HostListView(
                      hosts: sections[idx].items,
                      controller: widget.controller,
                      onConnect: _connectHost,
                      onStats: (h) => showHostStatsDialog(
                        context,
                        controller: widget.controller,
                        host: h,
                      ),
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
                        const cardHeight = 180.0;
                        final itemWidth =
                            (constraints.maxWidth - gap * (cols - 1)) / cols;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: sections[idx].items
                              .map(
                                (h) => SizedBox(
                                  width: itemWidth,
                                  height: cardHeight,
                                  child: _HostCard(
                                    host: h,
                                    controller: widget.controller,
                                    onConnect: () => _connectHost(h),
                                    onStats: () => showHostStatsDialog(
                                      context,
                                      controller: widget.controller,
                                      host: h,
                                    ),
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
          ],
        ),
      ),
    );
  }
}

class _FolderHeader extends StatelessWidget {
  const _FolderHeader({
    required this.title,
    required this.count,
    required this.isFolder,
    required this.collapsed,
    required this.onToggle,
  });

  final String title;
  final int count;
  final bool isFolder;
  final bool collapsed;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(NeoRadius.control),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          children: <Widget>[
            Icon(
              collapsed
                  ? Icons.chevron_right_rounded
                  : Icons.expand_more_rounded,
              size: 18,
              color: p.textMuted,
            ),
            const SizedBox(width: 6),
            Icon(
              isFolder ? Icons.folder_outlined : Icons.dns_outlined,
              size: 16,
              color: isFolder ? p.accent : p.textMuted,
            ),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: p.bgTertiary,
                borderRadius: BorderRadius.circular(NeoRadius.pill),
                border: Border.all(color: p.border),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontFamily: kNeoFontMono,
                  package: kNeoFontPackage,
                  fontSize: 11,
                  color: p.textMuted,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Divider(height: 1, color: p.border)),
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
    required this.onConnect,
    required this.onStats,
    required this.onEdit,
    required this.onDelete,
  });

  final HostItem host;
  final NeoAccessController controller;
  final VoidCallback onConnect;
  final VoidCallback onStats;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final t = AppL10n.of(context);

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
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    for (final proto in host.enabledProtocols.where(
                      (p) =>
                          p.requiredExtensionId == null ||
                          controller.isExtensionEnabled(p.requiredExtensionId!),
                    ))
                      ProtocolBadge(protocol: proto, compact: true),
                    _LiveStatusBadge(
                      result: controller.testResultFor(host.id),
                    ),
                  ],
                ),
              ),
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
                    if (v == 'stats') onStats();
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
                      value: 'stats',
                      child: Text(t.hostsServerStats),
                    ),
                    PopupMenuItem(value: 'edit', child: Text(t.commonEdit)),
                    PopupMenuItem(value: 'delete', child: Text(t.commonDelete)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
          const Spacer(),
          Row(
            children: <Widget>[
              if (controller.testResultFor(host.id)?.reachable == false &&
                  controller.canWakeHost(host)) ...<Widget>[
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () async {
                      try {
                        await controller.wakeHost(host);
                        if (context.mounted) {
                          showNeoToast(context, t.hostsWakeSent(host.name));
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showNeoToast(context, e.toString(), isError: true);
                        }
                      }
                    },
                    icon: const Icon(Icons.power_settings_new_rounded, size: 17),
                    label: Text(t.hostsWakeButton),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  tooltip: t.commonConnect,
                  onPressed: onConnect,
                  icon: const Icon(Icons.play_arrow_rounded, size: 17),
                ),
              ] else
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onConnect,
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: Text(t.commonConnect),
                  ),
                ),
              const SizedBox(width: 8),
              IconButton.outlined(
                tooltip: t.hostsServerStats,
                onPressed: onStats,
                icon: const Icon(Icons.monitor_heart_outlined, size: 17),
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
    required this.onConnect,
    required this.onStats,
    required this.onEdit,
    required this.onDelete,
  });

  final List<HostItem> hosts;
  final NeoAccessController controller;
  final ValueChanged<HostItem> onConnect;
  final ValueChanged<HostItem> onStats;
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
              title: Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      hosts[i].name,
                      style: neoSectionTitleStyle(p),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _LiveStatusBadge(
                    result: controller.testResultFor(hosts[i].id),
                  ),
                ],
              ),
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
                  if (controller.testResultFor(hosts[i].id)?.reachable ==
                          false &&
                      controller.canWakeHost(hosts[i])) ...<Widget>[
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        try {
                          await controller.wakeHost(hosts[i]);
                          if (context.mounted) {
                            showNeoToast(
                              context,
                              t.hostsWakeSent(hosts[i].name),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            showNeoToast(context, e.toString(), isError: true);
                          }
                        }
                      },
                      icon: const Icon(
                        Icons.power_settings_new_rounded,
                        size: 16,
                      ),
                      label: Text(t.hostsWakeButton),
                    ),
                    const SizedBox(width: 6),
                  ],
                  FilledButton(
                    onPressed: () => onConnect(hosts[i]),
                    child: Text(t.commonConnect),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: t.hostsServerStats,
                    onPressed: () => onStats(hosts[i]),
                    icon: const Icon(Icons.monitor_heart_outlined, size: 18),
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

class _LiveStatusBadge extends StatelessWidget {
  const _LiveStatusBadge({required this.result});

  final HostTestResult? result;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    if (result == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.textMuted.withValues(alpha: 0.45),
            ),
          ),
        ],
      );
    }
    final online = result!.reachable;
    final color = online ? p.success : p.danger;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(NeoRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            online ? 'Online' : 'Offline',
            style: TextStyle(
              fontFamily: kNeoFontSans,
              package: kNeoFontPackage,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
