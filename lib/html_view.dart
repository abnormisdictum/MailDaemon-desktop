import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'api.dart';

/// Shows the server's sanitized HTML of a message with Flutter widgets: no
/// web view, no scripts. It understands the parts of HTML and CSS that mail
/// uses: tables for layout, inline styles, simple style sheet rules (tag,
/// class and id selectors), colours, sizes, padding, borders, alignment.
/// Images come through the app's own API client, so they can only come from
/// the chosen server; links ask before they open in the browser. Mail is
/// written for a light page, so it is drawn on white.
class HtmlBody extends StatelessWidget {
  const HtmlBody({super.key, required this.source, required this.api, required this.onLink});
  final String source;
  final Api api;
  final void Function(String url) onLink;

  @override
  Widget build(BuildContext context) {
    final doc = html_parser.parse(source);
    final sheet = _Sheet.fromDocument(doc);
    final body = doc.body ?? doc.documentElement!;
    final bodyDecl = sheet.declsFor(body);
    final bg = _color(bodyDecl['background-color'] ?? bodyDecl['background']) ?? Colors.white;
    final base = TextStyle(
      color: const Color(0xFF202124),
      fontSize: 14,
      height: 1.4,
      fontFamilyFallback: const ['Segoe UI', 'Roboto', 'Helvetica', 'Arial', 'sans-serif'],
    );
    final shared = _Shared(context, api, onLink, sheet);
    final b = _Builder(shared);
    b.walkChildren(body, _Ctx(base, TextAlign.start), bodyDecl);
    b.flush();
    return Container(
      color: bg,
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: b.out),
    );
  }
}

// ---- CSS ----

const _named = <String, int>{
  'black': 0xFF000000, 'white': 0xFFFFFFFF, 'red': 0xFFFF0000, 'green': 0xFF008000, 'blue': 0xFF0000FF,
  'gray': 0xFF808080, 'grey': 0xFF808080, 'silver': 0xFFC0C0C0, 'yellow': 0xFFFFFF00, 'orange': 0xFFFFA500,
  'purple': 0xFF800080, 'navy': 0xFF000080, 'maroon': 0xFF800000, 'teal': 0xFF008080, 'lime': 0xFF00FF00,
  'aqua': 0xFF00FFFF, 'fuchsia': 0xFFFF00FF, 'olive': 0xFF808000, 'transparent': 0x00000000,
  'lightgray': 0xFFD3D3D3, 'lightgrey': 0xFFD3D3D3, 'darkgray': 0xFFA9A9A9, 'whitesmoke': 0xFFF5F5F5,
};

Color? _color(String? v) {
  if (v == null) return null;
  var s = v.trim().toLowerCase();
  if (s.isEmpty) return null;
  // A background shorthand: take the colour word.
  if (s.contains(' ') && !s.startsWith('rgb')) {
    for (final part in s.split(RegExp(r'\s+'))) {
      final c = _color(part);
      if (c != null) return c;
    }
    return null;
  }
  if (_named.containsKey(s)) return Color(_named[s]!);
  if (s.startsWith('#')) {
    s = s.substring(1);
    if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
    if (s.length == 6) {
      final n = int.tryParse(s, radix: 16);
      return n == null ? null : Color(0xFF000000 | n);
    }
    if (s.length == 8) {
      final n = int.tryParse(s, radix: 16);
      return n == null ? null : Color(((n & 0xFF) << 24) | (n >> 8));
    }
    return null;
  }
  final m = RegExp(r'^rgba?\(\s*([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)(?:[ ,/]+([\d.]+%?))?\s*\)$').firstMatch(s);
  if (m != null) {
    int ch(String x) => double.parse(x).round().clamp(0, 255);
    var a = 1.0;
    final av = m.group(4);
    if (av != null) a = av.endsWith('%') ? (double.tryParse(av.replaceAll('%', '')) ?? 100) / 100 : (double.tryParse(av) ?? 1);
    return Color.fromRGBO(ch(m.group(1)!), ch(m.group(2)!), ch(m.group(3)!), a.clamp(0, 1));
  }
  return null;
}

