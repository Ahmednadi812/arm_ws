import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';
import 'package:voice_robot_arm/src/features/voice_control/domain/command_models.dart';

class SimulatorViewerActions {
  VoidCallback? resetCamera;
  VoidCallback? reload;
}

typedef SimulatorWebViewBuilder = Widget Function(
  BuildContext context,
  String baseUrl,
  RobotStatus? robotStatus,
  AppStrings strings,
  SimulatorViewerActions actions,
);

final simulatorWebViewBuilderProvider = Provider<SimulatorWebViewBuilder>(
  (ref) => (context, baseUrl, robotStatus, strings, actions) {
    return AndroidSimulatorWebViewPane(
      baseUrl: baseUrl,
      robotStatus: robotStatus,
      strings: strings,
      actions: actions,
    );
  },
);

class AndroidSimulatorWebViewPane extends StatefulWidget {
  final String baseUrl;
  final RobotStatus? robotStatus;
  final AppStrings strings;
  final SimulatorViewerActions actions;

  const AndroidSimulatorWebViewPane({
    super.key,
    required this.baseUrl,
    required this.robotStatus,
    required this.strings,
    required this.actions,
  });

  @override
  State<AndroidSimulatorWebViewPane> createState() =>
      _AndroidSimulatorWebViewPaneState();
}

class _AndroidSimulatorWebViewPaneState
    extends State<AndroidSimulatorWebViewPane> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _pageReady = false;
  String? _loadError;
  late String _loadedBaseUrl;

  @override
  void initState() {
    super.initState();
    _loadedBaseUrl = widget.baseUrl;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0F172A))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _isLoading = true;
              _pageReady = false;
              _loadError = null;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _pageReady = true;
            });
            _pushStateToViewer(widget.robotStatus);
          },
          onWebResourceError: (WebResourceError error) {
            if (!mounted) return;
            if (error.isForMainFrame ?? true) {
              setState(() {
                _isLoading = false;
                _pageReady = false;
                _loadError = '${error.description} (${error.errorCode})';
              });
            }
          },
          onHttpError: (HttpResponseError error) {
            if (!mounted) return;
            final status = error.response?.statusCode ?? 0;
            if (status >= 400) {
              setState(() {
                _isLoading = false;
                _pageReady = false;
                _loadError = 'HTTP $status loading 3D visualizer';
              });
            }
          },
        ),
      );

    widget.actions.resetCamera = _resetCamera;
    widget.actions.reload = _reloadViewer;
    _loadViewerUrl();
  }

  @override
  void didUpdateWidget(covariant AndroidSimulatorWebViewPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    widget.actions.resetCamera = _resetCamera;
    widget.actions.reload = _reloadViewer;

    if (widget.baseUrl != _loadedBaseUrl) {
      _loadedBaseUrl = widget.baseUrl;
      _loadViewerUrl();
    } else if (widget.robotStatus != oldWidget.robotStatus) {
      _pushStateToViewer(widget.robotStatus);
    }
  }

  Uri _viewerUri() {
    final trimmed = widget.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$trimmed/visualizer?embedded=1');
  }

  void _loadViewerUrl() {
    try {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
      _controller.loadRequest(_viewerUri());
    } catch (e) {
      setState(() {
        _isLoading = false;
        _loadError = e.toString();
      });
    }
  }

  void _resetCamera() {
    if (_pageReady) {
      _controller.runJavaScript('if (window.resetCamera) window.resetCamera();');
    }
  }

  void _reloadViewer() {
    _loadViewerUrl();
  }

  void _pushStateToViewer(RobotStatus? status) {
    if (!_pageReady || status == null) return;
    final jsonLiteral = jsonEncode(jsonEncode(status.toJson()));
    _controller.runJavaScript(
      'if (window.updateRobotState) window.updateRobotState($jsonLiteral);',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loadError != null) {
      return Container(
        color: const Color(0xFF0F172A),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.broken_image_outlined, size: 42, color: Colors.amber),
              const SizedBox(height: AppSpacing.xs),
              Text(
                widget.strings.viewerErrorTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(height: AppSpacing.sm),
              FilledButton.tonalIcon(
                onPressed: _reloadViewer,
                icon: const Icon(Icons.refresh),
                label: Text(widget.strings.reloadViewer),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: _controller),
        if (_isLoading)
          Container(
            color: const Color(0xCC0F172A),
            child: const Center(
              child: CircularProgressIndicator.adaptive(),
            ),
          ),
      ],
    );
  }
}
