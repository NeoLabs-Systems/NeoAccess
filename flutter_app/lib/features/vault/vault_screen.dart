import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:neolabs_flutter/neolabs_flutter.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../core/widgets.dart';

class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key, required this.controller});

  final NeoAccessController controller;

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  CredentialKind? _filterKind;

  Future<void> _openCreateDialog([VaultCredential? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final userCtrl = TextEditingController(text: existing?.username ?? '');
    final secretCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var kind = existing?.kind ?? CredentialKind.sshKey;
    String? error;
    var saving = false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final p = paletteOf(ctx);
          return Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      existing == null
                          ? 'Neuen Vault-Zugang anlegen'
                          : 'Vault-Zugang bearbeiten',
                      style: neoSectionTitleStyle(p).copyWith(fontSize: 18),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Secrets werden auf dem Server mit AES-256-GCM (secretbox) verschlüsselt gespeichert.',
                      style: TextStyle(fontSize: 13, color: p.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    if (existing == null) ...<Widget>[
                      Wrap(
                        spacing: 8,
                        children: CredentialKind.values.map((k) {
                          return ChoiceChip(
                            label: Text(k.label),
                            selected: kind == k,
                            onSelected: (_) => setLocal(() => kind = k),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Bezeichnung',
                        hintText: 'z.B. Homelab Root Key',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: userCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Standard-Benutzername (optional)',
                        hintText: 'root',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: secretCtrl,
                      obscureText: kind != CredentialKind.sshKey,
                      maxLines: kind == CredentialKind.sshKey ? 5 : 1,
                      style: kind == CredentialKind.sshKey
                          ? const TextStyle(
                              fontFamily: kNeoFontMono,
                              package: kNeoFontPackage,
                              fontSize: 12,
                            )
                          : null,
                      decoration: InputDecoration(
                        labelText: switch (kind) {
                          CredentialKind.sshKey =>
                            existing == null
                                ? 'Private Key (PEM / OpenSSH)'
                                : 'Neuer Private Key (leer lassen zum Behalten)',
                          CredentialKind.password =>
                            existing == null
                                ? 'Passwort'
                                : 'Neues Passwort (leer lassen zum Behalten)',
                          CredentialKind.apiToken =>
                            existing == null
                                ? 'API-Token'
                                : 'Neues API-Token (leer lassen zum Behalten)',
                        },
                      ),
                    ),
                    if (kind == CredentialKind.sshKey) ...<Widget>[
                      const SizedBox(height: 12),
                      TextField(
                        controller: passCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Key-Passphrase (optional)',
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notizen (optional)',
                      ),
                    ),
                    if (error != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(error!, style: TextStyle(color: p.danger, fontSize: 13)),
                    ],
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        TextButton(
                          onPressed: saving ? null : () => Navigator.of(ctx).pop(false),
                          child: const Text('Abbrechen'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: saving
                              ? null
                              : () async {
                                  if (nameCtrl.text.trim().isEmpty) {
                                    setLocal(() => error = 'Bezeichnung erforderlich.');
                                    return;
                                  }
                                  setLocal(() {
                                    saving = true;
                                    error = null;
                                  });
                                  try {
                                    final payload = <String, dynamic>{
                                      'name': nameCtrl.text.trim(),
                                      'kind': kind.value,
                                      'username': userCtrl.text.trim(),
                                      'notes': notesCtrl.text.trim(),
                                    };
                                    if (secretCtrl.text.isNotEmpty) {
                                      payload['secret'] = secretCtrl.text;
                                    }
                                    if (passCtrl.text.isNotEmpty) {
                                      payload['passphrase'] = passCtrl.text;
                                    }
                                    await widget.controller.saveCredential(
                                      id: existing?.id,
                                      payload: payload,
                                    );
                                    if (ctx.mounted) Navigator.of(ctx).pop(true);
                                  } catch (e) {
                                    setLocal(() {
                                      saving = false;
                                      error = e.toString();
                                    });
                                  }
                                },
                          child: const Text('Speichern'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    nameCtrl.dispose();
    userCtrl.dispose();
    secretCtrl.dispose();
    passCtrl.dispose();
    notesCtrl.dispose();
    if (saved == true && mounted) {
      showNeoToast(context, 'Vault-Zugang gespeichert.');
    }
  }

  Future<void> _openGenerateKeyDialog() async {
    final nameCtrl = TextEditingController(text: 'Homelab Ed25519');
    final userCtrl = TextEditingController(text: 'root');
    var busy = false;

    final generated = await showDialog<VaultCredential>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Ed25519 SSH-Key generieren'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Key-Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: userCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Standard-Benutzername',
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      setLocal(() => busy = true);
                      try {
                        final cred = await widget.controller.generateSshKey(
                          name: nameCtrl.text.trim(),
                          username: userCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(cred);
                      } catch (e) {
                        setLocal(() => busy = false);
                        if (ctx.mounted) {
                          showNeoToast(ctx, e.toString(), isError: true);
                        }
                      }
                    },
              child: const Text('Key erzeugen'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    userCtrl.dispose();

    if (generated != null && mounted) {
      showNeoToast(context, 'Ed25519 Key „${generated.name}“ erstellt.');
    }
  }

  Future<void> _deleteCredential(VaultCredential cred) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Zugang löschen?'),
        content: Text(
          '„${cred.name}“ wird dauerhaft aus dem Vault entfernt. Verknüpfte Server verlieren diesen Zugang.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Löschen'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.deleteCredential(cred.id);
      if (mounted) showNeoToast(context, 'Vault-Zugang gelöscht.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final creds = widget.controller.credentials.where((c) {
      return _filterKind == null || c.kind == _filterKind;
    }).toList();

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kNeoContentMaxWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 40),
          children: <Widget>[
            NeoAccessPageHeader(
              eyebrow: 'AES-256-GCM Verschlüsselt',
              title: 'Vault',
              subtitle:
                  'Wiederverwendbare SSH-Keys, Passwörter und API-Tokens – zentral verwaltet, nie im Klartext im Browser.',
              actions: <Widget>[
                OutlinedButton.icon(
                  onPressed: _openGenerateKeyDialog,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                  label: const Text('SSH-Key generieren'),
                ),
                FilledButton.icon(
                  onPressed: () => _openCreateDialog(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Zugang hinzufügen'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilterChip(
                  label: Text('Alle (${widget.controller.credentials.length})'),
                  selected: _filterKind == null,
                  onSelected: (_) => setState(() => _filterKind = null),
                ),
                for (final k in CredentialKind.values)
                  FilterChip(
                    label: Text(k.label),
                    selected: _filterKind == k,
                    onSelected: (sel) =>
                        setState(() => _filterKind = sel ? k : null),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            if (creds.isEmpty)
              NeoAccessEmptyState(
                icon: Icons.key_rounded,
                title: 'Vault ist noch leer',
                description:
                    'Generiere einen neuen Ed25519 SSH-Key mit einem Klick oder speichere bestehende Logins verschlüsselt im Vault.',
                action: FilledButton.icon(
                  onPressed: _openGenerateKeyDialog,
                  icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                  label: const Text('Ed25519 SSH-Key generieren'),
                ),
              )
            else
              Column(
                children: creds
                    .map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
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
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: p.accentMuted,
                                      borderRadius: BorderRadius.circular(
                                        NeoRadius.control,
                                      ),
                                    ),
                                    child: Icon(
                                      c.kind == CredentialKind.sshKey
                                          ? Icons.vpn_key_outlined
                                          : (c.kind == CredentialKind.apiToken
                                                ? Icons.token_outlined
                                                : Icons.password_rounded),
                                      size: 18,
                                      color: p.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          c.name,
                                          style: neoSectionTitleStyle(p),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          [
                                            c.kind.label,
                                            if (c.username.isNotEmpty)
                                              'User: ${c.username}',
                                          ].join(' · '),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: p.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (c.publicKey != null &&
                                      c.publicKey!.isNotEmpty)
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(text: c.publicKey!),
                                        );
                                        showNeoToast(
                                          context,
                                          'Public Key kopiert.',
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 15,
                                      ),
                                      label: const Text('Public Key'),
                                    ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    tooltip: 'Bearbeiten',
                                    onPressed: () => _openCreateDialog(c),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Löschen',
                                    onPressed: () => _deleteCredential(c),
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: p.danger,
                                    ),
                                  ),
                                ],
                              ),
                              if (c.fingerprint != null &&
                                  c.fingerprint!.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 10),
                                NeoSensitiveBlur(
                                  child: Text(
                                    c.fingerprint!,
                                    style: TextStyle(
                                      fontFamily: kNeoFontMono,
                                      package: kNeoFontPackage,
                                      fontSize: 11.5,
                                      color: p.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }
}