/// A length in logical pixels, or null for auto, percentages (without a
/// basis) and anything unreadable.
double? _len(String? v, double em, {double? basis}) {
  if (v == null) return null;
  final s = v.trim().toLowerCase();
  if (s.isEmpty || s == 'auto' || s == 'inherit' || s == 'initial') return null;
  final m = RegExp(r'^(-?[\d.]+)\s*(px|pt|em|rem|%|)$').firstMatch(s);
  if (m == null) return null;
  final n = double.tryParse(m.group(1)!);
  if (n == null) return null;
  switch (m.group(2)) {
    case 'pt':
      return n * 4 / 3;
    case 'em' || 'rem':
      return n * em;
    case '%':
      return basis == null ? null : basis * n / 100;
    default:
      return n;
  }
}

EdgeInsets _box(Map<String, String> d, String prop, double em) {
  double top = 0, right = 0, bottom = 0, left = 0;
  final sh = d[prop];
  if (sh != null) {
    final p = sh.trim().split(RegExp(r'\s+')).map((e) => _len(e, em) ?? 0.0).toList();
    if (p.length == 1) {
      top = right = bottom = left = p[0];
    } else if (p.length == 2) {
      top = bottom = p[0];
      left = right = p[1];
    } else if (p.length == 3) {
      top = p[0];
      left = right = p[1];
      bottom = p[2];
    } else if (p.length >= 4) {
      top = p[0];
      right = p[1];
      bottom = p[2];
      left = p[3];
    }
  }
  top = _len(d['$prop-top'], em) ?? top;
  right = _len(d['$prop-right'], em) ?? right;
  bottom = _len(d['$prop-bottom'], em) ?? bottom;
  left = _len(d['$prop-left'], em) ?? left;
  return EdgeInsets.fromLTRB(left.clamp(0, 400), top.clamp(0, 400), right.clamp(0, 400), bottom.clamp(0, 400));
}

BorderSide _side(String? v, double em) {
  if (v == null) return BorderSide.none;
  final s = v.toLowerCase();
  if (s.contains('none') || s.contains('hidden')) return BorderSide.none;
  double w = 1;
  Color c = const Color(0xFF999999);
  for (final part in s.split(RegExp(r'\s+(?![^(]*\))'))) {
    final l = _len(part, em);
    if (l != null) {
      w = l;
      continue;
    }
    final col = _color(part);
    if (col != null) c = col;
  }
  if (w <= 0) return BorderSide.none;
  return BorderSide(width: w, color: c);
}

class _Rule {
  _Rule(this.tag, this.id, this.classes, this.decls, this.spec, this.order);
  final String? tag, id;
  final List<String> classes;
  final Map<String, String> decls;
  final int spec, order;

  bool matches(dom.Element e) {
    if (tag != null && tag != e.localName) return false;
    if (id != null && e.id != id) return false;
    if (classes.isNotEmpty) {
      final have = e.classes;
      for (final c in classes) {
        if (!have.contains(c)) return false;
      }
    }
    return true;
  }
}

Map<String, String> _parseDecls(String text) {
  final out = <String, String>{};
  for (final part in text.split(';')) {
    final i = part.indexOf(':');
    if (i < 0) continue;
    final k = part.substring(0, i).trim().toLowerCase();
    var v = part.substring(i + 1).trim();
    if (k.isEmpty || v.isEmpty) continue;
    v = v.replaceAll(RegExp(r'\s*!important', caseSensitive: false), '');
    out[k] = v;
  }
  return out;
}

class _Sheet {
  _Sheet(this.rules);
  final List<_Rule> rules;

