import 'package:flutter/material.dart';
import 'package:saber/components/home/noteva_library.dart';
import 'package:saber/data/file_manager/file_manager.dart';
import 'package:saber/pages/editor/editor.dart';
import 'package:saber/pages/trash.dart';

typedef ReloadLibrary = Future<void> Function();

Future<void> openLibraryTrash(
  BuildContext context,
  ReloadLibrary reload,
) async {
  await Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const TrashPage()));
  if (context.mounted) await reload();
}

Future<bool> trashNotebooks(
  BuildContext context,
  List<LibraryDocument> docs,
  ReloadLibrary reload,
) async {
  final notes = {
    for (final doc in docs)
      if (!doc.folder) doc.id: doc.title,
  };
  if (notes.isEmpty) return false;
  final title = notes.length == 1
      ? '“${notes.values.single}” silinsin mi?'
      : '${notes.length} defter silinsin mi?';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: const Text(
        'Defterleri daha sonra çöp kutusundan geri yükleyebilirsin.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Vazgeç'),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialog).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(dialog, true),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Çöp kutusuna taşı'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  final moved = <String>[];
  for (final id in notes.keys) {
    try {
      final current = id + Editor.extension;
      final target = await FileManager.moveToTrash(
        FileManager.doesFileExist(current)
            ? current
            : id + Editor.extensionOldJson,
      );
      if (target != null) moved.add(target);
    } catch (error) {
      debugPrint('Defter taşınamadı: $error');
    }
  }
  if (context.mounted) await reload();
  if (!context.mounted) return true;
  final failures = notes.length - moved.length;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          [
            if (moved.isNotEmpty)
              '${moved.length} defter çöp kutusuna taşındı.',
            if (failures > 0) '$failures defter taşınamadı.',
          ].join(' '),
        ),
        action: moved.isEmpty
            ? null
            : SnackBarAction(
                label: 'Geri al',
                onPressed: () async {
                  var failed = 0;
                  for (final path in moved) {
                    try {
                      if (FileManager.doesFileExist(path))
                        await FileManager.restoreFromTrash(path);
                    } catch (error) {
                      failed++;
                      debugPrint('Geri yüklenemedi: $error');
                    }
                  }
                  if (context.mounted) await reload();
                  if (context.mounted && failed > 0)
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('$failed defter geri yüklenemedi.'),
                      ),
                    );
                },
              ),
      ),
    );
  return moved.isNotEmpty;
}
