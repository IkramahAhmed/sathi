import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

enum BlockKind { text, heading, bullet, quote, code }

class ArticleBlock {
  const ArticleBlock(this.kind, this.text);

  final BlockKind kind;
  final String text;
}

const _kinds = {
  'p': BlockKind.text,
  'h2': BlockKind.heading,
  'h3': BlockKind.heading,
  'h4': BlockKind.heading,
  'li': BlockKind.bullet,
  'blockquote': BlockKind.quote,
  'pre': BlockKind.code,
};

/// Less text than this is a teaser or a notice, not an article.
const _minArticle = 500;

String _clean(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// True for menus and "read more" lists, where most of the words are links.
bool _mostlyLinks(Element element, String text) {
  final linked = element.querySelectorAll('a').fold(0, (sum, a) => sum + _clean(a.text).length);
  return linked > text.length * 0.6;
}

/// Finds the article in a web page, like a browser's reading mode. The words are the
/// website's own and are not changed. Returns an empty list when there is no article.
///
/// [charset] comes from the `content-type` header; without it the page's own is used.
List<ArticleBlock> readArticle(List<int> page, {String? charset}) {
  final document = html.parse(page, encoding: charset);
  document
      .querySelectorAll('script, style, noscript, template, nav, header, footer, aside, form, button, svg, figure, iframe, [hidden], [aria-hidden="true"]')
      .forEach((e) => e.remove());

  // The element that holds the most paragraph text is the article.
  final scores = <Element, double>{};
  for (final p in document.querySelectorAll('p')) {
    final text = _clean(p.text);
    if (text.length < 40 || _mostlyLinks(p, text)) continue;
    var share = 1.0;
    for (var parent = p.parent; parent != null && share > 0.2; parent = parent.parent) {
      scores[parent] = (scores[parent] ?? 0) + text.length * share;
      share *= 0.7;
    }
  }
  if (scores.isEmpty) return const [];
  final article = scores.entries.reduce((a, b) => b.value > a.value ? b : a).key;

  final blocks = <ArticleBlock>[];
  void walk(Element element) {
    for (final child in element.children) {
      final kind = _kinds[child.localName];
      if (kind == null) {
        walk(child);
        continue;
      }
      final text = kind == BlockKind.code ? child.text.trim() : _clean(child.text);
      if (text.isEmpty || _mostlyLinks(child, text)) continue;
      blocks.add(ArticleBlock(kind, text));
    }
  }

  walk(article);
  // A heading with nothing under it belonged to something that was left out.
  while (blocks.isNotEmpty && blocks.last.kind == BlockKind.heading) {
    blocks.removeLast();
  }
  final length = blocks.fold(0, (sum, b) => sum + b.text.length);
  return length < _minArticle ? const [] : blocks;
}