  factory _Sheet.fromDocument(dom.Document doc) {
    final rules = <_Rule>[];
    var order = 0;
    for (final style in doc.getElementsByTagName('style')) {
      var css = style.text.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');
      css = _dropAtRules(css);
      for (final m in RegExp(r'([^{}]+)\{([^{}]*)\}').allMatches(css)) {
        final decls = _parseDecls(m.group(2)!);
        if (decls.isEmpty) continue;
        final important = m.group(2)!.contains('!important') ? 1000 : 0;
        for (final raw in m.group(1)!.split(',')) {
          final sel = raw.trim();
          final sm = RegExp(r'^([a-zA-Z][a-zA-Z0-9]*|\*)?((?:[.#][\w-]+)*)$').firstMatch(sel);
          if (sm == null) continue; // combinators, pseudo-classes, attributes: not supported
          final tag = (sm.group(1) == null || sm.group(1) == '*') ? null : sm.group(1)!.toLowerCase();
          String? id;
          final classes = <String>[];
          for (final p in RegExp(r'([.#])([\w-]+)').allMatches(sm.group(2) ?? '')) {
            if (p.group(1) == '#') {
              id = p.group(2);
            } else {
              classes.add(p.group(2)!);
            }
          }
          final spec = (id != null ? 100 : 0) + classes.length * 10 + (tag != null ? 1 : 0) + important;
          rules.add(_Rule(tag, id, classes, decls, spec, order++));
        }
      }
    }
    rules.sort((a, b) => a.spec != b.spec ? a.spec.compareTo(b.spec) : a.order.compareTo(b.order));
    return _Sheet(rules);
  }

  static String _dropAtRules(String css) {
    final out = StringBuffer();
    var i = 0;
    while (i < css.length) {
      if (css[i] == '@') {
        final semi = css.indexOf(';', i);
        final brace = css.indexOf('{', i);
        if (brace < 0 || (semi >= 0 && semi < brace)) {
          i = semi < 0 ? css.length : semi + 1;
          continue;
        }
        var depth = 0;
        var j = brace;
        for (; j < css.length; j++) {
          if (css[j] == '{') depth++;
          if (css[j] == '}') {
            depth--;
            if (depth == 0) break;
          }
        }
        i = j + 1;
        continue;
      }
      out.write(css[i]);
      i++;
    }
    return out.toString();
  }

  /// The element's own declarations: presentational attributes first, then
  /// style sheet rules by specificity, then the style attribute.
  Map<String, String> declsFor(dom.Element e) {
    final d = <String, String>{};
    final a = e.attributes;
    if (a['bgcolor'] != null) d['background-color'] = a['bgcolor']!;
    if (a['color'] != null && e.localName == 'font') d['color'] = a['color']!;
    if (a['width'] != null && e.localName != 'img') d['width'] = a['width']!;
    if (a['align'] != null) {
      final al = a['align']!.toLowerCase();
      if (e.localName == 'table' || e.localName == 'img') {
        d['x-align'] = al;
      } else {
        d['text-align'] = al;
      }
    }
    if (a['valign'] != null) d['vertical-align'] = a['valign']!;
    for (final r in rules) {
      if (r.matches(e)) d.addAll(r.decls);
    }
    final st = a['style'];
    if (st != null && st.isNotEmpty) d.addAll(_parseDecls(st));
    return d;
  }
}

// ---- building ----

class _Shared {
  _Shared(this.context, this.api, this.onLink, this.sheet);
  final BuildContext context;
  final Api api;
  final void Function(String) onLink;
  final _Sheet sheet;
}

class _Ctx {
  _Ctx(this.text, this.align);
  final TextStyle text;
  final TextAlign align;
  _Ctx with_(TextStyle t, [TextAlign? a]) => _Ctx(t, a ?? align);
}

const _skip = {'script', 'style', 'head', 'title', 'meta', 'link', 'noscript', 'iframe', 'object', 'embed', 'form', 'input', 'button', 'select', 'textarea', 'svg', 'template'};
const _blockTags = {
  'p', 'div', 'section', 'article', 'header', 'footer', 'main', 'nav', 'aside', 'center', 'dl', 'dt', 'dd', 'figure',
  'figcaption', 'address', 'details', 'summary', 'caption', 'fieldset', 'legend', 'body', 'html',
};
const _mono = ['Menlo', 'Consolas', 'Courier New', 'monospace'];

class _Builder {
  _Builder(this.sh);
  final _Shared sh;
  final List<Widget> out = [];
  List<InlineSpan> spans = [];
  TextAlign _runAlign = TextAlign.start;

  BuildContext get context => sh.context;

