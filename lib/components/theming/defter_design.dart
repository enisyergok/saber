import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransition;
import 'package:flutter/material.dart';
import 'package:saber/components/eink/eink_scope.dart';
import 'package:saber/data/is_this_a_test.dart';

/// Defter's look in one place: ink on paper.
///
/// One deep jade carries the brand (the editor's bar, the main
/// buttons, what is selected); everything around it is quiet, neutral
/// paper. Corners come in three sizes, shadows in two, and everything
/// that moves uses the same few durations and curves.
abstract class DefterDesign {
  // Goodnotes release metadata and the reference captures point to a quiet
  // neutral library, one jade action colour, and a mint selection wash.
  // These tokens keep that geometry consistent without bundling proprietary
  // font or image assets from the reference application.
  static const gnBlue = Color(0xFF125950);
  static const gnSelectedSurface = Color(0xFFD9F0E8);
  static const gnLibraryRail = Color(0xFFF1F7F4);
  static const gnDivider = Color(0xFFD9E6E1);
  static const gnText = Color(0xFF133733);

  /// Chrome shared by library pages, their menus and modal operations.
  static ThemeData libraryTheme(ThemeData inherited) {
    final colors = ColorScheme.fromSeed(seedColor: gnBlue).copyWith(
      primary: gnBlue,
      onPrimary: Colors.white,
      onPrimaryContainer: gnText,
      surface: Colors.white,
      onSurface: gnText,
      primaryContainer: gnSelectedSurface,
      surfaceContainer: gnLibraryRail,
      surfaceContainerLow: gnLibraryRail,
      outlineVariant: gnDivider,
    );
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
    );
    return inherited.copyWith(
      brightness: Brightness.light,
      colorScheme: colors,
      scaffoldBackgroundColor: Colors.white,
      canvasColor: Colors.white,
      dividerColor: gnDivider,
      splashFactory: NoSplash.splashFactory,
      iconTheme: const IconThemeData(color: gnBlue, size: 23),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: gnBlue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          minimumSize: const Size(44, 44),
        ),
      ),
      chipTheme: inherited.chipTheme.copyWith(
        backgroundColor: gnLibraryRail,
        selectedColor: gnSelectedSurface,
        side: const BorderSide(color: gnDivider),
        labelStyle: const TextStyle(color: gnText, fontWeight: FontWeight.w600),
        shape: const StadiumBorder(),
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: gnDivider),
          borderRadius: BorderRadius.all(Radius.circular(20)),
        ),
      ),
      textTheme: inherited.textTheme.apply(
        bodyColor: gnText,
        displayColor: gnText,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: gnBlue,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: shape,
        titleTextStyle: TextStyle(
          color: gnText,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: shape,
        elevation: 6,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: gnLibraryRail,
        contentPadding: const EdgeInsets.all(12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
      listTileTheme: const ListTileThemeData(
        textColor: gnText,
        iconColor: gnBlue,
        selectedColor: gnBlue,
        selectedTileColor: gnSelectedSurface,
        minVerticalPadding: 12,
      ),
      dividerTheme: const DividerThemeData(
        color: gnDivider,
        thickness: 1,
        space: 1,
      ),
    );
  }

  // -- colour ---------------------------------------------------------------

  /// The jade that is used when no accent colour was chosen.
  static const ink = Color(0xFF125950);

  /// The colours of the whole app for [brightness], built around [accent]
  /// (the jade if none is given). The surfaces are the same neutral
  /// paper whatever the accent: only what is tinted changes.
  static ColorScheme colorScheme(Brightness brightness, {Color? accent}) {
    final light = brightness == Brightness.light;
    final seeded = ColorScheme.fromSeed(
      seedColor: accent ?? ink,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );
    final primary = accent == null && light ? ink : seeded.primary;
    // What is tinted (a selected row, a chosen chip) is a wash of the
    // accent over the paper, whatever the accent: never a second colour.
    // In the light it is a wash of the colour that was chosen, not of the
    // darker shade that text needs (a yellow accent gives a pale yellow
    // row, not a khaki one), and as much of it as it takes to be seen: a
    // light colour needs more of itself than a deep one.
    final paper = light ? Colors.white : const Color(0xFF0D1919);
    final Color wash, faintWash;
    if (light) {
      final source = accent ?? primary;
      wash = _washOf(source, paper, visible: 1.22);
      faintWash = _washOf(source, paper, visible: 1.15);
    } else {
      wash = Color.lerp(paper, primary, 0.28)!;
      faintWash = Color.lerp(paper, primary, 0.20)!;
    }
    // And what is written on a wash is the accent itself, taken as far
    // towards ink (or towards paper, at night) as reading needs.
    final onWash = readableOn(primary, wash);
    return withPaper(
      seeded.copyWith(
        primary: primary,
        onPrimary: accent == null && light ? Colors.white : null,
        primaryContainer: wash,
        onPrimaryContainer: onWash,
        secondaryContainer: faintWash,
        onSecondaryContainer: onWash,
      ),
    );
  }

  /// [paper] with just enough of [color] over it to stand [visible]:1
  /// against the bare paper (at least a tenth of it, at most two fifths).
  static Color _washOf(Color color, Color paper, {required double visible}) {
    final paperLuminance = paper.computeLuminance();
    var wash = paper;
    for (var fiftieths = 5; fiftieths <= 20; fiftieths++) {
      wash = Color.lerp(paper, color, fiftieths / 50)!;
      final luminance = wash.computeLuminance();
      final ratio =
          (math.max(luminance, paperLuminance) + 0.05) /
          (math.min(luminance, paperLuminance) + 0.05);
      if (ratio >= visible) break;
    }
    return wash;
  }

  /// The colour pictures are painted in (the sky and the hills of the
  /// home page): the accent as a colour to look at, not one to read.
  ///
  /// A deep accent is taken as it is. One that had to be darkened to be
  /// readable (the olive that stands for a yellow) is lifted back towards
  /// its own colour, and one with no colour of its own (a grey, a black)
  /// leaves the picture in Marj's ink: a sky is never grey.
  static Color pictureTint(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(scheme.primary);
    if (hsl.saturation < 0.18) {
      return dark ? HSLColor.fromColor(ink).withLightness(0.8).toColor() : ink;
    }
    if (dark || hsl.lightness >= 0.36) return scheme.primary;
    return hsl.withLightness(0.46).toColor();
  }

  /// [color], darkened (on a light [background]) or lightened (on a dark
  /// one) just as far as it takes to reach [contrast] against it.
  static Color readableOn(
    Color color,
    Color background, {
    double contrast = 7,
  }) {
    final backgroundLuminance = background.computeLuminance();
    final towards = backgroundLuminance > 0.4 ? Colors.black : Colors.white;
    double ratio(Color c) {
      final a = c.computeLuminance(), b = backgroundLuminance;
      return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
    }

    for (var step = 0; step <= 20; step++) {
      final candidate = Color.lerp(color, towards, step / 20)!;
      if (ratio(candidate) >= contrast) return candidate;
    }
    return towards;
  }

  /// [scheme] with Defter's neutral surfaces, lines and shadows in place
  /// of its own tinted ones.
  static ColorScheme withPaper(ColorScheme scheme) {
    final light = scheme.brightness == Brightness.light;
    return scheme.copyWith(
      surface: light ? const Color(0xFFFFFFFF) : const Color(0xFF0D1919),
      surfaceBright: light ? const Color(0xFFFFFFFF) : const Color(0xFF243D39),
      surfaceDim: light ? const Color(0xFFE5E7EC) : const Color(0xFF0C0D10),
      surfaceContainerLowest: light
          ? const Color(0xFFFFFFFF)
          : const Color(0xFF0C0D10),
      surfaceContainerLow: light
          ? const Color(0xFFF2F7F5)
          : const Color(0xFF112120),
      surfaceContainer: light
          ? const Color(0xFFEAF2EF)
          : const Color(0xFF162927),
      surfaceContainerHigh: light
          ? const Color(0xFFE3EEEA)
          : const Color(0xFF1B3330),
      surfaceContainerHighest: light
          ? const Color(0xFFDCEBE5)
          : const Color(0xFF243D39),
      onSurface: light ? const Color(0xFF142F2C) : const Color(0xFFECEDF1),
      onSurfaceVariant: light
          ? const Color(0xFF506961)
          : const Color(0xFFA7ACB7),
      outline: light ? const Color(0xFFB4B9C5) : const Color(0xFF5B606B),
      outlineVariant: light ? const Color(0xFFD9E6E1) : const Color(0xFF2E3138),
      inverseSurface: light ? const Color(0xFF24262C) : const Color(0xFFECEDF1),
      onInverseSurface: light
          ? const Color(0xFFF3F4F7)
          : const Color(0xFF142F2C),
      // No colour wash over raised surfaces: height is shown by shadow.
      surfaceTint: Colors.transparent,
      shadow: const Color(0xFF062C29),
      scrim: const Color(0xFF062C29),
    );
  }

  /// The colour of the editor's bar: the accent, deep enough for white
  /// icons to sit on it.
  static Color headerOf(ColorScheme scheme) {
    final hsl = HSLColor.fromColor(scheme.primary);
    final dark = scheme.brightness == Brightness.dark;
    final header = hsl
        .withSaturation((hsl.saturation * 0.85).clamp(0.0, 0.62).toDouble())
        .withLightness(dark ? 0.15 : 0.24)
        .toColor();
    // Some hues (yellows, greens) are bright even when they are dark:
    // those go a little deeper, until white reads well on them.
    return Color.lerp(
      header,
      Colors.black,
      _stepsUntil((t) {
        final luminance = Color.lerp(
          header,
          Colors.black,
          t,
        )!.computeLuminance();
        return 1.05 / (luminance + 0.05) >= 7.5;
      }),
    )!;
  }

  /// The first of 0, 0.05, 0.1, ... 1 for which [enough] holds (1 if none).
  static double _stepsUntil(bool Function(double t) enough) {
    for (var step = 0; step <= 20; step++) {
      if (enough(step / 20)) return step / 20;
    }
    return 1;
  }

  // -- shape ----------------------------------------------------------------

  /// Buttons, fields, chips, menu rows.
  static const radiusControl = 15.0;

  /// Cards and tiles.
  static const radiusCard = 20.0;

  /// Dialogs, sheets and floating panels.
  static const radiusSheet = 26.0;

  static const controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(radiusControl)),
  );
  static const cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(radiusCard)),
  );
  static const sheetShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(radiusSheet)),
  );

  // -- editor controls -----------------------------------------------------

  /// The editor uses a slightly squarer shape than dialogs: it reads as a
  /// tool button rather than a generic Material action. This is the same
  /// visual distinction used by the canvas/toolbox resources we extracted
  /// from Notewise.
  static const radiusTool = 15.0;
  static const toolButtonSize = 40.0;
  static const toolButtonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(radiusTool)),
  );

  /// A selected tool is deliberately a tint, not a heavy filled button. It
  /// keeps the page visible and makes the active pen easy to find in a dense
  /// toolbox.
  static Color selectedToolBackground(ColorScheme colors) => colors.primary
      .withValues(alpha: colors.brightness == .dark ? 0.28 : 0.14);

  static Color selectedToolForeground(ColorScheme colors) => colors.primary;

  // -- depth ----------------------------------------------------------------

  /// The shadow of what floats over the page (tool strips, menus).
  static List<BoxShadow> floatingShadow(ColorScheme scheme) => [
    BoxShadow(
      color: scheme.shadow.withValues(
        alpha: scheme.brightness == Brightness.light ? 0.10 : 0.45,
      ),
      blurRadius: 14,
      offset: const Offset(0, 4),
    ),
    BoxShadow(
      color: scheme.shadow.withValues(
        alpha: scheme.brightness == Brightness.light ? 0.05 : 0.25,
      ),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
  ];

  /// What floating things are made of: the paper itself in the light,
  /// a step above the dark page at night.
  static Color floatingSurface(ColorScheme scheme) =>
      scheme.brightness == Brightness.light
      ? scheme.surface
      : scheme.surfaceContainerHigh;

  // -- motion ---------------------------------------------------------------

  /// A press, a toggle.
  static Duration get fast =>
      isThisATest ? Duration.zero : const Duration(milliseconds: 140);

  /// Something appearing or changing place.
  static Duration get standard =>
      isThisATest ? Duration.zero : const Duration(milliseconds: 240);

  /// Whether nothing should move here: the system asks for no animations,
  /// or the screen is e-ink.
  static bool isStill(BuildContext context) =>
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
      EInkScope.maybeOf(context) != null;

  /// Coming in: quick at first, settling gently.
  static const enter = Cubic(0.2, 0.8, 0.2, 1);

  /// Going away: without lingering.
  static const exit = Curves.easeInCubic;
}

