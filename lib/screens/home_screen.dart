import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/models.dart';
import '../state/app_scope.dart';
import '../widgets/add_menu.dart';
import '../widgets/content_list.dart';
import '../widgets/dialogs.dart';
import '../widgets/group.dart';
import '../widgets/search_pill.dart';
import 'backup_actions.dart';
import 'folder_actions.dart';
import 'folder_screen.dart';
import 'note_screen.dart';
import 'password_screen.dart';
import 'settings_screen.dart';

/// Cartelle e note sciolte; con una ricerca, risultati da tutta l'app.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _vault = AppScope.of(context).vault;
  final _search = TextEditingController();
  bool _loaded = false;
  int _request = 0;
  String _query = '';
  List<Folder> _folders = const [];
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
    final query = _query = _search.text.trim();
    final folders = await _vault.folders();
    final entries = query.isEmpty
        ? const <Entry>[]
        : await _vault.entries(query: query);
    final notes = query.isEmpty
        ? await _vault.notesIn(null)
        : await _vault.allNotes(query: query);
    // Scarta i risultati superati da una richiesta più recente.
    if (!mounted || request != _request) return;
    setState(() {
      _loaded = true;
      _folders = folders;
      _entries = entries;
      _notes = notes;
    });
  }

  void _push(Widget screen) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _addFolder() async {
    final name = await askFolderName(context);
    if (name != null) await _vault.addFolder(name);
  }

  @override
  Widget build(BuildContext context) {
    final searching = _query.isNotEmpty;
    final names = {for (final f in _folders) f.id: f.name};
    final folders = searching
        ? _folders
              .where((f) => f.name.toLowerCase().contains(_query.toLowerCase()))
              .toList()
        : _folders;
    final isEmpty = folders.isEmpty && _entries.isEmpty && _notes.isEmpty;
    String? folderName(String? id) => searching ? names[id] : null;

    return Scaffold(
      floatingActionButton: AddMenuButton(
        actions: [
          (
            icon: Icons.create_new_folder_outlined,
            label: 'Cartella',
            onTap: _addFolder,
          ),
          (
            icon: Icons.edit_note_rounded,
            label: 'Nota',
            onTap: () => _push(const NoteScreen()),
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                pagePadding,
                12,
                pagePadding,
                8,
              ),
              child: SearchPill(
                controller: _search,
                hint: 'Cerca password e note',
                trailing: IconButton(
                  tooltip: 'Impostazioni',
                  onPressed: () => _push(const SettingsScreen()),
                  icon: const Icon(Icons.settings_outlined),
                ),
              ),
            ),
            Expanded(
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  if (_loaded && isEmpty)
                    searching
                        ? EmptyMessage(
                            title: 'Nessun risultato',
                            message:
                                'Niente corrisponde a "$_query" fra cartelle, '
                                'password e note.',
                          )
                        : EmptyMessage(
                            title: 'Inizia da una cartella',
                            message:
                                'Tocca + per creare una cartella in cui tenere '
                                'le password, o per scrivere una nota.',
                            action: backupSupported
                                ? TextButton(
                                    onPressed: () => restoreBackup(context),
                                    child: const Text('Ripristina un backup'),
                                  )
                                : null,
                          ),
                  if (folders.isNotEmpty)
                    SliverGroup(
                      title: 'Cartelle',
                      itemCount: folders.length,
                      itemBuilder: (context, i, first, last) {
                        final folder = folders[i];
                        return Segment(
                          isFirst: first,
                          isLast: last,
                          onTap: () => _push(FolderScreen(folder: folder)),
                          onLongPress: () => showFolderActions(context, folder),
                          child: ItemRow(
                            leading: const Mark.folder(),
                            title: folder.name,
                            subtitle: folder.summary,
                          ),
                        );
                      },
                    ),
                  if (_entries.isNotEmpty)
                    PasswordGroup(
                      entries: _entries,
                      folderName: folderName,
                      onTap: (e) => _push(PasswordScreen.edit(entryId: e.id)),
                    ),
                  if (_notes.isNotEmpty)
                    NoteGroup(
                      notes: _notes,
                      folderName: folderName,
                      onTap: (n) => _push(NoteScreen(note: n)),
                    ),
                  // Spazio per non coprire l'ultima riga con il "+".
                  const SliverPadding(padding: EdgeInsets.only(bottom: 96)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
