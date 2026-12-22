import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:saber/data/defter_strings.dart';

/// Keep measuring the baseline possible without overriding a saved preference.
class LiveInkPrompt extends StatelessWidget {
  const LiveInkPrompt({super.key});

  @override
  Widget build(BuildContext context) {
    final tr = DefterStrings.isTr;
    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.bolt_rounded),
      title: Text(tr ? 'Hızlı canlı çizgi kapalı' : 'Fast live ink is off'),
      content: Text(
        tr
            ? 'Kalem tahmini için hızlı çizginin açık olması gerekir. Cetveli kapatıp opak tükenmez kalemle dene. Seçimin Performans ayarlarında saklanır.'
            : 'Pen prediction requires fast live ink. Test with an opaque ballpoint pen and the ruler off. The choice is saved in Performance settings.',
      ),
      actions: [
        TextButton(
          key: const Key('probeBaseline'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr ? 'Kapalı ölç' : 'Measure without'),
        ),
        FilledButton(
          key: const Key('probeFastInk'),
          onPressed: () => Navigator.pop(context, true),
          child: Text(tr ? 'Aç ve ölç' : 'Enable and measure'),
        ),
      ],
    );
  }
}

/// Shows the result of a pen latency recording, ready to copy.
class PenLatencyDialog extends StatelessWidget {
  const PenLatencyDialog({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(DefterStrings.penProbeResult),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: SelectableText(
            text,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(DefterStrings.penProbeCopied)),
            );
          },
          child: Text(DefterStrings.penProbeCopy),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}