/// How one page follows another: the new page slides in from the side
/// while the one before it steps back a little, so the eye can follow
/// where it went.
///
/// It is the movement of [CupertinoPageTransitionsBuilder] without its
/// swipe-back strip along the left edge: a pen stroke that starts at the
/// edge of the paper must stay a pen stroke.
class DefterPageTransitionsBuilder extends PageTransitionsBuilder {
  const new();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (DefterDesign.isStill(context)) return child;
    return CupertinoPageTransition(
      primaryRouteAnimation: animation,
      secondaryRouteAnimation: secondaryAnimation,
      linearTransition: false,
      child: child,
    );
  }
}

/// A surface that floats over the page: a strip of tools, a panel hanging
/// from the bar, the buttons next to a picture. Paper with a hairline
/// around it and a soft shadow under it, the same everywhere.
class FloatingPanel extends StatelessWidget {
  const new({super.key, required this.child, this.radius = 12, this.color});

  /// A panel with fully round ends (a pill).
  const FloatingPanel.pill({super.key, required this.child, this.color})
    : radius = null;

  final Widget child;

  /// The corner radius; null for a pill.
  final double? radius;

  /// The colour of the panel, if not [DefterDesign.floatingSurface].
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final side = BorderSide(color: colors.outlineVariant);
    final radius = this.radius;
    final ShapeBorder shape = radius == null
        ? StadiumBorder(side: side)
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
            side: side,
          );
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        shadows: DefterDesign.floatingShadow(colors),
      ),
      child: Material(
        color: color ?? DefterDesign.floatingSurface(colors),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// Lets [child] give a little under the finger: it shrinks slightly while
/// it is pressed and springs back when let go. It only watches the
/// pointer; taps are handled by whatever is inside as before.
class PressScale extends StatefulWidget {
  const new({super.key, required this.child, this.pressedScale = 0.97});

  final Widget child;
  final double pressedScale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _set(bool pressed) {
    if (_pressed == pressed || !mounted) return;
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final still = DefterDesign.isStill(context);
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed && !still ? widget.pressedScale : 1,
        duration: DefterDesign.fast,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// Lets [child] arrive instead of popping up: it fades in while growing
/// the last few percent from [alignment] (where it hangs from).
class Appear extends StatefulWidget {
  const new({
    super.key,
    required this.child,
    this.alignment = Alignment.topCenter,
  });

  final Widget child;
  final Alignment alignment;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: DefterDesign.standard,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: DefterDesign.enter,
  );

  @override
  void initState() {
    super.initState();
    if (DefterDesign.standard == Duration.zero) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DefterDesign.isStill(context)) _controller.value = 1;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.96, end: 1).animate(_curve),
      alignment: widget.alignment,
      child: widget.child,
    ),
  );
}
