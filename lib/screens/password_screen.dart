import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/validators.dart';
import '../data/models.dart';
import '../state/app_scope.dart';
import '../state/secret_clipboard.dart';
import '../widgets/dialogs.dart';
import '../widgets/group.dart';

/// Creazione e modifica di una password.
class PasswordScreen extends StatefulWidget {
  const PasswordScreen.add({super.key, required String this.folderId})
    : entryId = null;

  const PasswordScreen.edit({super.key, required String this.entryId})
    : folderId = null;

  final String? entryId;
  final String? folderId;

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  late final _vault = AppScope.of(context).vault;
  final _siteName = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  late String? _folderId = widget.folderId;
  List<Folder> _folders = const [];
  EntryErrors _errors = (siteName: null, username: null, password: null);
  bool _loading = true;
  bool _missing = false;
  bool _saving = false;
  bool _visible = false;

  bool get _isEdit => widget.entryId != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _siteName.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final folders = await _vault.folders();
    final entry = _isEdit ? await _vault.entry(widget.entryId!) : null;
    if (!mounted) return;
    setState(() {
      _folders = folders;
      _loading = false;
      _missing = _isEdit && entry == null;
      if (entry != null) {
        _siteName.text = entry.siteName;
        _username.text = entry.username;
        _password.text = entry.password;
        _folderId = entry.folderId;
      }
    });
  }

  Future<void> _save() async {
    final errors = validateEntry(
      siteName: _siteName.text,
      username: _username.text,
      password: _password.text,
    );
    setState(() => _errors = errors);
    if (errors != (siteName: null, username: null, password: null)) return;
    final item = (
      siteName: _siteName.text,
      username: _username.text,
      password: _password.text,
    );
    await _run(
      () => _isEdit
          ? _vault.updateEntry(widget.entryId!, item, _folderId!)
          : _vault.addEntries([item], _folderId!),
      'Password non salvata. Riprova.',
    );
  }

  Future<void> _delete() async {
    final confirmed = await confirmDelete(
      context,
      title: 'Eliminare la password?',
      message: 'I dati di "${_siteName.text}" non si potranno recuperare.',
    );
    if (!confirmed || !mounted) return;
    await _run(
      () => _vault.deleteEntry(widget.entryId!),
      'Password non eliminata. Riprova.',
    );
  }

  /// Esegue l'operazione e chiude la schermata, o mostra l'errore.
  Future<void> _run(Future<void> Function() action, String onError) async {
    setState(() => _saving = true);
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showSnack(context, onError);
    }
  }

  Future<void> _copy() async {
    await copySecret(_password.text);
    if (mounted) {
      showSnack(context, 'Password copiata. Sparirà dagli appunti tra 30 s.');
    }
  }

  Future<void> _pickFolder() async {
    final choice = await pickFolder(
      context,
      title: 'Cartella',
      folders: _folders,
      selected: (id: _folderId),
    );
    if (choice != null && mounted) setState(() => _folderId = choice.id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_isEdit ? 'Password' : 'Nuova password'),
      actions: [
        if (_isEdit && !_loading && !_missing)
          IconButton(
            tooltip: 'Elimina',
            onPressed: _saving ? null : _delete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        const SizedBox(width: 4),
      ],
    ),
    body: _loading
        ? const SizedBox.shrink()
        : _missing
        ? const Center(child: Text('Questa password non esiste più.'))
        : SafeArea(child: _form(context)),
  );

  Widget _form(BuildContext context) {
    final folder = _folders.where((f) => f.id == _folderId).firstOrNull;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Group(
            children: [
              _Field(
                controller: _siteName,
                label: 'Nome del sito',
                error: _errors.siteName,
                capitalization: TextCapitalization.sentences,
                autofocus: !_isEdit,
              ),
              _Field(
                controller: _username,
                label: 'Username o email',
                error: _errors.username,
                keyboardType: TextInputType.emailAddress,
                isPrivate: true,
              ),
              _Field(
                controller: _password,
                label: 'Password',
                error: _errors.password,
                keyboardType: _visible ? TextInputType.visiblePassword : null,
                obscure: !_visible,
                isPrivate: true,
                isLast: true,
                actions: [
                  IconButton(
                    tooltip: _visible ? 'Nascondi password' : 'Mostra password',
                    onPressed: () => setState(() => _visible = !_visible),
                    icon: Icon(
                      _visible
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _password,
                    builder: (context, value, _) => IconButton(
                      tooltip: 'Copia password',
                      color: context.colors.primary,
                      onPressed: value.text.isEmpty ? null : _copy,
                      icon: const Icon(Icons.content_copy_rounded),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Segment(
            onTap: _pickFolder,
            child: ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(folder?.name ?? 'Scegli una cartella'),
              trailing: const Icon(Icons.unfold_more_rounded),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving || folder == null ? null : _save,
            child: Text(_isEdit ? 'Salva modifiche' : 'Salva password'),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.error,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
    this.obscure = false,
    this.isPrivate = false,
    this.autofocus = false,
    this.isLast = false,
    this.actions = const [],
  });

  final TextEditingController controller;
  final String label;
  final String? error;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final bool obscure;

  /// Niente correzione, suggerimenti o apprendimento della tastiera.
  final bool isPrivate;
  final bool autofocus;
  final bool isLast;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboardType,
            textCapitalization: capitalization,
            autocorrect: !isPrivate,
            enableSuggestions: !isPrivate,
            enableIMEPersonalizedLearning: !isPrivate,
            autofocus: autofocus,
            textInputAction: isLast
                ? TextInputAction.done
                : TextInputAction.next,
            style: context.text.bodyLarge,
            decoration: InputDecoration(
              border: InputBorder.none,
              labelText: label,
              errorText: error,
            ),
          ),
        ),
        ...actions,
      ],
    ),
  );
}
