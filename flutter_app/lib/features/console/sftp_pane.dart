import 'package:material_ui/material_ui.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

class _SftpEntry {
  const _SftpEntry({
    required this.name,
    required this.path,
    required this.isDir,
    required this.size,
    required this.mode,
    required this.modTime,
  });

  final String name;
  final String path;
  final bool isDir;
  final int size;
  final String mode;
  final String modTime;

  factory _SftpEntry.fromJson(Map<String, dynamic> j) => _SftpEntry(
    name: (j['name'] as String?) ?? '',
    path: (j['path'] as String?) ?? '',
    isDir: j['isDir'] == true,
    size: (j['size'] as num?)?.toInt() ?? 0,
    mode: (j['mode'] as String?) ?? '',
    modTime: (j['modTime'] as String?) ?? '',
  );
}

/// Native Console tab pane for SFTP file browsing and inline file editing.
/// Enabled when the `sftp-manager` extension is active.
class SftpPane extends StatefulWidget {
  const SftpPane({
    super.key,
    required this.controller,
    required this.host,
  });

  final NeoAccessController controller;
  final HostItem host;

  @override
  State<SftpPane> createState() => _SftpPaneState();
}

class _SftpPaneState extends State<SftpPane> {
  String _currentPath = '';
  String _parentPath = '/';
  bool _showHidden = false;
  bool _loading = true;
  String? _error;
  List<_SftpEntry> _entries = const [];

  String? _editingPath;
  final TextEditingController _editorCtrl = TextEditingController();
  bool _loadingFile = false;
  bool _savingFile = false;

  @override
  void initState() {
    super.initState();
    _loadDir();
  }

