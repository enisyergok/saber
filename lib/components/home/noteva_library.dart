import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:saber/components/home/library_shell.dart';
import 'package:saber/components/home/library_sidebar.dart';
import 'package:saber/components/theming/defter_design.dart';
import 'package:saber/data/defter_strings.dart';
import 'package:saber/data/notebooks/paper_templates.dart';

/// Presentation shared by the real library and the visual review harness.
/// File access and navigation are supplied by the application, never simulated.
class LibraryDocument {
  const LibraryDocument({
    required this.id,
    required this.title,
    this.subtitle = '',
    this.folder = false,
    this.favorite = false,
    this.modified,
    this.cover,
  });
  final String id, title, subtitle;
  final bool folder, favorite;
  final DateTime? modified;
  final Widget? cover;
}

class NotevaLibrary extends StatefulWidget {
  const NotevaLibrary({
    super.key,
    required this.documents,
    required this.onOpen,
    required this.onCreate,
    required this.onFavorite,
    required this.onSearch,
    required this.onFavorites,
    required this.onTemplates,
    required this.onSettings,
    required this.onImport,
    required this.onImportPdf,
    required this.onAddImage,
    required this.onNewFolder,
    this.onDelete,
    this.onTrash,
    this.onHome,
    this.onNotes,
    this.onFlashcards,
    this.notesMode = false,
    this.onTemplateGroup,
    this.loading = false,
    this.folderPath,
    this.onParentFolder,
  });
  final List<LibraryDocument> documents;
  final ValueChanged<LibraryDocument> onOpen, onFavorite;
  final VoidCallback onCreate,
      onSearch,
      onFavorites,
      onTemplates,
      onSettings,
      onImport,
      onImportPdf,
      onAddImage,
      onNewFolder;
  final Future<bool> Function(List<LibraryDocument>)? onDelete;
  final VoidCallback? onTrash;
  final VoidCallback? onHome, onNotes;
  final VoidCallback? onFlashcards;
  final bool notesMode;
  final ValueChanged<PaperGroup>? onTemplateGroup;
  final bool loading;
  final String? folderPath;
  final VoidCallback? onParentFolder;

  @override
  State<NotevaLibrary> createState() => _NotevaLibraryState();
}

class _NotevaLibraryState extends State<NotevaLibrary> {
  static const blue = Color(0xff125950);
  bool busy = false;
  void clearSelection() {
    selected.clear();
    selecting = false;
  }

