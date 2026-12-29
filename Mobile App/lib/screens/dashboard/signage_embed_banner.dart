import 'package:cpms_mobile/widgets/cpms_skeleton.dart';
import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'signage_embed_stub.dart'
    if (dart.library.js_interop) 'signage_embed_web.dart';

const String defaultSignageBannerUrl =
    'https://screen.bigburry.com?mirror_id=6b0297693f459479cd863710';

class SignageEmbedBanner extends StatefulWidget {
  final String url;
  final bool isWide;
  final bool visible;

  const SignageEmbedBanner({
    super.key,
    this.url = defaultSignageBannerUrl,
    required this.isWide,
    this.visible = true,
  });

  static final Map<String, WebViewController> _mobileControllers = {};
  static final Map<String, Future<void>> _mobilePreloadFutures = {};

  /// Preloads the banner content in the background at app startup.
  static Future<void> preload([String url = defaultSignageBannerUrl]) {
    if (kIsWeb) {
      return preloadPlatformSignageEmbed(url);
    }
    if (Platform.isAndroid || Platform.isIOS) {
      if (_mobileControllers.containsKey(url)) {
        return _mobilePreloadFutures[url] ?? Future.value();
      }
      final completer = Completer<void>();
      _mobilePreloadFutures[url] = completer.future;
      Timer(const Duration(seconds: 3), () {
        if (!completer.isCompleted) completer.complete();
      });

      _mobileControllers[url] = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (!completer.isCompleted) completer.complete();
            },
            onWebResourceError: (_) {
              if (!completer.isCompleted) completer.complete();
            },
          ),
        )
        ..loadRequest(Uri.parse(url));
      return completer.future;
    }
    return Future.value();
  }

  @override
  State<SignageEmbedBanner> createState() => _SignageEmbedBannerState();
}

class _SignageEmbedBannerState extends State<SignageEmbedBanner> {
  WebViewController? _mobileController;
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    final ready = SignageEmbedBanner.preload(widget.url);
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      _waiting = true;
      ready.whenComplete(() {
        if (mounted) setState(() => _waiting = false);
      });
      _mobileController = SignageEmbedBanner._mobileControllers[widget.url];
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = widget.isWide || constraints.maxWidth >= 600;
        return Container(
          width: double.infinity,
          constraints: BoxConstraints(
            maxHeight: wide ? 220 : 160,
          ),
          child: AspectRatio(
            aspectRatio: wide ? (16 / 5.2) : (16 / 6.5),
            child: ClipRRect(
              borderRadius: AppTheme.componentCorners,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_waiting)
                    const CpmsSkeleton(height: double.infinity, label: 'Loading banner')
                  else if (kIsWeb)
                    buildPlatformSignageEmbed(widget.url)
                  else if (_mobileController != null)
                    WebViewWidget(controller: _mobileController!)
                  else
                    Image.asset(
                      'assets/images/banner_ad.jpg',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Color(0xFF394653),
                          child: const Center(
                            child: Icon(
                              Icons.precision_manufacturing_outlined,
                              size: 48,
                              color: Colors.white54,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
