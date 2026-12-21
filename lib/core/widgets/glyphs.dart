import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/tokens.dart';

/// Advo360's own line icons for quick actions: 24-unit grid, 1.5 rounded
/// strokes, outline only. Single colour, so they follow dark mode.
enum Glyph {
  addEntry(_addEntry),
  leads(_leads),
  notes(_notes),
  limitation(_limitation),
  board(_board),
  courts(_courts),
  barDirectory(_bar),
  acts(_acts),
  cnr(_cnr),
  proxy(_proxy),
  nearby(_nearby),
  updates(_updates),
  broadcast(_broadcast),
  careers(_careers),
  police(_police),
  consult(_consult),
  cases(_cases),
  pdf(_pdf),
  documents(_documents),
  diary(_diary),
  bench(_bench);

  const Glyph(this.body);
  final String body;

  String get svg => '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" '
      'stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">$body</svg>';
}

class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.glyph, {super.key, this.size = 22, this.color});
  final Glyph glyph;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        glyph.svg,
        width: size,
        height: size,
        // Read at build: a theme switch rebuilds every element.
        theme: SvgTheme(currentColor: Color((color ?? AppColors.ink).toARGB32())),
      );
}

// Tint shapes are kept in the drawings but not painted: a plain outline
// reads cleaner on the tinted tile.
const _tint = 'fill="none" stroke="none"';
const _dot = 'fill="currentColor" stroke="none"';

const _addEntry = '''
<path d="M3 8a3.5 3.5 0 0 1 3.5-3.5h8A3.5 3.5 0 0 1 18 8v1.5H3z" $_tint/>
<path d="M18 12.2V8a3.5 3.5 0 0 0-3.5-3.5h-8A3.5 3.5 0 0 0 3 8v8a3.5 3.5 0 0 0 3.5 3.5h5.7M7.5 2.75v3.5M13.5 2.75v3.5M3 9.5h15"/>
<circle cx="7.2" cy="13.6" r=".95" $_dot/><circle cx="10.6" cy="13.6" r=".95" $_dot/><circle cx="7.2" cy="16.6" r=".95" $_dot/>
<circle cx="17.5" cy="17.5" r="4.6" $_tint/><circle cx="17.5" cy="17.5" r="4.6"/>
<path d="M17.5 15.4v4.2M15.4 17.5h4.2"/>''';

const _leads = '''
<path d="M3.5 7h17l-6.3 7v5.3a1 1 0 0 1-1.45.9l-2-1a1 1 0 0 1-.55-.9V14z" $_tint/>
<path d="M3.5 7h17l-6.3 7v5.3a1 1 0 0 1-1.45.9l-2-1a1 1 0 0 1-.55-.9V14z"/>
<path d="M6.5 10.3h11" stroke-opacity=".45"/>
<circle cx="7.5" cy="3.3" r="1.25" fill="currentColor" fill-opacity=".45" stroke="none"/>
<circle cx="12" cy="3.3" r="1.25" $_dot/>
<circle cx="16.5" cy="3.3" r="1.25" fill="currentColor" fill-opacity=".45" stroke="none"/>''';

const _notes = '''
<rect x="5" y="3" width="11.5" height="18" rx="2.6" $_tint/>
<path d="M16.5 9.5V5.6A2.6 2.6 0 0 0 13.9 3H7.6A2.6 2.6 0 0 0 5 5.6v12.8A2.6 2.6 0 0 0 7.6 21h4.4"/>
<path d="M3.3 7.5h3.4M3.3 12h3.4M3.3 16.5h3.4M9 7.8h4.5M9 11h3"/>
<path d="M20.8 11.6a1.5 1.5 0 0 0-2.1-2.1l-5.6 5.6-.7 2.8 2.8-.7z" $_tint/>
<path d="M20.8 11.6a1.5 1.5 0 0 0-2.1-2.1l-5.6 5.6-.7 2.8 2.8-.7zM17.6 10.6l2.1 2.1"/>''';

const _limitation = '''
<path d="M9.3 7h5.4c-.5 1-1.4 1.9-2.7 3-1.3-1.1-2.2-2-2.7-3z" fill="currentColor" fill-opacity=".38" stroke="none"/>
<path d="M8.6 19.6c.6-2.2 1.9-3.3 3.4-3.9 1.5.6 2.8 1.7 3.4 3.9z" fill="currentColor" fill-opacity=".38" stroke="none"/>
<path d="M6 3h12M6 21h12"/>
<path d="M7.5 3v2.8c0 2 1.5 3.6 3.3 5L12 12l1.2-1.2c1.8-1.4 3.3-3 3.3-5V3M7.5 21v-2.8c0-2 1.5-3.6 3.3-5L12 12l1.2 1.2c1.8 1.4 3.3 3 3.3 5V21"/>
<path d="M12 12.6v2.4" stroke-width="1.2" stroke-dasharray="0.1 1.6"/>''';