  @override
  void didUpdateWidget(NotevaLibrary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.folderPath != widget.folderPath) clearSelection();
    selected.retainAll(
      widget.documents.where((d) => !d.folder).map((d) => d.id),
    );
  }

  Future<void> remove(List<LibraryDocument> docs) async {
    if (busy || docs.isEmpty || widget.onDelete == null) return;
    setState(() => busy = true);
    try {
      if (await widget.onDelete!(docs) && mounted) setState(clearSelection);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // Goodnotes opens the document library as a cover grid. Users can switch
  // to the compact list from the toolbar when they need denser browsing.
  bool sidebar = true, grid = true, selecting = false;
  int sort = 0;
  final selected = <String>{};

  Widget button(IconData icon, String label, VoidCallback action) => IconButton(
    tooltip: label,
    onPressed: action,
    icon: Icon(icon, size: 22),
    style: IconButton.styleFrom(
      foregroundColor: blue,
      minimumSize: const Size(44, 44),
      fixedSize: const Size(44, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Keep the approved library appearance independent of Android dark mode.
    const background = Colors.white;
    final notes = widget.documents.where((d) => !d.folder).length;
    const line = DefterDesign.gnDivider;
    final documents = [...widget.documents]
      ..sort(
        (a, b) => switch (sort) {
          1 => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
          2 =>
            a.folder == b.folder
                ? a.title.compareTo(b.title)
                : (a.folder ? -1 : 1),
          _ => (b.modified ?? DateTime(1970)).compareTo(
            a.modified ?? DateTime(1970),
          ),
        },
      );
    return Theme(
      data: DefterDesign.libraryTheme(Theme.of(context)),
      child: Material(
        color: background,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final shell = LibraryShellScope.maybeOf(context);
              final wide = shell?.wide ?? constraints.maxWidth >= 700;
              final showRail = shell == null && wide && sidebar;
              final navigation = LibrarySidebar(
                width: (constraints.maxWidth * .271).clamp(220.0, 300.0),
                selected: widget.notesMode
                    ? LibraryDestination.documents
                    : LibraryDestination.home,
                onHide: () => setState(() => sidebar = false),
                onSelected: (destination) {
                  switch (destination) {
                    case LibraryDestination.home:
                      widget.onHome?.call();
                    case LibraryDestination.documents:
                      widget.onNotes?.call();
                    case LibraryDestination.flashcards:
                      widget.onFlashcards?.call();
                    case LibraryDestination.favorites:
                      widget.onFavorites();
                    case LibraryDestination.search:
                      widget.onSearch();
                    case LibraryDestination.templates:
                      widget.onTemplates();
                    case LibraryDestination.shared:
                      showDialog<void>(
                        context: context,
                        builder: (_) => const AlertDialog(
                          title: Text('Paylaşılanlar'),
                          content: Text(
                            'Paylaşılan belge hizmeti henüz bağlı değil.',
                          ),
                        ),
                      );
                  }
                },
              );
              return Row(
                children: [
                  if (showRail) ...[
                    navigation,
                    const SizedBox(width: 1, child: ColoredBox(color: line)),
                  ],
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 54,
                            child: Row(
                              children: [
                                if (shell != null
                                    ? !shell.shown
                                    : !showRail && wide)
                                  button(
                                    Icons.menu_rounded,
                                    'Kenar çubuğunu göster',
                                    shell?.toggle ??
                                        () => setState(() => sidebar = true),
                                  ),
                                const Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: FittedBox(
                                      child: Text(
                                        'Noteva',
                                        style: TextStyle(
                                          fontSize: 23,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -1,
                                          color: Color(0xff113c39),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (!wide) ...[
                                  button(
                                    Icons.search_rounded,
                                    'Ara',
                                    widget.onSearch,
                                  ),
                                  button(
                                    Icons.star_outline_rounded,
                                    'Favoriler',
                                    widget.onFavorites,
                                  ),
                                ],
                                if (widget.onTrash != null)
                                  button(
                                    Icons.delete_outline_rounded,
                                    'Çöp kutusu',
                                    widget.onTrash!,
                                  ),
                                button(
                                  Icons.settings_outlined,
                                  'Ayarlar',
                                  widget.onSettings,
                                ),
                              ],
                            ),
                          ),
                          if (constraints.maxHeight >= 460)
                            Container(
                              height: wide ? 138 : 118,
                              width: double.infinity,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(23),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xff0b3035),
                                    Color(0xff17655c),
                                  ],
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: CustomPaint(
                                painter: const _BookArt(banner: true),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: .6,
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 21),
                                    child: FittedBox(
                                      alignment: Alignment.centerLeft,
                                      fit: BoxFit.scaleDown,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'KÜTÜPHANE',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 2.2,
                                              color: Color(0xffebca8c),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            widget.notesMode
                                                ? 'Belgeler'
                                                : 'Defterlerim',
                                            key: const Key('libraryTitle'),
                                            style: TextStyle(
                                              fontSize: wide ? 35 : 28,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -1,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Text(
                                            '$notes defter   ·   ${documents.length - notes} klasör',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              color: Color(0xffc6eae0),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (widget.folderPath != null &&
                              widget.folderPath != '/')
                            SizedBox(
                              height: 44,
                              child: Row(
                                children: [
                                  TextButton.icon(
                                    onPressed: widget.onParentFolder,
                                    icon: const Icon(
                                      Symbols.arrow_back_rounded,
                                      color: blue,
                                      size: 16,
                                    ),
                                    label: const Text('Geri'),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      widget.folderPath!,
                                      key: const Key('libraryFolderPath'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: blue,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          SizedBox(
                            height: 64,
                            child: Row(
                              children: [
                                if (selecting) ...[
                                  button(
                                    Icons.close,
                                    'Seçimi kapat',
                                    () => setState(clearSelection),
                                  ),
                                  Expanded(
                                    child: Text(
                                      '${selected.length} seçildi',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  button(
                                    Icons.star_border,
                                    'Favorilere ekle / çıkar',
                                    () {
                                      for (final doc in documents.where(
                                        (d) =>
                                            !d.folder &&
                                            selected.contains(d.id),
                                      )) {
                                        widget.onFavorite(doc);
                                      }
                                      setState(clearSelection);
                                    },
                                  ),
                                  if (widget.onDelete != null)
                                    FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xffad313b,
                                        ),
                                      ),
                                      onPressed: selected.isEmpty || busy
                                          ? null
                                          : () => remove(
                                              documents
                                                  .where(
                                                    (d) =>
                                                        !d.folder &&
                                                        selected.contains(d.id),
                                                  )
                                                  .toList(),
                                            ),
                                      icon: const Icon(Icons.delete_outline),
                                      label: const Text('Sil'),
                                    ),
                                ] else ...[
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Container(
                                        width: 213,
                                        height: 44,
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xfff0f4f3),
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            for (var i = 0; i < 3; i++)
                                              Expanded(
                                                child: Semantics(
                                                  selected: sort == i,
                                                  button: true,
                                                  child: GestureDetector(
                                                    onTap: () => setState(
                                                      () => sort = i,
                                                    ),
                                                    child: AnimatedContainer(
                                                      duration: const Duration(
                                                        milliseconds: 200,
                                                      ),
                                                      alignment:
                                                          Alignment.center,
                                                      decoration: BoxDecoration(
                                                        color: sort == i
                                                            ? blue
                                                            : Colors
                                                                  .transparent,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              12,
                                                            ),
                                                      ),
                                                      child: FittedBox(
                                                        child: Text(
                                                          [
                                                            'Tarih',
                                                            'Ad',
                                                            'Tür',
                                                          ][i],
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            fontSize: 13,
                                                            color: sort == i
                                                                ? Colors.white
                                                                : blue,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  button(
                                    Icons.check_circle_outline,
                                    'Belgeleri seç',
                                    () => setState(() => selecting = true),
                                  ),
                                  button(
                                    grid
                                        ? Icons.format_list_bulleted_rounded
                                        : Icons.grid_view_rounded,
                                    'Görünümü değiştir',
                                    () => setState(() => grid = !grid),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (widget.loading)
                            const LinearProgressIndicator(minHeight: 2),
                          if (!widget.loading &&
                              !documents.any((doc) => !doc.folder))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(DefterStrings.noRecentNotes),
                            ),
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, box) => AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                child: grid
                                    ? GridView.builder(
                                        key: const PageStorageKey('books'),
                                        gridDelegate:
                                            SliverGridDelegateWithFixedCrossAxisCount(
                                              crossAxisCount:
                                                  (box.maxWidth / 172)
                                                      .round()
                                                      .clamp(1, 10),
                                              mainAxisExtent: 212,
                                              crossAxisSpacing: 14,
                                              mainAxisSpacing: 14,
                                            ),
                                        itemCount: documents.length + 1,
                                        itemBuilder: (context, index) =>
                                            index == 0
                                            ? _createTile(true)
                                            : _gridTile(documents[index - 1]),
                                      )
                                    : ListView.separated(
                                        itemCount: documents.length + 1,
                                        separatorBuilder: (_, _) =>
                                            const Divider(
                                              height: 1,
                                              color: line,
                                            ),
                                        itemBuilder: (_, index) => index == 0
                                            ? _createTile(false)
                                            : _row(documents[index - 1]),
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _menu(LibraryDocument doc) => PopupMenuButton<String>(
    tooltip: 'Belge işlemleri',
    style: IconButton.styleFrom(
      fixedSize: const Size(44, 44),
      minimumSize: const Size(44, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: const Icon(Icons.more_horiz, color: blue),
    onSelected: (value) {
      switch (value) {
        case 'open':
          widget.onOpen(doc);
        case 'favorite':
          widget.onFavorite(doc);
        case 'delete':
          remove([doc]);
      }
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'open', child: Text('Aç')),
      if (!doc.folder)
        PopupMenuItem(
          value: 'favorite',
          child: Text(doc.favorite ? 'Favorilerden çıkar' : 'Favorilere ekle'),
        ),
      if (!doc.folder && widget.onDelete != null)
        const PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline, color: Colors.red),
              SizedBox(width: 10),
              Text('Defteri sil', style: TextStyle(color: Color(0xffb33242))),
            ],
          ),
        ),
    ],
  );
  Widget _row(LibraryDocument doc) => _tile(doc, false);
  Widget _gridTile(LibraryDocument doc) => _tile(doc, true);

  Widget _tile(LibraryDocument doc, bool large) {
    final checked = !doc.folder && selected.contains(doc.id);
    void toggle() => setState(() {
      selecting = true;
      if (!selected.add(doc.id)) selected.remove(doc.id);
    });
    final art = SizedBox(
      key: ValueKey('library-cover-${doc.id}'),
      width: large ? 92 : 70,
      height: large ? 120 : 57,
      child: Center(
        child:
            doc.cover ??
            (doc.folder
                ? Icon(
                    Icons.folder_rounded,
                    color: const Color(0xffe6aa52),
                    size: large ? 84 : 48,
                  )
                : NotebookArtwork(doc.id)),
      ),
    );
    final action = doc.folder
        ? const SizedBox.shrink()
        : selecting
        ? Checkbox(
            activeColor: blue,
            value: checked,
            onChanged: (_) => toggle(),
          )
        : IconButton(
            tooltip: doc.favorite ? 'Favorilerden çıkar' : 'Favorilere ekle',
            onPressed: () => widget.onFavorite(doc),
            icon: Icon(
              doc.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 21,
              color: doc.favorite ? const Color(0xffb57b18) : blue,
            ),
          );
    final caption = Row(
      children: [
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                doc.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff143632),
                ),
              ),
              if (doc.subtitle.isNotEmpty)
                Text(
                  doc.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xff536866),
                  ),
                ),
            ],
          ),
        ),
        if (!selecting) _menu(doc),
      ],
    );
    return Material(
      key: ValueKey((doc.folder ? 'folder' : 'note') + doc.id),
      clipBehavior: Clip.antiAlias,
      color: checked ? const Color(0xffdcf3ea) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(19),
        side: BorderSide(
          color: checked
              ? blue
              : large
              ? const Color(0xffdfe8e5)
              : Colors.transparent,
          width: checked ? 2 : 1,
        ),
      ),
      child: InkWell(
        onTap: selecting
            ? (doc.folder ? null : toggle)
            : () => widget.onOpen(doc),
        onLongPress: doc.folder ? null : toggle,
        child: large
            ? Column(
                children: [
                  Expanded(
                    child: Ink(
                      color: checked
                          ? const Color(0xffc0e7da)
                          : doc.folder
                          ? const Color(0xfffff4e1)
                          : const Color(0xfff0f4f3),
                      child: Stack(
                        children: [
                          Center(child: art),
                          Positioned(top: 0, right: 0, child: action),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    height:
                        (44 + 20 * MediaQuery.textScalerOf(context).scale(1))
                            .clamp(64, 100),
                    child: caption,
                  ),
                ],
              )
            : SizedBox(
                height: 82,
                child: Row(
                  children: [
                    art,
                    Expanded(child: caption),
                    action,
                  ],
                ),
              ),
      ),
    );
  }

  Widget _createTile(bool large) {
    final tile = Container(
      height: large ? null : 74,
      margin: large ? null : const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: const Color(0xffbcded4)),
        gradient: const LinearGradient(
          colors: [Color(0xffeffaf5), Color(0xffd5eee6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Flex(
        direction: large ? Axis.vertical : Axis.horizontal,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: large ? 26 : 19,
            backgroundColor: blue,
            child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 12, height: 14),
          const Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Yeni oluştur',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: blue,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return PopupMenuButton<String>(
      key: const Key('libraryCreateMenu'),
      onSelected: (value) => switch (value) {
        'new' => widget.onCreate(),
        'template' => widget.onTemplates(),
        'pdf' => widget.onImportPdf(),
        'image' => widget.onAddImage(),
        'folder' => widget.onNewFolder(),
        'note' => widget.onImport(),
        _ => null,
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'new', child: Text(DefterStrings.actionNewNote)),
        PopupMenuItem(
          value: 'template',
          child: Text(DefterStrings.actionFromTemplate),
        ),
        PopupMenuItem(value: 'pdf', child: Text(DefterStrings.actionImportPdf)),
        PopupMenuItem(
          value: 'image',
          child: Text(DefterStrings.actionAddImage),
        ),
        PopupMenuItem(
          value: 'folder',
          child: Text(DefterStrings.actionNewFolder),
        ),
        PopupMenuItem(
          value: 'note',
          child: Text(DefterStrings.actionImportNote),
        ),
      ],
      child: tile,
    );
  }
}

class NotebookArtwork extends StatelessWidget {
  const NotebookArtwork(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: .76,
    child: CustomPaint(painter: _BookArt(index: id.hashCode % 4)),
  );
}

class _BookArt extends CustomPainter {
  const _BookArt({this.banner = false, this.index = 0});
  final bool banner;
  final int index;
  static const colors = [
    Color(0xff21665d),
    Color(0xff994e3e),
    Color(0xff454e79),
    Color(0xff87537b),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (banner) {
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .65
        ..color = const Color(0x61e5cc95);
      for (int i = 0; i < 25; i++) {
        final y = i * h * .055;
        canvas.drawPath(
          Path()
            ..moveTo(w * .25, h + y)
            ..cubicTo(w * .72, h - y * .12, w * .56, -y, w + 30, h - y),
          pen,
        );
      }
      canvas.translate(w * .79, h * .51);
      final scale = (w * .26 / 90).clamp(0.0, h / 158);
      canvas.scale(scale);
      canvas.rotate(-.24);
      canvas.translate(-56, -58);
      book(canvas, const Color(0xffc5995c));
      canvas.translate(57, 55);
      canvas.rotate(.39);
      canvas.translate(-37, -59);
    } else {
      canvas.scale(w / 100, h / 130);
      canvas.translate(5, 4);
    }
    book(canvas, colors[index]);
  }

  void book(Canvas c, Color color) {
    final p = Paint();
    RRect rect(double x, double y, double w, double h) =>
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          const Radius.circular(6),
        );
    final shape = rect(0, 0, 89, 115);
    c.drawShadow(
      Path()..addRRect(rect(0, 3, 89, 118)),
      const Color(0x99051a16),
      6,
      false,
    );
    c.drawRRect(rect(0, 4, 89, 117), p..color = const Color(0xff143435));
    c.drawRRect(rect(2, 5, 86, 114), p..color = const Color(0xfffff2cf));
    c.drawRRect(
      shape,
      p
        ..shader = LinearGradient(
          colors: [
            Color.lerp(color, Colors.white, .14)!,
            color,
            Color.lerp(color, Colors.black, .22)!,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(shape.outerRect),
    );
    p.shader = null;
    c.drawLine(
      const Offset(8, 0),
      const Offset(8, 115),
      p
        ..color = const Color(0x60051519)
        ..strokeWidth = 2,
    );
    c.drawLine(
      const Offset(10, 0),
      const Offset(10, 115),
      p
        ..color = const Color(0x52ffffff)
        ..strokeWidth = 1,
    );
    c.save();
    c.clipRRect(shape);
    for (int i = 0; i < 16; i++) {
      c.drawCircle(
        const Offset(87, 120),
        33 + i * 3.2,
        p
          ..style = PaintingStyle.stroke
          ..color = const Color(0x97f8d693)
          ..strokeWidth = .65,
      );
    }
    c.restore();
    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xfff3ca7f);
    c.drawPath(
      Path()
        ..moveTo(46, 22)
        ..quadraticBezierTo(47, 31, 55, 32)
        ..quadraticBezierTo(47, 33, 46, 42)
        ..quadraticBezierTo(45, 33, 37, 32)
        ..quadraticBezierTo(45, 31, 46, 22),
      p,
    );
    c.drawPath(
      Path()
        ..moveTo(63, 115)
        ..lineTo(63, 126)
        ..lineTo(68, 122)
        ..lineTo(73, 126)
        ..lineTo(73, 115),
      p,
    );
  }

  @override
  bool shouldRepaint(_BookArt old) =>
      old.index != index || old.banner != banner;
}
