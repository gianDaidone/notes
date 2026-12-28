import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_scope.dart';
import '../state/secret_clipboard.dart';
import '../widgets/dialogs.dart';
import '../widgets/group.dart';
import '../widgets/note_editor.dart';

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
  final _note = QuillController.basic();
  final _noteFocus = FocusNode();
  final _scroll = ScrollController();
  late String? _folderId = widget.folderId;
  List<Folder> _folders = const [];
  String? _siteError;
  late String _saved = _snapshot();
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
    _note.dispose();
    _noteFocus.dispose();
    _scroll.dispose();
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
        _note.document = switch (entry.note) {
          null => Document(),
          (text: _, delta: final delta?) => Document.fromJson(delta),
          (:final text, delta: null) => Document()..insert(0, text),
        };
      }
      _saved = _snapshot();
    });
  }

  /// Contenuto attuale, per sapere se uscendo si perderebbe qualcosa.
  String _snapshot() => jsonEncode([
    _siteName.text,
    _username.text,
    _password.text,
    _folderId,
    _note.document.toDelta().toJson(),
  ]);

  Future<void> _confirmExit() async {
    if (_saving) return;
    if (_snapshot() != _saved) {
      final discard = await confirmDelete(
        context,
        title: 'Uscire senza salvare?',
        message: 'Le modifiche a questa password andranno perse.',
        action: 'Esci',
      );
      if (!discard || !mounted) return;
    }
    Navigator.pop(context);
  }

  Future<void> _save() async {
    // Solo il sito è obbligatorio.
    final missing = _siteName.text.trim().isEmpty;
    setState(() => _siteError = missing ? 'Nome sito obbligatorio' : null);
    if (missing) {
      _scroll.jumpTo(0);
      return;
    }
    final noteText = _note.document.toPlainText().trim();
    final item = (
      siteName: _siteName.text,
      username: _username.text,
      password: _password.text,
      note: noteText.isEmpty
          ? null
          : (text: noteText, delta: _note.document.toDelta().toJson()),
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
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _confirmExit();
    },
    child: Scaffold(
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
          : SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Expanded(child: _form(context)),
                  // La formattazione serve solo mentre si scrive la nota.
                  ListenableBuilder(
                    listenable: _noteFocus,
                    builder: (context, _) => _noteFocus.hasFocus
                        ? FormatBar(controller: _note, withTitle: false)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
    ),
  );

  Widget _form(BuildContext context) {
    final folder = _folders.where((f) => f.id == _folderId).firstOrNull;
    return SingleChildScrollView(
      controller: _scroll,
      padding:
          const EdgeInsets.all(pagePadding) +
          EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Group(
            children: [
              _Field(
                controller: _siteName,
                label: 'Nome del sito',
                error: _siteError,
                capitalization: TextCapitalization.sentences,
                autofocus: !_isEdit,
              ),
              _Field(
                controller: _username,
                label: 'Username o email',
                keyboardType: TextInputType.emailAddress,
                isPrivate: true,
              ),
              _Field(
                controller: _password,
                label: 'Password',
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
            onTap: _noteFocus.requestFocus,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Note',
                    style: context.text.bodySmall!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  QuillEditor(
                    controller: _note,
                    focusNode: _noteFocus,
                    scrollController: _scroll,
                    config: QuillEditorConfig(
                      scrollable: false,
                      minHeight: 72,
                      placeholder: 'Scrivi quello che vuoi',
                      customStyles: noteStyles(context),
                    ),
                  ),
                ],
              ),
            ),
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
