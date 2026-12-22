import 'package:flutter/material.dart';
import 'package:saber/components/home/noteva_section.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:saber/components/home/library_glyph.dart';
import 'package:saber/components/home/library_screen.dart';
import 'package:saber/data/defter_strings.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/pages/editor/editor.dart';

/// Lists the notes that were deleted and lets the person restore them or
/// delete them for good.
class TrashPage extends StatefulWidget {
  const TrashPage({super.key, this.load = FileManager.listTrash});
  final Future<List<String>> Function() load;

  @override
  State<TrashPage> createState() => _TrashPageState();

  /// A trashed path as the person knew it: no trash folder, no extension.
  static String displayName(String trashedPath) {
    var path = trashedPath.substring(FileManager.trashDirectory.length);
    for (final extension in [Editor.extension, Editor.extensionOldJson]) {
      if (path.endsWith(extension)) {
        path = path.substring(0, path.length - extension.length);
        break;
      }
    }
    return path.startsWith('/') ? path.substring(1) : path;
  }
}

class _TrashPageState extends State<TrashPage> {
  List<String>? _notes;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final notes = await widget.load();
    if (mounted) setState(() => _notes = notes);
  }

  Future<void> _restore(String trashedPath) async {
    await FileManager.restoreFromTrash(trashedPath);
    await _reload();
  }

  Future<void> _deleteForever(String trashedPath) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(DefterStrings.deleteForever),
        content: Text(
          '${TrashPage.displayName(trashedPath)}\n\nBu işlem geri alınamaz.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(DefterStrings.deleteForever),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await FileManager.deleteFile(trashedPath);
    await _reload();
  }

  Future<void> _confirmEmpty() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(DefterStrings.emptyTrash),
        content: Text(DefterStrings.emptyTrashConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(DefterStrings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(DefterStrings.emptyTrash),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await FileManager.emptyTrash();
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final notes = _notes;
    return LibraryScreen(
      title: DefterStrings.trash,
      actions: [
        if (notes != null && notes.isNotEmpty)
          IconButton(
            tooltip: DefterStrings.emptyTrash,
            icon: const Icon(Symbols.delete_sweep_rounded),
            onPressed: _confirmEmpty,
          ),
      ],
      child: switch (notes) {
        null => const Center(child: CircularProgressIndicator()),
        [] => LibraryPlaceholder(
          Icons.delete_outline_rounded,
          DefterStrings.trashEmpty,
        ),
        _ => ListView.builder(
          itemCount: notes.length,
          itemBuilder: (context, index) {
            final trashedPath = notes[index];
            return ListTile(
              leading: const LibraryGlyph(Icons.description_outlined),
              title: Text(TrashPage.displayName(trashedPath)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: DefterStrings.restore,
                    icon: const Icon(Symbols.restore_rounded),
                    onPressed: () => _restore(trashedPath),
                  ),
                  IconButton(
                    tooltip: DefterStrings.deleteForever,
                    icon: const Icon(Symbols.delete_forever_rounded),
                    onPressed: () => _deleteForever(trashedPath),
                  ),
                ],
              ),
            );
          },
        ),
      },
    );
  }
}
