import 'package:flutter/material.dart';
import 'package:saber/components/home/library_screen.dart';
import 'package:saber/components/home/library_sidebar.dart';
import 'package:saber/components/home/paper_thumb.dart';
import 'package:saber/data/defter_strings.dart';
import 'package:saber/data/notebooks/paper_templates.dart';
import 'package:saber/pages/home/new_notebook_wizard.dart';

/// The papers of the catalogue to browse and start a notebook from: all
/// of them by kind, or one kind (planners, engineering, diagrams) by
/// topic.
class TemplateGalleryPage extends StatefulWidget {
  const TemplateGalleryPage({super.key, this.group, this.folder});

  /// The kind of paper shown; null for all kinds, with a tab for each.
  final PaperGroup? group;

  /// The folder a notebook made from here goes into.
  final String? folder;

  @override
  State<TemplateGalleryPage> createState() => _TemplateGalleryPageState();
}

class _TemplateGalleryPageState extends State<TemplateGalleryPage> {
  static const selectedInk = Color(0xff125950);
  late PaperGroup? _group = widget.group;
  PaperTopic? _topic;

  @override
  Widget build(BuildContext context) {
    final fixed = widget.group;
    final topics = _group == null
        ? const <PaperTopic>[]
        : PaperTemplates.topicsOf(_group!);
    final templates = _group == null
        ? PaperTemplates.inGroup(null)
        : PaperTemplates.about(_group!, _topic);

    Widget chip(String label, bool selected, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        selectedColor: selectedInk,
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : const Color(0xff143632),
        ),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
      ),
    );

    final topicChips = <Widget>[
      chip(
        DefterStrings.groupAll,
        _topic == null,
        () => setState(() => _topic = null),
      ),
      for (final topic in topics)
        chip(
          topic.label,
          _topic == topic,
          () => setState(() => _topic = topic),
        ),
    ];

    return LibraryScreen(
      destination: LibraryDestination.templates,
      title: fixed == null
          ? DefterStrings.navTemplates
          : DefterStrings.templatesOf(fixed.label),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760 && fixed == null;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                SizedBox(
                  width: 210,
                  child: Material(
                    color: ColorScheme.of(context).surfaceContainerLow,
                    child: ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        for (final group in <PaperGroup?>[
                          null,
                          ...PaperGroup.values,
                        ])
                          ListTile(
                            title: Text(group?.label ?? DefterStrings.groupAll),
                            selected: _group == group,
                            selectedTileColor: const Color(0xffd9f0e8),
                            selectedColor: selectedInk,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            onTap: () => setState(() {
                              _group = group;
                              _topic = null;
                            }),
                          ),
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // every kind, unless the page was opened for one kind
                    if (fixed == null && !wide)
                      SizedBox(
                        height: 48,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            chip(
                              DefterStrings.groupAll,
                              _group == null,
                              () => setState(() {
                                _group = null;
                                _topic = null;
                              }),
                            ),
                            for (final group in PaperGroup.values)
                              chip(
                                group.label,
                                _group == group,
                                () => setState(() {
                                  _group = group;
                                  _topic = null;
                                }),
                              ),
                          ],
                        ),
                      ),
                    if (topics.isNotEmpty && constraints.maxWidth >= 600)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: topicChips,
                        ),
                      ),
                    if (topics.isNotEmpty && constraints.maxWidth < 600)
                      SizedBox(
                        height: 48,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: topicChips,
                        ),
                      ),
                    Expanded(
                      child: GridView.builder(
                        padding: const EdgeInsets.all(24),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 184,
                              mainAxisExtent: 232,
                              crossAxisSpacing: 24,
                              mainAxisSpacing: 24,
                            ),
                        itemCount: templates.length,
                        itemBuilder: (context, index) {
                          final template = templates[index];
                          return PaperThumb(
                            template: template,
                            // the paper is chosen: the wizard opens on the cover
                            onTap: template.canCreate
                                ? () => NotebookCreator.start(
                                    context,
                                    folder: widget.folder,
                                    template: template,
                                    startAt: 1,
                                  )
                                : null,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
