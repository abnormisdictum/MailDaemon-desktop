import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'api.dart';

/// Shows the server's sanitized HTML of a message with Flutter widgets: no
/// web view, no scripts, no style sheets. Images come through the app's own
/// API client (so they can only come from the chosen server); links ask
/// before opening in the browser.
class HtmlBody extends StatelessWidget {
  const HtmlBody({super.key, required this.source, required this.api, required this.onLink});
  final String source;
  final Api api;
  final void Function(String url) onLink;

  @override
  Widget build(BuildContext context) {
    final doc = html_parser.parse(source);
    final b = _Builder(context, api, onLink);
    final base = DefaultTextStyle.of(context).style.copyWith(fontSize: 14, height: 1.4);
    b.walk(doc.body ?? doc.documentElement!, base, 0);
    b.flush();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: b.out);
  }
}

class _Builder {
  _Builder(this.context, this.api, this.onLink);
  final BuildContext context;
  final Api api;
  final void Function(String) onLink;
  final List<Widget> out = [];
  List<InlineSpan> spans = [];

  static const _skip = {'script', 'style', 'head', 'title', 'meta', 'link', 'noscript', 'iframe', 'object', 'embed', 'form', 'input', 'button', 'select', 'textarea', 'svg'};
  static const _blocks = {
    'p', 'div', 'section', 'article', 'header', 'footer', 'main', 'nav', 'aside', 'center', 'table', 'tbody', 'thead',
    'tfoot', 'tr', 'td', 'th', 'ul', 'ol', 'dl', 'dt', 'dd', 'figure', 'figcaption', 'address', 'details', 'summary', 'caption'
  };

