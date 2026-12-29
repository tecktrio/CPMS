import 'dart:async';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

final Set<String> _preloadedUrls = {};
final Map<String, Future<void>> _preloadFutures = {};
final Set<String> _registeredViewTypes = {};

Future<void> preloadPlatformSignageEmbed(String url) {
  if (!_preloadedUrls.add(url)) {
    return _preloadFutures[url] ?? Future.value();
  }

  final completer = Completer<void>();
  _preloadFutures[url] = completer.future;

  final prefetch = web.HTMLLinkElement()
    ..rel = 'prefetch'
    ..href = url;
  web.document.head?.append(prefetch);

  final bgIframe = web.HTMLIFrameElement()
    ..src = url
    ..style.display = 'none'
    ..style.width = '0'
    ..style.height = '0'
    ..style.border = 'none'
    ..allow = 'autoplay; fullscreen; encrypted-media';

  bgIframe.onLoad.first.then((_) {
    if (!completer.isCompleted) completer.complete();
  });
  bgIframe.onError.first.then((_) {
    if (!completer.isCompleted) completer.complete();
  });
  Timer(const Duration(seconds: 3), () {
    if (!completer.isCompleted) completer.complete();
  });

  web.document.body?.append(bgIframe);
  return completer.future;
}

Widget buildPlatformSignageEmbed(String url) {
  preloadPlatformSignageEmbed(url);
  final viewId = 'screenpilot-iframe-${url.hashCode}';
  if (_registeredViewTypes.add(viewId)) {
    ui_web.platformViewRegistry.registerViewFactory(viewId, (int id) {
      final iframe = web.HTMLIFrameElement()
        ..src = url
        // This is a display-only banner. A DOM iframe can otherwise capture
        // touches intended for Flutter's drawer and modal overlays.
        ..style.setProperty('pointer-events', 'none')
        ..style.display = 'block'
        ..tabIndex = -1
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.overflow = 'hidden'
        ..allow = 'autoplay; fullscreen; encrypted-media';
      return iframe;
    });
  }
  return IgnorePointer(child: HtmlElementView(viewType: viewId));
}
