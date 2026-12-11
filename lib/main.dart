
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'config.dart';

const String kPullHookJs = '''
(function(){
  if (window.__catalogPullHook) return;
  window.__catalogPullHook = true;
  var startY = null;
  document.addEventListener('touchstart', function(e){
    startY = (window.scrollY <= 0 && e.touches.length === 1)
      ? e.touches[0].clientY
      : null;
  }, {passive: true});
  document.addEventListener('touchend', function(e){
    if (startY === null) return;
    if (e.changedTouches[0].clientY - startY > 110) {
      NativeBridge.postMessage(JSON.stringify({action: 'pull'}));
    }
    startY = null;
  }, {passive: true});
})();
''';

void main() {
  runApp(const CatalogApp());
}

class CatalogApp extends StatelessWidget {
  const CatalogApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Каталог',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.dark(
          surface: const Color(0xFF382D1E),
          onSurface: const Color(0xFFE4E2DA),
          primary: const Color(0xFFBDA38B),
          onPrimary: const Color(0xFF2B2216),
        ),
        scaffoldBackgroundColor: const Color(0xFF2B2216),
      ),
      home: const WebViewScreen(),
    );
  }
}

class WebViewScreen extends StatefulWidget {
  const WebViewScreen({super.key});

  @override
  State<WebViewScreen> createState() => _WebViewScreenState();
}

class _WebViewScreenState extends State<WebViewScreen> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _hasLoadedOnce = false;
  bool _hasLoadError = false;
  String _errorDescription = '';

  @override
  void initState() {
    super.initState();
    _controller = _buildController();
  }

  WebViewController _buildController() {
    final PlatformWebViewControllerCreationParams params =
        WebViewPlatform.instance is WebKitWebViewPlatform
            ? WebKitWebViewControllerCreationParams()
            : const PlatformWebViewControllerCreationParams();

    final WebViewController controller = WebViewController.fromPlatformCreationParams(
      params,
    )
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'NativeBridge',
        onMessageReceived: _handleBridgeMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (String url) {
            setState(() {
              _isLoading = true;
              _hasLoadError = false;
              _errorDescription = '';
            });
          },
          onPageFinished: (String url) {
            setState(() {
              _isLoading = false;
              _hasLoadedOnce = true;
            });
            _controller
                .runJavaScript(kPullHookJs)
                .catchError((Object error) => debugPrint('pull hook: $error'));
          },
          onWebResourceError: (WebResourceError error) {
            final bool isMainFrame = error.isForMainFrame ?? true;
            if (!isMainFrame) return;
            setState(() {
              _isLoading = false;
              _hasLoadError = true;
              _errorDescription = error.description;
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(kBaseUrl));

    if (controller.platform is WebKitWebViewController) {
      (controller.platform as WebKitWebViewController)
          .setAllowsBackForwardNavigationGestures(true);
    }
    return controller;
  }

  void _handleBridgeMessage(JavaScriptMessage message) {
    try {
      final decoded = jsonDecode(message.message);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['action'] == 'share' && decoded['text'] is String) {
        HapticFeedback.mediumImpact();
        SharePlus.instance.share(ShareParams(text: decoded['text'] as String));
      } else if (decoded['action'] == 'pull') {
        _handlePullToRefresh();
      } else {
        debugPrint('NativeBridge: неизвестная команда — ${message.message}');
      }
    } on FormatException catch (error) {
      debugPrint('NativeBridge: не удалось разобрать JSON — ${error.message}');
    }
  }

  void _handlePullToRefresh() {
    if (_isLoading) return;
    HapticFeedback.lightImpact();
    setState(() {
      _isLoading = true;
    });
    _controller.reload();
  }

  Future<void> _handleRetry() async {
    setState(() {
      _hasLoadError = false;
    });
    await _controller.reload();
  }

  Future<void> _handleBackNavigation(bool didPop, Object? result) async {
    if (didPop) return; // уже вышли из экрана — ничего не делаем
    if (await _controller.canGoBack()) {
      await _controller.goBack();
    } else {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handleBackNavigation,
      child: Scaffold(
        body: SafeArea(
          child: _hasLoadError
              ? ErrorView(
                  description: _errorDescription,
                  url: kBaseUrl,
                  onRetry: _handleRetry,
                )
              : Stack(
                  children: [
                    Positioned.fill(
                      child: _isLoading && !_hasLoadedOnce
                          ? const LoadingView()
                          : WebViewWidget(controller: _controller),
                    ),
                    if (_isLoading && _hasLoadedOnce)
                      const Positioned(
                        top: 8,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: CircularProgressIndicator(
                            color: Color(0xFFBDA38B),
                            backgroundColor: Color(0x55382D1E),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Загружаем каталог…'),
        ],
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.description,
    required this.url,
    required this.onRetry,
  });

  final String description;
  final String url;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off,
              size: 56,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            const Text(
              'Не удалось загрузить каталог',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Проверьте, что сервер запущен и доступен по адресу:\n$url',
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: 0.7)),
            ),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                description,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Повторить'),
            ),
          ],
        ),
      ),
    );
  }
}