  void flush() {
    // Drop a trailing newline run and blank paragraphs.
    while (spans.isNotEmpty && spans.last is TextSpan && ((spans.last as TextSpan).text ?? 'x').trim().isEmpty && (spans.last as TextSpan).children == null) {
      spans.removeLast();
    }
    if (spans.isEmpty) return;
    out.add(Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: SelectableText.rich(TextSpan(children: spans)),
    ));
    spans = [];
  }

  void walk(dom.Node n, TextStyle style, int depth, {bool pre = false}) {
    if (n is dom.Text) {
      var t = n.text;
      if (!pre) {
        t = t.replaceAll(RegExp(r'\s+'), ' ');
        if (spans.isEmpty) t = t.trimLeft();
        if (t.isEmpty) return;
      }
      spans.add(TextSpan(text: t, style: style));
      return;
    }
    if (n is! dom.Element) {
      for (final c in n.nodes) {
        walk(c, style, depth, pre: pre);
      }
      return;
    }
    final tag = n.localName ?? '';
    if (_skip.contains(tag)) return;
    switch (tag) {
      case 'br':
        spans.add(TextSpan(text: '\n', style: style));
        return;
      case 'hr':
        flush();
        out.add(const Divider());
        return;
      case 'img':
        flush();
        final src = n.attributes['src'] ?? '';
        final alt = n.attributes['alt'] ?? '';
        out.add(_MailImage(api: api, src: src, alt: alt));
        return;
      case 'b' || 'strong':
        _children(n, style.copyWith(fontWeight: FontWeight.bold), depth, pre);
        return;
      case 'i' || 'em' || 'cite' || 'dfn' || 'var':
        _children(n, style.copyWith(fontStyle: FontStyle.italic), depth, pre);
        return;
      case 'u' || 'ins':
        _children(n, style.copyWith(decoration: TextDecoration.underline), depth, pre);
        return;
      case 's' || 'strike' || 'del':
        _children(n, style.copyWith(decoration: TextDecoration.lineThrough), depth, pre);
        return;
      case 'sub' || 'sup' || 'small':
        _children(n, style.copyWith(fontSize: (style.fontSize ?? 14) * 0.85), depth, pre);
        return;
      case 'code' || 'tt' || 'kbd' || 'samp':
        _children(n, style.copyWith(fontFamily: 'monospace', fontFamilyFallback: const ['Menlo', 'Consolas', 'Courier New']), depth, pre);
        return;
      case 'a':
        final href = (n.attributes['href'] ?? '').trim();
        final link = Theme.of(context).colorScheme.primary;
        if (href.isEmpty) {
          _children(n, style, depth, pre);
          return;
        }
        final before = spans.length;
        _children(n, style.copyWith(color: link, decoration: TextDecoration.underline), depth, pre);
        final recognizer = TapGestureRecognizer()..onTap = () => onLink(href);
        final mine = spans.sublist(before);
        spans.length = before;
        spans.add(TextSpan(children: mine, recognizer: recognizer, mouseCursor: SystemMouseCursors.click));
        return;
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        flush();
        final size = {'h1': 24.0, 'h2': 20.0, 'h3': 18.0, 'h4': 16.0, 'h5': 15.0, 'h6': 14.0}[tag]!;
        _children(n, style.copyWith(fontSize: size, fontWeight: FontWeight.bold), depth, pre);
        flush();
        return;
      case 'pre':
        flush();
        _children(n, style.copyWith(fontFamily: 'monospace', fontFamilyFallback: const ['Menlo', 'Consolas', 'Courier New']), depth, true);
        flush();
        return;
      case 'blockquote':
        flush();
        final inner = _Builder(context, api, onLink);
        for (final c in n.nodes) {
          inner.walk(c, style, depth + 1, pre: pre);
        }
        inner.flush();
        if (inner.out.isNotEmpty) {
          out.add(Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: Theme.of(context).colorScheme.outline, width: 3))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: inner.out),
          ));
        }
        return;
      case 'ul' || 'ol':
        flush();
        var i = 0;
        for (final c in n.nodes) {
          if (c is dom.Element && c.localName == 'li') {
            i++;
            flush();
            final bullet = tag == 'ol' ? '$i. ' : '• ';
            spans.add(TextSpan(text: '${'    ' * depth}$bullet', style: style));
            for (final cc in c.nodes) {
              walk(cc, style, depth + 1, pre: pre);
            }
            flush();
          } else {
            walk(c, style, depth, pre: pre);
          }
        }
        flush();
        return;
      case 'li':
        flush();
        spans.add(TextSpan(text: '• ', style: style));
        _children(n, style, depth + 1, pre);
        flush();
        return;
    }
    if (_blocks.contains(tag)) {
      flush();
      _children(n, style, depth, pre);
      flush();
      return;
    }
    _children(n, style, depth, pre);
  }

  void _children(dom.Element n, TextStyle style, int depth, bool pre) {
    for (final c in n.nodes) {
      walk(c, style, depth, pre: pre);
    }
  }
}

class _MailImage extends StatefulWidget {
  const _MailImage({required this.api, required this.src, required this.alt});
  final Api api;
  final String src, alt;
  @override
  State<_MailImage> createState() => _MailImageState();
}

class _MailImageState extends State<_MailImage> {
  Future<Uint8List>? _bytes;

  @override
  void initState() {
    super.initState();
    final path = widget.api.serverPath(widget.src);
    if (path != null) _bytes = widget.api.fetch(path, maxBytes: 15 * 1024 * 1024);
  }

  Widget _placeholder(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(widget.alt.isNotEmpty ? '[${widget.alt}]' : text,
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
      );

  @override
  Widget build(BuildContext context) {
    final f = _bytes;
    if (f == null) return _placeholder('[image not loaded]');
    return FutureBuilder<Uint8List>(
      future: f,
      builder: (context, snap) {
        if (snap.hasError) return _placeholder('[image unavailable]');
        if (!snap.hasData) return const SizedBox(height: 16);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Image.memory(snap.data!, errorBuilder: (_, __, ___) => _placeholder('[image unavailable]')),
            ),
          ),
        );
      },
    );
  }
}