  @override
  void dispose() {
    _editorCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDir([String? nextPath]) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.controller.api.sftpList(
        widget.host.id,
        path: nextPath ?? _currentPath,
        showHidden: _showHidden,
      );
      if (!mounted) return;
      final list = ((data['entries'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(_SftpEntry.fromJson)
          .toList();
      setState(() {
        _currentPath = (data['path'] as String?) ?? '/';
        _parentPath = (data['parent'] as String?) ?? '/';
        _entries = list;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is NeoApiException ? e.message : '$e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openFile(_SftpEntry entry) async {
    setState(() {
      _loadingFile = true;
      _editingPath = entry.path;
    });
    try {
      final data = await widget.controller.api.sftpRead(
        widget.host.id,
        entry.path,
      );
      if (mounted) {
        _editorCtrl.text = (data['content'] as String?) ?? '';
      }
    } catch (e) {
      if (mounted) {
        setState(() => _editingPath = null);
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  Future<void> _saveFile() async {
    final path = _editingPath;
    if (path == null) return;
    setState(() => _savingFile = true);
    try {
      await widget.controller.api.sftpWrite(
        widget.host.id,
        path,
        _editorCtrl.text,
      );
      if (mounted) {
        showNeoToast(context, 'Saved $path');
        _loadDir(_currentPath);
      }
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _savingFile = false);
    }
  }

  Future<void> _createFolder() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New folder'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Folder name'),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || name.contains('/')) return;
    final full = _currentPath == '/' ? '/$name' : '$_currentPath/$name';
    try {
      await widget.controller.api.sftpMkdir(widget.host.id, full);
      if (mounted) _loadDir(_currentPath);
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    }
  }

  Future<void> _deleteEntry(_SftpEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${entry.name}?'),
        content: Text(
          'This will permanently remove ${entry.path} on ${widget.host.name}.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.controller.api.sftpDelete(widget.host.id, entry.path);
      if (_editingPath == entry.path) _editingPath = null;
      if (mounted) _loadDir(_currentPath);
    } catch (e) {
      if (mounted) {
        showNeoToast(
          context,
          e is NeoApiException ? e.message : '$e',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Path & action toolbar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: p.bgSecondary,
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: Row(
            children: <Widget>[
              ProtocolBadge(protocol: HostProtocol.sftp, compact: true),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Up',
                onPressed: _loading || _currentPath == '/'
                    ? null
                    : () => _loadDir(_parentPath),
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: p.bgTertiary,
                    borderRadius: BorderRadius.circular(NeoRadius.control),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    _currentPath.isEmpty ? '~' : _currentPath,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kNeoFontMono,
                      package: kNeoFontPackage,
                      fontSize: 12.5,
                      color: p.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: const Text('Hidden'),
                selected: _showHidden,
                onSelected: (v) {
                  setState(() => _showHidden = v);
                  _loadDir(_currentPath);
                },
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _loading ? null : _createFolder,
                icon: const Icon(Icons.create_new_folder_outlined, size: 16),
                label: const Text('New folder'),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: () => widget.controller.openHostSession(
                  widget.host,
                  protocolOverride: HostProtocol.ssh,
                ),
                icon: const Icon(Icons.terminal_rounded, size: 16),
                label: const Text('SSH'),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loading ? null : () => _loadDir(_currentPath),
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            children: <Widget>[
              Expanded(
                flex: _editingPath != null ? 5 : 10,
                child: _buildFileList(p),
              ),
              if (_editingPath != null) ...<Widget>[
                VerticalDivider(width: 1, color: p.border),
                Expanded(flex: 6, child: _buildEditorPane(p)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFileList(NeoLabsPalette p) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: NeoAccessEmptyState(
            icon: Icons.folder_off_outlined,
            title: 'SFTP connection failed',
            description: _error!,
            action: OutlinedButton.icon(
              onPressed: () => _loadDir(_currentPath),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Retry'),
            ),
          ),
        ),
      );
    }
    if (_entries.isEmpty) {
      return const Center(
        child: NeoAccessEmptyState(
          icon: Icons.folder_open_outlined,
          title: 'Empty directory',
          description: 'This folder contains no visible files.',
        ),
      );
    }
    return ListView.separated(
      itemCount: _entries.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
      itemBuilder: (context, index) {
        final item = _entries[index];
        final isSelected = _editingPath == item.path;
        return ListTile(
          dense: true,
          selected: isSelected,
          leading: Icon(
            item.isDir ? Icons.folder_rounded : Icons.description_outlined,
            size: 19,
            color: item.isDir ? p.accent : p.textMuted,
          ),
          title: Text(
            item.name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: item.isDir ? FontWeight.w600 : FontWeight.w400,
              color: p.textPrimary,
            ),
          ),
          subtitle: Text(
            '${item.mode} · ${item.isDir ? 'dir' : _formatBytes(item.size)}',
            style: TextStyle(
              fontFamily: kNeoFontMono,
              package: kNeoFontPackage,
              fontSize: 11.5,
              color: p.textMuted,
            ),
          ),
          onTap: () => item.isDir ? _loadDir(item.path) : _openFile(item),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (!item.isDir)
                IconButton(
                  tooltip: 'Edit',
                  onPressed: () => _openFile(item),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () => _deleteEntry(item),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 17,
                  color: p.danger,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEditorPane(NeoLabsPalette p) {
    return Container(
      color: p.bgPrimary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: p.bgSecondary,
              border: Border(bottom: BorderSide(color: p.border)),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _editingPath ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: kNeoFontMono,
                      package: kNeoFontPackage,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.textPrimary,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _savingFile || _loadingFile ? null : _saveFile,
                  icon: _savingFile
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined, size: 16),
                  label: const Text('Save'),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Close editor',
                  onPressed: () => setState(() => _editingPath = null),
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loadingFile
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.all(14),
                    child: TextField(
                      controller: _editorCtrl,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(
                        fontFamily: kNeoFontMono,
                        package: kNeoFontPackage,
                        fontSize: 12.5,
                        color: p.textPrimary,
                        height: 1.45,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        filled: false,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
