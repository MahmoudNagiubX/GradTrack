import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import 'gt_logo.dart';

/// Collects and verifies a candidate server URL without changing the session.
/// The caller applies the returned URL only after this route has closed.
class ServerUrlSettingsSheet extends StatefulWidget {
  const ServerUrlSettingsSheet({
    super.key,
    required this.session,
    required this.initialUrl,
  });

  final SessionController session;
  final String initialUrl;

  @override
  State<ServerUrlSettingsSheet> createState() => _ServerUrlSettingsSheetState();
}

class _ServerUrlSettingsSheetState extends State<ServerUrlSettingsSheet> {
  late final TextEditingController _controller;
  String? _errorText;
  String? _healthMessage;
  String? _healthyUrl;
  bool _busy = false;
  int _requestGeneration = 0;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialUrl);
  }

  @override
  void dispose() {
    _requestGeneration++;
    _controller.dispose();
    super.dispose();
  }

  Future<bool> _checkHealth(String normalizedUrl) async {
    if (_busy) return false;
    final requestGeneration = ++_requestGeneration;
    setState(() {
      _busy = true;
      _errorText = null;
      _healthMessage = null;
    });

    var healthy = false;
    try {
      healthy = await widget.session.checkServerHealthAt(normalizedUrl);
      if (!mounted || requestGeneration != _requestGeneration) return false;
      _healthyUrl = healthy ? normalizedUrl : null;
      _healthMessage = healthy
          ? 'Connected: GET /health returned ok'
          : 'The server did not return a healthy response.';
    } on ApiException catch (error) {
      if (!mounted || requestGeneration != _requestGeneration) return false;
      _healthyUrl = null;
      _healthMessage = error.message;
    } finally {
      if (mounted && requestGeneration == _requestGeneration) {
        setState(() => _busy = false);
      }
    }
    return healthy;
  }

  String? _validateCandidate() {
    final error = AppConfig.validateBaseUrl(_controller.text);
    if (error != null) {
      setState(() {
        _errorText = error;
        _healthMessage = null;
      });
      return null;
    }
    return AppConfig.normalizeBaseUrl(_controller.text);
  }

  Future<void> _testHealth() async {
    if (_busy) return;
    final candidate = _validateCandidate();
    if (candidate == null) return;
    await _checkHealth(candidate);
  }

  Future<void> _save() async {
    if (_busy) return;
    final candidate = _validateCandidate();
    if (candidate == null) return;
    if (_healthyUrl != candidate && !await _checkHealth(candidate)) return;
    if (!mounted) return;
    Navigator.of(context).pop(candidate);
  }

  void _close() {
    _requestGeneration++;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = math.min(
      media.size.height * 0.85,
      math.max(
        240.0,
        media.size.height -
            media.viewInsets.bottom -
            media.viewPadding.top -
            16,
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: GtColors.dotInactive,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: GtColors.statusBlueBg,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.dns_outlined,
                        size: 20,
                        color: GtColors.statusNavy,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'API Server Connection',
                        style: GtTheme.display(size: 20),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _close,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Check a server before switching. Switching signs you out on this device.',
                  style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('server_url_field'),
                  controller: _controller,
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  onChanged: (value) {
                    if (_healthyUrl != AppConfig.normalizeBaseUrl(value)) {
                      setState(() {
                        _healthyUrl = null;
                        _healthMessage = null;
                      });
                    }
                  },
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    labelText: 'API base URL',
                    hintText: AppConfig.productionApiBaseUrl,
                    errorText: _errorText,
                  ),
                ),
                if (_healthMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _healthMessage!,
                    key: const Key('server_url_health_message'),
                    style: GtTheme.body(
                      size: 13,
                      weight: FontWeight.w600,
                      color: _healthyUrl != null
                          ? GtColors.statusNavy
                          : GtColors.supportingRed,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('server_url_test_button'),
                        onPressed: _busy ? null : _testHealth,
                        child: _busy
                            ? GtRingSpinner(size: 18, color: GtColors.burgundy)
                            : const Text('Test connection'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        key: const Key('server_url_save_button'),
                        onPressed: _busy ? null : _save,
                        child: const Text('Save server'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