  void flush() {
    while (spans.isNotEmpty && spans.last is TextSpan && ((spans.last as TextSpan).text ?? 'x').trim().isEmpty && (spans.last as TextSpan).children == null) {
      spans.removeLast();
    }
    if (spans.isEmpty) return;
    out.add(Text.rich(TextSpan(children: spans), textAlign: _runAlign));
    spans = [];
  }

  void _addBlock(Widget w) {
    flush();
    out.add(w);
  }

  void walkChildren(dom.Node n, _Ctx ctx, Map<String, String> decl, {bool pre = false}) {
    for (final c in n.nodes) {
      walk(c, ctx, pre: pre);
    }
  }

  /// The text style and alignment an element passes to its children.
  _Ctx _inherit(dom.Element e, Map<String, String> d, _Ctx ctx) {
    var t = ctx.text;
    final em = t.fontSize ?? 14;
    final color = _color(d['color']);
    final fs = _len(d['font-size'], em);
    final fw = d['font-weight']?.toLowerCase();
    final fst = d['font-style']?.toLowerCase();
    final fam = d['font-family']?.toLowerCase();
    final deco = d['text-decoration']?.toLowerCase() ?? '';
    final lh = d['line-height'];
    double? height;
    if (lh != null) {
      final n = double.tryParse(lh);
      if (n != null) {
        height = n;
      } else {
        final px = _len(lh, em);
        if (px != null && fs != null && fs > 0) {
          height = px / fs;
        } else if (px != null) {
          height = px / em;
        }
      }
    }
    // The old <font size=1..7>.
    double? fontTagSize;
    if (e.localName == 'font') {
      final n = int.tryParse(e.attributes['size'] ?? '');
      if (n != null) fontTagSize = const [10.0, 10.0, 13.0, 14.0, 18.0, 24.0, 32.0, 48.0][n.clamp(0, 7)];
    }
    t = t.copyWith(
      color: color,
      fontSize: fs ?? fontTagSize,
      fontWeight: fw == null ? null : (fw == 'bold' || fw == 'bolder' || (int.tryParse(fw) ?? 400) >= 600 ? FontWeight.bold : FontWeight.normal),
      fontStyle: fst == null ? null : (fst == 'italic' || fst == 'oblique' ? FontStyle.italic : FontStyle.normal),
      height: height,
      decoration: deco.contains('underline')
          ? TextDecoration.underline
          : deco.contains('line-through')
              ? TextDecoration.lineThrough
              : (deco.contains('none') ? TextDecoration.none : null),
      fontFamily: fam != null && RegExp(r'mono|courier|consolas').hasMatch(fam) ? 'monospace' : null,
      fontFamilyFallback: fam != null && RegExp(r'mono|courier|consolas').hasMatch(fam) ? _mono : null,
    );
    TextAlign? al;
    switch (d['text-align']?.toLowerCase()) {
      case 'center':
        al = TextAlign.center;
      case 'right':
        al = TextAlign.right;
      case 'left' || 'start':
        al = TextAlign.start;
      case 'justify':
        al = TextAlign.start;
    }
    return ctx.with_(t, al);
  }

  bool _hidden(Map<String, String> d) {
    if ((d['display'] ?? '').toLowerCase() == 'none') return true;
    if ((d['visibility'] ?? '').toLowerCase() == 'hidden') return true;
    if ((d['mso-hide'] ?? '').toLowerCase() == 'all') return true;
    final fs = d['font-size'];
    if (fs != null && (_len(fs, 14) ?? 1) == 0) return true;
    final mh = d['max-height'];
    if (mh != null && _len(mh, 14) == 0) return true;
    return false;
  }

