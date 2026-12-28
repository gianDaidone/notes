import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_scope.dart';
import '../widgets/add_menu.dart';
import '../widgets/content_list.dart';
import '../widgets/search_pill.dart';
import 'bulk_add_screen.dart';
import 'folder_actions.dart';
import 'note_screen.dart';
import 'password_screen.dart';

class FolderScreen extends StatefulWidget {
  const FolderScreen({super.key, required this.folder});

  final Folder folder;

  @override
  State<FolderScreen> createState() => _FolderScreenState();
}

class _FolderScreenState extends State<FolderScreen> {
  late final _vault = AppScope.of(context).vault;
  late Folder _folder = widget.folder;
  final _search = TextEditingController();
  bool _loaded = false;
  int _request = 0;
  String _query = '';
  List<Entry> _entries = const [];
  List<Note> _notes = const [];

  @override
  void initState() {
    super.initState();
    _vault.addListener(_load);
    _search.addListener(_onSearch);
    _load();
  }

  @override
  void dispose() {
    _vault.removeListener(_load);
    _search.dispose();
    super.dispose();
  }

  void _onSearch() {
    if (_search.text.trim() != _query) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    final id = _folder.id;
    final query = _query = _search.text.trim();
    final folders = await _vault.folders();
    final entries = await _vault.entries(folderId: id, query: query);
    final notes = await _vault.notesIn(id, query: query);
    if (!mounted || request != _request) return;
    setState(() {
      _loaded = true;
      _folder = folders.where((f) => f.id == id).firstOrNull ?? _folder;
      _entries = entries;
      _notes = notes;
    });
  }

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _delete() async {
    final navigator = Navigator.of(context);
    if (await deleteFolder(context, _folder) && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_folder.name),
      actions: [
        PopupMenuButton<VoidCallback>(
          tooltip: 'Altre azioni',
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: () => renameFolder(context, _folder),
              child: const Text('Rinomina'),
            ),
            PopupMenuItem(value: _delete, child: const Text('Elimina')),
          ],
        ),
      ],
    ),
    floatingActionButton: AddMenuButton(
      actions: [
        (
          icon: Icons.playlist_add_rounded,
          label: 'Più password insieme',
          onTap: () => _push(BulkAddScreen(folder: _folder)),
        ),
        (
          icon: Icons.edit_note_rounded,
          label: 'Nota',
          onTap: () => _push(NoteScreen(folderId: _folder.id)),
        ),
        (
          icon: Icons.key_rounded,
          label: 'Password',
          onTap: () => _push(PasswordScreen.add(folderId: _folder.id)),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 8),
          child: SearchPill(controller: _search, hint: 'Cerca nella cartella'),
        ),
        Expanded(
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              if (_loaded && _entries.isEmpty && _notes.isEmpty)
                _query.isEmpty
                    ? const EmptyMessage(
                        title: 'La cartella è vuota',
                        message:
                            'Tocca + per aggiungere una password, una nota o '
                            'più password insieme.',
                      )
                    : EmptyMessage(
                        title: 'Nessun risultato',
                        message:
                            'Niente corrisponde a "$_query" in questa '
                            'cartella.',
                      ),
              if (_entries.isNotEmpty)
                PasswordGroup(
                  entries: _entries,
                  onTap: (e) => _push(PasswordScreen.edit(entryId: e.id)),
                ),
              if (_notes.isNotEmpty)
                NoteGroup(
                  notes: _notes,
                  onTap: (n) => _push(NoteScreen(note: n)),
                ),
              const SliverPadding(padding: EdgeInsets.only(bottom: 96)),
            ],
          ),
        ),
      ],
    ),
  );
}
