import 'package:flutter/material.dart';
import 'package:saber/components/home/noteva_section.dart';
import 'package:go_router/go_router.dart';
import 'package:saber/components/home/library_glyph.dart';
import 'package:saber/components/home/library_screen.dart';
import 'package:saber/components/home/library_sidebar.dart';
import 'package:saber/components/theming/defter_design.dart';
import 'package:saber/data/defter_strings.dart';
import 'package:saber/data/prefs.dart';
import 'package:saber/data/routes.dart';
import 'package:saber/pages/editor/editor.dart';

/// The notes marked as favourites.
class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key, this.onOpen});

  final void Function(BuildContext context, String path)? onOpen;

  /// A favourite's path as stored (with extension) without the extension.
  static String withoutExtension(String path) {
    for (final extension in [Editor.extension, Editor.extensionOldJson]) {
      if (path.endsWith(extension)) {
        return path.substring(0, path.length - extension.length);
      }
    }
    return path;
  }

  @override
  Widget build(BuildContext context) {
    return LibraryScreen(
      title: DefterStrings.favorites,
      destination: LibraryDestination.favorites,
      child: ListenableBuilder(
        listenable: stows.favoriteFiles,
        builder: (context, _) {
          final favorites = [
            for (final path in stows.favoriteFiles.value)
              withoutExtension(path),
          ];
          if (favorites.isEmpty) {
            return LibraryPlaceholder(
              Icons.star_outline_rounded,
              DefterStrings.noFavorites,
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: favorites.length,
            itemBuilder: (context, i) {
              final path = favorites[i];
              final slash = path.lastIndexOf('/');
              final folder = path.substring(0, slash);
              return ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(17),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                leading: const LibraryGlyph(
                  Icons.description_outlined,
                  color: DefterDesign.gnBlue,
                ),
                title: Text(path.substring(slash + 1)),
                subtitle: folder.isEmpty ? null : Text(folder),
                trailing: IconButton(
                  tooltip: DefterStrings.removeFromFavorites,
                  icon: const LibraryGlyph(
                    Icons.star,
                    color: const Color(0xffb77e24),
                  ),
                  onPressed: () {
                    stows.favoriteFiles.value.remove(
                      stows.favoriteFiles.value[i],
                    );
                    stows.favoriteFiles.notifyListeners();
                  },
                ),
                onTap: () {
                  if (onOpen != null) {
                    onOpen!(context, path);
                  } else {
                    context.push(RoutePaths.editFilePath(path));
                  }
                },
              );
            },
          );
        },
      ),
    );
  }
}