  void walk(dom.Node n, _Ctx ctx, {bool pre = false}) {
    if (n is dom.Text) {
      var t = n.text;
      if (!pre) {
        t = t.replaceAll(RegExp(r'[ \t\r\n\f]+'), ' ');
        if (spans.isEmpty) t = t.trimLeft();
        if (t.isEmpty) return;
      }
      if (spans.isEmpty) _runAlign = ctx.align;
      spans.add(TextSpan(text: t, style: ctx.text));
      return;
    }
    if (n is! dom.Element) return;
    final tag = n.localName ?? '';
    if (_skip.contains(tag)) return;
    final d = sh.sheet.declsFor(n);
    if (_hidden(d)) return;
    var c = _inherit(n, d, ctx);
    final em = ctx.text.fontSize ?? 14;

    switch (tag) {
      case 'br':
        spans.add(TextSpan(text: '\n', style: ctx.text));
        return;
      case 'hr':
        _addBlock(const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Divider(height: 1, color: Color(0xFFCCCCCC))));
        return;
      case 'img':
        _addBlock(_image(n, d, c));
        return;
      case 'b' || 'strong' || 'th':
        c = c.with_(c.text.copyWith(fontWeight: FontWeight.bold));
      case 'i' || 'em' || 'cite' || 'dfn' || 'var':
        c = c.with_(c.text.copyWith(fontStyle: FontStyle.italic));
      case 'u' || 'ins':
        c = c.with_(c.text.copyWith(decoration: TextDecoration.underline));
      case 's' || 'strike' || 'del':
        c = c.with_(c.text.copyWith(decoration: TextDecoration.lineThrough));
      case 'small' || 'sub' || 'sup':
        c = c.with_(c.text.copyWith(fontSize: (c.text.fontSize ?? 14) * 0.85));
      case 'code' || 'tt' || 'kbd' || 'samp':
        c = c.with_(c.text.copyWith(fontFamily: 'monospace', fontFamilyFallback: _mono));
      case 'center':
        c = c.with_(c.text, TextAlign.center);
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final size = {'h1': 2.0, 'h2': 1.5, 'h3': 1.17, 'h4': 1.0, 'h5': 0.83, 'h6': 0.67}[tag]!;
        c = c.with_(c.text.copyWith(fontSize: d['font-size'] == null ? em * size : null, fontWeight: FontWeight.bold));
    }