const _board = '''
<rect x="2.5" y="4" width="19" height="13" rx="3" $_tint/>
<rect x="2.5" y="4" width="19" height="13" rx="3"/>
<path d="M9 21h6M12 17v4M6.5 10h5M6.5 13.2h8"/>
<circle cx="17" cy="8.8" r="1.5" $_dot/>
<circle cx="17" cy="8.8" r="3" stroke-width="1" stroke-opacity=".4"/>''';

const _courts = '''
<path d="M12 3l8.5 4.5h-17z" $_tint/>
<path d="M3.5 7.5L12 3l8.5 4.5zM4.5 10h15M6.2 10v7M10 10v7M14 10v7M17.8 10v7M4.5 17.2h15M3 20.5h18"/>
<circle cx="12" cy="5.9" r=".9" $_dot/>''';

const _bench = '''
<path d="M8.6 4.4l3-3 5.6 5.6-3 3z" $_tint/>
<path d="M8.6 4.4l3-3 5.6 5.6-3 3zM10.1 2.9l5.6 5.6M11.4 7.2l-7.2 7.2M4 21.5h11a1 1 0 0 0 1-1v-1.2a1 1 0 0 0-1-1H4a1 1 0 0 0-1 1v1.2a1 1 0 0 0 1 1z"/>
<path d="M18.5 14.5h2.5M19.6 11.4l1.8-1.3M19.6 17.6l1.8 1.3"/>''';

const _bar = '''
<rect x="4" y="3" width="14" height="18" rx="3" $_tint/>
<rect x="4" y="3" width="14" height="18" rx="3"/>
<path d="M20.5 7v2.6M20.5 12.2v2.6"/>
<circle cx="11" cy="10" r="2.6"/>
<path d="M7 17.2c.6-2.1 2.2-3.3 4-3.3s3.4 1.2 4 3.3"/>''';

const _acts = '''
<path d="M12 6.5C10.3 5 8 4.5 3.5 4.5v14c4.5 0 6.8.5 8.5 2z" $_tint/>
<path d="M12 6.5C10.3 5 8 4.5 3.5 4.5v14c4.5 0 6.8.5 8.5 2 1.7-1.5 4-2 8.5-2v-14c-4.5 0-6.8.5-8.5 2zM12 6.5v14M6 8.6h3M6 11.6h3"/>
<path d="M15.5 5v6.2l1.6-1.3 1.6 1.3V4.7" fill="currentColor" stroke-width="1.2"/>''';

const _cnr = '''
<rect x="4" y="3" width="11.5" height="17" rx="2.6" $_tint/>
<path d="M15.5 9V5.6A2.6 2.6 0 0 0 12.9 3H6.6A2.6 2.6 0 0 0 4 5.6v11.8A2.6 2.6 0 0 0 6.6 20h3.9M7.5 7.5h4.5M7.5 10.8h2.5"/>
<circle cx="15.6" cy="15.4" r="3.7" $_tint/>
<circle cx="15.6" cy="15.4" r="3.7"/>
<path d="M18.4 18.2l2.6 2.6"/>''';

const _proxy = '''
<circle cx="16.4" cy="7.2" r="2.6" stroke-opacity=".45"/>
<path d="M18.2 12.4c1.9.6 3.2 2.2 3.5 4.6" stroke-opacity=".45"/>
<circle cx="9.5" cy="8.5" r="3.3" $_tint/>
<circle cx="9.5" cy="8.5" r="3.3"/>
<path d="M3.2 20c.6-3.5 3.1-5.7 6.3-5.7s5.7 2.2 6.3 5.7z" $_tint/>
<path d="M3.2 20c.6-3.5 3.1-5.7 6.3-5.7s5.7 2.2 6.3 5.7"/>''';

const _nearby = '''
<path d="M7.2 18.6c-2.3.4-3.7 1.1-3.7 1.9 0 1.3 3.8 2.2 8.5 2.2s8.5-.9 8.5-2.2c0-.8-1.4-1.5-3.7-1.9" stroke-opacity=".45"/>
<path d="M12 20s-6.2-5.4-6.2-10.4a6.2 6.2 0 0 1 12.4 0C18.2 14.6 12 20 12 20z" $_tint/>
<path d="M12 20s-6.2-5.4-6.2-10.4a6.2 6.2 0 0 1 12.4 0C18.2 14.6 12 20 12 20z"/>
<circle cx="12" cy="9.6" r="2.3"/>''';

