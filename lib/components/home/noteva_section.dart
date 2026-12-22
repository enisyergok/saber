import 'package:flutter/material.dart';
import 'package:saber/components/theming/defter_design.dart';

class NotevaSection extends StatelessWidget {
  const NotevaSection(
    this.title,
    this.icon, {
    super.key,
    this.actions = const [],
  });
  final String title;
  final IconData icon;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xff0b3035), Color(0xff17655c)],
      ),
      borderRadius: BorderRadius.circular(21),
    ),
    child: Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: const Color(0xfff0cf95), size: 23),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 23,
              height: 1.13,
              letterSpacing: -.6,
            ),
          ),
        ),
        if (actions.isNotEmpty)
          IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(foregroundColor: Colors.white),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
      ],
    ),
  );
}

class LibraryPlaceholder extends StatelessWidget {
  const LibraryPlaceholder(this.icon, this.label, {super.key});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: DefterDesign.gnSelectedSurface,
            child: Icon(icon, color: DefterDesign.gnBlue, size: 32),
          ),
          const SizedBox(height: 16),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: DefterDesign.gnText,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
        ],
      ),
    ),
  );
}