    if (tag == 'a') {
      final href = (n.attributes['href'] ?? '').trim();
      if (href.isEmpty) {
        for (final ch in n.nodes) {
          walk(ch, c, pre: pre);
        }
        return;
      }
      final link = d['color'] != null ? c.text : c.text.copyWith(color: const Color(0xFF1155CC));
      final deco = d['text-decoration'] != null ? c.text.decoration : TextDecoration.underline;
      final before = spans.length;
      // A link that wraps a block (a button made of a table, an image) is
      // handled as a block whose content is clickable as a whole.
      final blockInside = n.nodes.any((x) => x is dom.Element && (x.localName == 'table' || x.localName == 'div' || x.localName == 'p' || x.localName == 'img'));
      if (blockInside) {
        final inner = _Builder(sh);
        for (final ch in n.nodes) {
          inner.walk(ch, c, pre: pre);
        }
        inner.flush();
        flush();
        if (inner.out.isNotEmpty) {
          out.add(MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => sh.onLink(href),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: inner.out),
            ),
          ));
        }
        return;
      }
      for (final ch in n.nodes) {
        walk(ch, c.with_(link.copyWith(decoration: deco)), pre: pre);
      }
      final recognizer = TapGestureRecognizer()..onTap = () => sh.onLink(href);
      final mine = spans.sublist(before);
      spans.length = before;
      if (mine.isNotEmpty) {
        if (before == 0) _runAlign = c.align;
        spans.add(TextSpan(children: mine, recognizer: recognizer, mouseCursor: SystemMouseCursors.click));
      }
      return;
    }

    switch (tag) {
      case 'pre':
        _block(n, d, c.with_(c.text.copyWith(fontFamily: 'monospace', fontFamilyFallback: _mono)), pre: true);
        return;
      case 'blockquote':
        final inner = _Builder(sh);
        inner.walkChildren(n, c, d);
        inner.flush();
        if (inner.out.isNotEmpty) {
          _addBlock(Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.only(left: 12),
            decoration: const BoxDecoration(border: Border(left: BorderSide(color: Color(0xFFBBBBBB), width: 3))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: inner.out),
          ));
        }
        return;
      case 'ul' || 'ol':
        _list(n, tag == 'ol', c, 0);
        return;
      case 'li':
        _list(n.parent ?? n, false, c, 0, only: n);
        return;
      case 'table':
        _table(n, d, c);
        return;
      case 'tbody' || 'thead' || 'tfoot':
        for (final ch in n.nodes) {
          walk(ch, c);
        }
        return;
      case 'tr':
        _row(n, c, null);
        return;
      case 'td' || 'th':
        _block(n, d, c);
        return;
    }

    final display = (d['display'] ?? '').toLowerCase();
    final isBlock = _blockTags.contains(tag) || display == 'block' || display == 'table' || display == 'flex';
    if (isBlock || _hasBoxStyle(d)) {
      _block(n, d, c, pre: pre, topMargin: tag == 'p' ? em * 0.6 : 0);
    } else {
      for (final ch in n.nodes) {
        walk(ch, c, pre: pre);
      }
    }
  }

  bool _hasBoxStyle(Map<String, String> d) =>
      d.containsKey('background-color') && (d['display'] ?? '') == 'block' || (d['display'] ?? '') == 'inline-block' && d.containsKey('padding');

  /// A block: its own paragraph(s), with the box the CSS describes.
  void _block(dom.Element n, Map<String, String> d, _Ctx c, {bool pre = false, double topMargin = 0}) {
    final inner = _Builder(sh);
    for (final ch in n.nodes) {
      inner.walk(ch, c, pre: pre);
    }
    inner.flush();
    flush();
    final w = _boxed(n, d, c.text.fontSize ?? 14, inner.out, topMargin: topMargin);
    if (w != null) out.add(w);
  }

  Widget? _boxed(dom.Element n, Map<String, String> d, double em, List<Widget> kids, {double topMargin = 0, EdgeInsets extraPad = EdgeInsets.zero}) {
    final width = _len(d['width'], em);
    final minH = _len(d['height'], em) ?? _len(d['min-height'], em);
    if (kids.isEmpty && (minH == null || minH <= 0)) return null;
    final bg = _color(d['background-color'] ?? d['background']);
    final pad = _box(d, 'padding', em) + extraPad;
    var mar = _box(d, 'margin', em);
    if (topMargin > mar.top) mar = mar.copyWith(top: topMargin);
    final border = Border(
      top: _side(d['border-top'] ?? d['border'], em),
      right: _side(d['border-right'] ?? d['border'], em),
      bottom: _side(d['border-bottom'] ?? d['border'], em),
      left: _side(d['border-left'] ?? d['border'], em),
    );
    final hasBorder = border.top != BorderSide.none || border.right != BorderSide.none || border.bottom != BorderSide.none || border.left != BorderSide.none;
    final radius = _len(d['border-radius'], em);
    Widget child = kids.length == 1 && pad == EdgeInsets.zero && bg == null && !hasBorder && minH == null
        ? kids.first
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: kids);
    if (bg != null || hasBorder || pad != EdgeInsets.zero || (minH != null && minH > 0)) {
      child = Container(
        constraints: minH != null && minH > 0 ? BoxConstraints(minHeight: minH.clamp(0, 2000)) : null,
        padding: pad,
        decoration: (bg != null || hasBorder)
            ? BoxDecoration(color: bg, border: hasBorder ? border : null, borderRadius: radius != null && radius > 0 ? BorderRadius.circular(radius.clamp(0, 60)) : null)
            : null,
        child: child,
      );
    }
    final maxW = _len(d['max-width'], em);
    final cap = width ?? maxW;
    if (cap != null && cap > 0) {
      final centered = (d['margin'] ?? '').contains('auto') || d['margin-left'] == 'auto' || d['x-align'] == 'center';
      final right = d['x-align'] == 'right' || (d['margin-left'] == 'auto' && d['margin-right'] != 'auto');
      child = Align(
        alignment: centered ? Alignment.topCenter : (right ? Alignment.topRight : Alignment.topLeft),
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: cap), child: child),
      );
    }
    if (mar != EdgeInsets.zero) child = Padding(padding: mar, child: child);
    return child;
  }

  void _list(dom.Element list, bool ordered, _Ctx c, int depth, {dom.Element? only}) {
    flush();
    var i = 0;
    final Iterable<dom.Node> items = only != null ? [only] : list.nodes;
    for (final ch in items) {
      if (ch is dom.Element && ch.localName == 'li') {
        i++;
        final d = sh.sheet.declsFor(ch);
        if (_hidden(d)) continue;
        final cc = _inherit(ch, d, c);
        final inner = _Builder(sh);
        for (final x in ch.nodes) {
          if (x is dom.Element && (x.localName == 'ul' || x.localName == 'ol')) {
            inner.flush();
            inner._list(x, x.localName == 'ol', cc, depth + 1);
          } else {
            inner.walk(x, cc);
          }
        }
        inner.flush();
        if (inner.out.isEmpty) continue;
        out.add(Padding(
          padding: EdgeInsets.only(left: 18.0 + depth * 18, top: 2, bottom: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 22, child: Text(ordered ? '$i.' : '•', style: cc.text, textAlign: TextAlign.end)),
            const SizedBox(width: 6),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: inner.out)),
          ]),
        ));
      } else if (ch is dom.Element && (ch.localName == 'ul' || ch.localName == 'ol')) {
        _list(ch, ch.localName == 'ol', c, depth + 1);
      }
    }
  }

  void _table(dom.Element t, Map<String, String> d, _Ctx c) {
    final rows = <dom.Element>[];
    void collect(dom.Element e) {
      for (final ch in e.children) {
        final n = ch.localName;
        if (n == 'tr') {
          rows.add(ch);
        } else if (n == 'tbody' || n == 'thead' || n == 'tfoot') {
          collect(ch);
        }
      }
    }

    collect(t);
    final cellPad = double.tryParse(t.attributes['cellpadding'] ?? '');
    final inner = _Builder(sh);
    for (final r in rows) {
      final rd = sh.sheet.declsFor(r);
      if (_hidden(rd)) continue;
      inner._row(r, _inherit(r, rd, c), cellPad);
    }
    inner.flush();
    flush();
    final border = double.tryParse(t.attributes['border'] ?? '') ?? 0;
    final dd = Map<String, String>.from(d);
    if (border > 0 && !dd.containsKey('border')) dd['border'] = '${border}px solid #cccccc';
    // A table's width attribute caps it; with none it fills the line.
    final w = _boxed(t, dd, c.text.fontSize ?? 14, inner.out);
    if (w != null) out.add(w);
  }

  void _row(dom.Element tr, _Ctx c, double? cellPad) {
    final cells = tr.children.where((e) => e.localName == 'td' || e.localName == 'th').toList();
    if (cells.isEmpty) return;
    final widgets = <Widget>[];
    final flexes = <double>[];
    var known = 0.0, knownCount = 0;
    final raw = <double?>[];
    for (final cell in cells) {
      final d = sh.sheet.declsFor(cell);
      final wv = (d['width'] ?? '').trim();
      double? f;
      if (wv.endsWith('%')) {
        f = (double.tryParse(wv.replaceAll('%', '')) ?? 0) * 10;
      } else {
        f = _len(wv, 14);
      }
      if (f != null && f > 0) {
        known += f;
        knownCount++;
      } else {
        f = null;
      }
      raw.add(f);
    }
    final avg = knownCount > 0 ? known / knownCount : 100.0;
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      final d = sh.sheet.declsFor(cell);
      if (_hidden(d)) continue;
      var cc = _inherit(cell, d, c);
      if (cell.localName == 'th') cc = cc.with_(cc.text.copyWith(fontWeight: FontWeight.bold));
      final inner = _Builder(sh);
      for (final ch in cell.nodes) {
        inner.walk(ch, cc);
      }
      inner.flush();
      final dd = Map<String, String>.from(d)..remove('width');
      final pad = cellPad != null && !dd.containsKey('padding') ? EdgeInsets.all(cellPad) : EdgeInsets.zero;
      final colspan = int.tryParse(cell.attributes['colspan'] ?? '') ?? 1;
      final w = _boxed(cell, dd, cc.text.fontSize ?? 14, inner.out, extraPad: pad) ?? const SizedBox.shrink();
      widgets.add(w);
      flexes.add((raw[i] ?? avg) * (colspan.clamp(1, 12)));
    }
    if (widgets.isEmpty) return;
    flush();
    if (widgets.length == 1) {
      out.add(widgets.first);
      return;
    }
    final mid = (sh.sheet.declsFor(cells.first)['vertical-align'] ?? '').toLowerCase() == 'middle';
    final total = flexes.fold<double>(0, (a, b) => a + b);
    out.add(Row(
      crossAxisAlignment: mid ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < widgets.length; i++)
          Expanded(flex: ((flexes[i] / total) * 1000).round().clamp(1, 1000), child: widgets[i]),
      ],
    ));
  }

  Widget _image(dom.Element n, Map<String, String> d, _Ctx c) {
    final w = _len(n.attributes['width'], 14) ?? _len(d['width'], 14);
    final h = _len(n.attributes['height'], 14) ?? _len(d['height'], 14);
    final maxW = _len(d['max-width'], 14);
    final centered = c.align == TextAlign.center || d['x-align'] == 'center';
    final right = c.align == TextAlign.right || d['x-align'] == 'right';
    return Align(
      alignment: centered ? Alignment.center : (right ? Alignment.centerRight : Alignment.centerLeft),
      child: _MailImage(api: sh.api, src: n.attributes['src'] ?? '', alt: n.attributes['alt'] ?? '', width: w, height: h, maxWidth: maxW, textStyle: c.text),
    );
  }
}

