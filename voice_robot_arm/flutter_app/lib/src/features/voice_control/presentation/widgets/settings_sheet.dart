import 'package:flutter/material.dart';
import 'package:voice_robot_arm/src/core/l10n/app_strings.dart';
import 'package:voice_robot_arm/src/core/theme/app_theme.dart';

class ConnectionSettingsSheet extends StatefulWidget {
  final AppStrings strings;
  final String initialUrl;
  final Future<String?> Function(String url, String token) onTestConnection;
  final Future<void> Function(String url, String token) onSave;

  const ConnectionSettingsSheet({
    super.key,
    required this.strings,
    required this.initialUrl,
    required this.onTestConnection,
    required this.onSave,
  });

  @override
  State<ConnectionSettingsSheet> createState() => _ConnectionSettingsSheetState();
}

class _ConnectionSettingsSheetState extends State<ConnectionSettingsSheet> {
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  final TextEditingController _tokenController = TextEditingController();
  bool _saving = false;
  bool _testing = false;
  String? _testResult;

  @override
  void initState() {
    super.initState();
    final parsed = Uri.tryParse(widget.initialUrl);
    _hostController = TextEditingController(
      text: (parsed != null && parsed.host.isNotEmpty)
          ? parsed.host
          : '10.0.2.2',
    );
    _portController = TextEditingController(
      text: (parsed != null && parsed.hasPort) ? parsed.port.toString() : '8000',
    );
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  String _composeUrl() {
    final host = _hostController.text.trim();
    if (host.startsWith('http://') || host.startsWith('https://')) {
      return host;
    }
    final port = _portController.text.trim();
    return port.isEmpty ? 'http://$host' : 'http://$host:$port';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md + bottomInset,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.strings.settingsTitle,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: const Key('laptop_host_input'),
                  controller: _hostController,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: widget.strings.laptopHostLabel,
                    hintText: '192.168.1.x or 10.0.2.2',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                flex: 1,
                child: TextField(
                  key: const Key('laptop_port_input'),
                  controller: _portController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: widget.strings.laptopPortLabel,
                    hintText: '8000',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('api_token_input'),
            controller: _tokenController,
            obscureText: true,
            decoration: InputDecoration(
              labelText: widget.strings.apiTokenLabel,
            ),
          ),
          if (_testResult != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              _testResult!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.info,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              widget.strings.lanHelpTitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  widget.strings.lanHelpBody,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        height: 1.4,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _testing
                      ? null
                      : () async {
                          setState(() {
                            _testing = true;
                            _testResult = null;
                          });
                          final msg = await widget.onTestConnection(
                            _composeUrl(),
                            _tokenController.text,
                          );
                          if (mounted) {
                            setState(() {
                              _testing = false;
                              _testResult = msg;
                            });
                          }
                        },
                  style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: Text(widget.strings.testConnection),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: FilledButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          await widget.onSave(
                            _composeUrl(),
                            _tokenController.text,
                          );
                          if (context.mounted) Navigator.of(context).pop();
                        },
                  style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                  child: Text(widget.strings.saveSettings),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
