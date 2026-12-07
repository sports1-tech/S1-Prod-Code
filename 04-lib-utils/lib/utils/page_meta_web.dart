// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

/// Updates the tab title, description, canonical link, and share tags so each
/// route is indexed with its own title instead of the site-wide default.
void applyPageMeta({
  required String title,
  required String description,
  required String path,
}) {
  final url = 'https://sports1.co.in${path == '/' ? '/' : path}';
  html.document.title = 'Sports1 - Play.Compete.Connect';
  _meta('name', 'description', description);
  _meta('property', 'og:title', title);
  _meta('property', 'og:description', description);
  _meta('property', 'og:url', url);
  _meta('name', 'twitter:title', title);
  _meta('name', 'twitter:description', description);
  final canonical = html.document.getElementById('sports1-canonical');
  if (canonical is html.LinkElement) canonical.href = url;
}

void _meta(String attr, String key, String content) {
  final head = html.document.head;
  if (head == null) return;
  var el = head.querySelector('meta[$attr="$key"]');
  if (el == null) {
    el = html.MetaElement()..setAttribute(attr, key);
    head.append(el);
  }
  el.setAttribute('content', content);
}
