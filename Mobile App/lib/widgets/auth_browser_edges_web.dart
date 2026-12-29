import 'package:web/web.dart' as web;

void setAuthBrowserEdges(bool active) {
  final root = web.document.documentElement;
  web.document.getElementById('foodop-mobile-theme')?.setAttribute(
    'content', active ? '#14271E' : '#181B20',
  );
  if (active) {
    root?.setAttribute('data-foodop-auth', 'true');
  } else {
    root?.removeAttribute('data-foodop-auth');
  }
}
