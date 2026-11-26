import 'dart:math' as math;

import '../prism.dart';

/// Custom geometric [Glyph] definitions built on `prism_ui`'s 24x24 vector grid
/// so [AnimatedGlyph], [NavigationSidebar], and [NavigationDock] animate stroke
/// and fill states seamlessly without mixing external icon fonts.
abstract final class AppGlyphs {
  /// Home / study overview house glyph.
  static const Glyph home = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(4.5, 10.5, 1.2),
        GlyphVertex(12, 4, 1.4),
        GlyphVertex(19.5, 10.5, 1.2),
        GlyphVertex(19.5, 19.5, 2.2),
        GlyphVertex(4.5, 19.5, 2.2),
      ],
      closed: true,
    ),
    GlyphPolyline(
      [
        GlyphVertex(10, 19.5),
        GlyphVertex(10, 14, 1.2),
        GlyphVertex(14, 14, 1.2),
        GlyphVertex(14, 19.5),
      ],
      role: GlyphRole.detail,
    ),
  ]);

  /// Flashcard decks stacked cards glyph.
  static const Glyph decks = Glyph([
    GlyphBox(4.5, 7, 17.5, 19.5, 2.6),
    GlyphPolyline(
      [
        GlyphVertex(7.5, 4.5),
        GlyphVertex(18.5, 4.5, 2.4),
        GlyphVertex(19.8, 4.5, 2.4),
        GlyphVertex(19.8, 16.5),
      ],
      role: GlyphRole.line,
    ),
    GlyphPolyline(
      [
        GlyphVertex(8, 11.5),
        GlyphVertex(14, 11.5),
      ],
      role: GlyphRole.detail,
    ),
    GlyphPolyline(
      [
        GlyphVertex(8, 15),
        GlyphVertex(12.2, 15),
      ],
      role: GlyphRole.detail,
    ),
  ]);

  /// Settings hexagonal slider / gear glyph.
  static const Glyph settings = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(12, 3.6, 1.8),
        GlyphVertex(19.3, 7.8, 1.8),
        GlyphVertex(19.3, 16.2, 1.8),
        GlyphVertex(12, 20.4, 1.8),
        GlyphVertex(4.7, 16.2, 1.8),
        GlyphVertex(4.7, 7.8, 1.8),
      ],
      closed: true,
    ),
    GlyphCircle(12, 12, 3.1, role: GlyphRole.detail),
  ]);

  /// Plus / add action glyph.
  static const Glyph add = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(12, 5.2),
        GlyphVertex(12, 18.8),
      ],
      role: GlyphRole.line,
    ),
    GlyphPolyline(
      [
        GlyphVertex(5.2, 12),
        GlyphVertex(18.8, 12),
      ],
      role: GlyphRole.line,
    ),
  ]);

  /// Card editor / pencil glyph.
  static const Glyph edit = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(15.6, 4.4, 1.2),
        GlyphVertex(19.6, 8.4, 1.2),
        GlyphVertex(9.2, 18.8, 0.8),
        GlyphVertex(4.6, 19.4, 0.6),
        GlyphVertex(5.2, 14.8, 0.8),
      ],
      closed: true,
    ),
    GlyphPolyline(
      [
        GlyphVertex(13.4, 6.6),
        GlyphVertex(17.4, 10.6),
      ],
      role: GlyphRole.detail,
    ),
  ]);

  /// CSV import (tray with downward arrow) glyph.
  static const Glyph importCsv = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(12, 4.2),
        GlyphVertex(12, 14.5),
      ],
      role: GlyphRole.line,
    ),
    GlyphPolyline(
      [
        GlyphVertex(8.2, 10.8),
        GlyphVertex(12, 14.6, 0.4),
        GlyphVertex(15.8, 10.8),
      ],
      role: GlyphRole.line,
    ),
    GlyphPolyline(
      [
        GlyphVertex(4.5, 14.5),
        GlyphVertex(4.5, 19.2, 2.2),
        GlyphVertex(19.5, 19.2, 2.2),
        GlyphVertex(19.5, 14.5),
      ],
      role: GlyphRole.line,
    ),
  ]);

  /// CSV export / share (tray with upward arrow) glyph.
  static const Glyph exportCsv = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(12, 14.5),
        GlyphVertex(12, 4.2),
      ],
      role: GlyphRole.line,
    ),
    GlyphPolyline(
      [
        GlyphVertex(8.2, 8.0),
        GlyphVertex(12, 4.2, 0.4),
        GlyphVertex(15.8, 8.0),
      ],
      role: GlyphRole.line,
    ),
    GlyphPolyline(
      [
        GlyphVertex(4.5, 14.5),
        GlyphVertex(4.5, 19.2, 2.2),
        GlyphVertex(19.5, 19.2, 2.2),
        GlyphVertex(19.5, 14.5),
      ],
      role: GlyphRole.line,
    ),
  ]);

  /// AI quiz / diamond star glyph.
  static const Glyph quiz = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(12, 3.8, 0.8),
        GlyphVertex(14.6, 9.4, 1.0),
        GlyphVertex(20.2, 12, 0.8),
        GlyphVertex(14.6, 14.6, 1.0),
        GlyphVertex(12, 20.2, 0.8),
        GlyphVertex(9.4, 14.6, 1.0),
        GlyphVertex(3.8, 12, 0.8),
        GlyphVertex(9.4, 9.4, 1.0),
      ],
      closed: true,
    ),
  ]);

  /// Play / start review triangle glyph.
  static const Glyph play = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(7.2, 5.2, 1.4),
        GlyphVertex(19.0, 12.0, 1.4),
        GlyphVertex(7.2, 18.8, 1.4),
      ],
      closed: true,
    ),
  ]);

  /// Folder / deck target glyph.
  static const Glyph folder = Glyph([
    GlyphPolyline(
      [
        GlyphVertex(3.8, 6.2, 2.0),
        GlyphVertex(9.8, 6.2, 1.2),
        GlyphVertex(11.6, 8.4, 1.2),
        GlyphVertex(20.2, 8.4, 2.2),
        GlyphVertex(20.2, 18.8, 2.2),
        GlyphVertex(3.8, 18.8, 2.2),
      ],
      closed: true,
    ),
  ]);

  /// Info / about circle glyph.
  static const Glyph info = Glyph([
    GlyphCircle(12, 12, 8.5),
    GlyphCircle(12, 8.2, 0.9, role: GlyphRole.detail, solid: true),
    GlyphPolyline(
      [
        GlyphVertex(12, 11.5),
        GlyphVertex(12, 16.0),
      ],
      role: GlyphRole.detail,
    ),
  ]);

  /// Document / license text glyph.
  static const Glyph document = Glyph([
    GlyphBox(5.2, 3.8, 18.8, 20.2, 2.6),
    GlyphPolyline(
      [
        GlyphVertex(8.6, 8.8),
        GlyphVertex(15.4, 8.8),
      ],
      role: GlyphRole.detail,
    ),
    GlyphPolyline(
      [
        GlyphVertex(8.6, 12.4),
        GlyphVertex(15.4, 12.4),
      ],
      role: GlyphRole.detail,
    ),
    GlyphPolyline(
      [
        GlyphVertex(8.6, 16.0),
        GlyphVertex(13.0, 16.0),
      ],
      role: GlyphRole.detail,
    ),
  ]);

  /// Palette / appearance glyph.
  static const Glyph palette = Glyph([
    GlyphArc(12, 12, 8.4, 0, math.pi * 1.75, role: GlyphRole.line),
    GlyphCircle(9.0, 9.2, 1.2, role: GlyphRole.line, solid: true),
    GlyphCircle(14.5, 8.8, 1.2, role: GlyphRole.line, solid: true),
    GlyphCircle(15.6, 13.8, 1.2, role: GlyphRole.line, solid: true),
  ]);
}

/// Adapter allowing any [Glyph] to serve as a `prism_ui` [Illustration].
class GlyphIllustration implements Illustration {
  const GlyphIllustration(this.glyph, {this.isError = false});

  @override
  final Glyph glyph;

  @override
  final bool isError;
}