class _MailImage extends StatefulWidget {
  const _MailImage({required this.api, required this.src, required this.alt, this.width, this.height, this.maxWidth, required this.textStyle});
  final Api api;
  final String src, alt;
  final double? width, height, maxWidth;
  final TextStyle textStyle;
  @override
  State<_MailImage> createState() => _MailImageState();
}

class _Loaded {
  _Loaded(this.bytes, this.w, this.h);
  final Uint8List bytes;
  final double w, h;
}

class _MailImageState extends State<_MailImage> {
  Future<_Loaded>? _load;

  @override
  void initState() {
    super.initState();
    final path = widget.api.serverPath(widget.src);
    if (path != null) {
      _load = () async {
        final bytes = await widget.api.fetch(path, maxBytes: 15 * 1024 * 1024);
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        final r = _Loaded(bytes, frame.image.width.toDouble(), frame.image.height.toDouble());
        frame.image.dispose();
        codec.dispose();
        return r;
      }();
    }
  }

  Widget _alt(String fallback) {
    if (widget.alt.isEmpty) return const SizedBox.shrink();
    return Text(widget.alt, style: widget.textStyle.copyWith(fontSize: 12, color: const Color(0xFF777777)));
  }

  @override
  Widget build(BuildContext context) {
    final f = _load;
    if (f == null) return _alt('[image not loaded]');
    return FutureBuilder<_Loaded>(
      future: f,
      builder: (context, snap) {
        if (snap.hasError) return _alt('[image unavailable]');
        final img = snap.data;
        if (img == null) {
          return SizedBox(width: widget.width ?? 24, height: widget.height ?? 16);
        }
        return LayoutBuilder(builder: (context, box) {
          final avail = box.maxWidth.isFinite ? box.maxWidth : 800.0;
          var w = widget.width;
          var h = widget.height;
          if (w == null && h == null) {
            w = img.w;
            h = img.h;
          } else if (w == null) {
            w = h! * img.w / img.h;
          } else if (h == null) {
            h = w * img.h / img.w;
          }
          var cap = avail;
          if (widget.maxWidth != null && widget.maxWidth! < cap) cap = widget.maxWidth!;
          if (w > cap) {
            h = h * cap / w;
            w = cap;
          }
          return SizedBox(
            width: w,
            height: h,
            child: Image.memory(img.bytes, fit: BoxFit.fill, filterQuality: FilterQuality.medium, errorBuilder: (_, __, ___) => _alt('[image unavailable]')),
          );
        });
      },
    );
  }
}