const _updates = '''
<path d="M3 6.6A2.6 2.6 0 0 1 5.6 4h8.2a2.6 2.6 0 0 1 2.6 2.6V20H5.6A2.6 2.6 0 0 1 3 17.4z" $_tint/>
<path d="M16.4 17.7V6.6A2.6 2.6 0 0 0 13.8 4H5.6A2.6 2.6 0 0 0 3 6.6v10.8A2.6 2.6 0 0 0 5.6 20h13.1a2.3 2.3 0 0 0 2.3-2.3V9.6A1.6 1.6 0 0 0 19.4 8h-3M18.7 20a2.3 2.3 0 0 1-2.3-2.3"/>
<rect x="6" y="7.4" width="4.2" height="3.6" rx=".8" fill="currentColor" fill-opacity=".38" stroke="none"/>
<path d="M12.6 8h1.2M12.6 10.6h1.2M6 14h7.8M6 16.8h5"/>''';

const _broadcast = '''
<path d="M4 10.2v3.6A1.5 1.5 0 0 0 5.5 15.3H7.4l6.6 4V4.7L7.4 8.7H5.5A1.5 1.5 0 0 0 4 10.2z" $_tint/>
<path d="M4 10.2v3.6A1.5 1.5 0 0 0 5.5 15.3H7.4l6.6 4V4.7L7.4 8.7H5.5A1.5 1.5 0 0 0 4 10.2zM7.4 8.7v6.6M7.6 15.4l1.1 4"/>
<path d="M17.4 9.4a3.6 3.6 0 0 1 0 5.2"/>
<path d="M19.8 7a7 7 0 0 1 0 10" stroke-opacity=".45"/>''';

const _careers = '''
<rect x="3" y="7" width="18" height="13" rx="3" $_tint/>
<rect x="3" y="7" width="18" height="13" rx="3"/>
<path d="M9 7V5.6A1.6 1.6 0 0 1 10.6 4h2.8A1.6 1.6 0 0 1 15 5.6V7M3.2 12.2c5.5 2.4 12.1 2.4 17.6 0"/>
<rect x="10.5" y="12.4" width="3" height="3" rx=".8" $_dot/>''';

const _police = '''
<path d="M12 3l7.5 3v5.5c0 4.6-3.1 8.1-7.5 9.5-4.4-1.4-7.5-4.9-7.5-9.5V6z" $_tint/>
<path d="M12 3l7.5 3v5.5c0 4.6-3.1 8.1-7.5 9.5-4.4-1.4-7.5-4.9-7.5-9.5V6z"/>
<path d="M12 8.2l1.1 2.3 2.5.3-1.8 1.8.4 2.5-2.2-1.2-2.2 1.2.4-2.5-1.8-1.8 2.5-.3z"/>''';

const _consult = '''
<rect x="3.5" y="5" width="17" height="15.5" rx="3" $_tint/>
<path d="M12.5 20.5h-6a3 3 0 0 1-3-3V8a3 3 0 0 1 3-3h11a3 3 0 0 1 3 3v3.5M8 3v3.6M16 3v3.6M3.5 10h17"/>
<path d="M14 17.2l2.2 2.2 4.3-4.6"/>''';

const _cases = '''
<rect x="3" y="6.5" width="18" height="13.5" rx="3" $_tint/>
<path d="M9 6.5V5a1.5 1.5 0 0 1 1.5-1.5h3A1.5 1.5 0 0 1 15 5v1.5M3 10.5h18"/>
<rect x="3" y="6.5" width="18" height="13.5" rx="3"/>
<path d="M9 14.2h6"/>''';

const _pdf = '''
<path d="M6 3h8l4 4v14a1.5 1.5 0 0 1-1.5 1.5h-10A1.5 1.5 0 0 1 5 21V4.5A1.5 1.5 0 0 1 6.5 3z" $_tint/>
<path d="M14 3v4h4M6.5 3H14l4 4v13.5A1.5 1.5 0 0 1 16.5 22h-10A1.5 1.5 0 0 1 5 20.5v-16A1.5 1.5 0 0 1 6.5 3z"/>
<path d="M8.5 13.5h7M8.5 16.8h4.5"/>''';

const _diary = '''
<path d="M6.5 3h11a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-11a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z" $_tint/>
<path d="M6.5 3h11a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2h-11a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zM8.5 3v18"/>
<path d="M13 3v6l1.75-1.3L16.5 9V3M11.5 13h5M11.5 16.3h3.5"/>''';

const _documents = '''
<path d="M3.5 6.5A2 2 0 0 1 5.5 4.5h4l2 2h7a2 2 0 0 1 2 2v9.5a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z" $_tint/>
<path d="M3.5 6.5A2 2 0 0 1 5.5 4.5h4l2 2h7a2 2 0 0 1 2 2v9.5a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>
<path d="M8 12.5h8M8 15.8h5"/>''';
