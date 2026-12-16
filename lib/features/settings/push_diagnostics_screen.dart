import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/push_diagnostics_stub.dart'
    if (dart.library.js_interop) '../../core/services/push_diagnostics_web.dart';
import '../../core/services/push_service.dart';
import '../../core/theme/app_theme.dart';
import 'settings_row.dart';

/// «تشخيص الإشعارات»: what this phone's browser says about notifications and
/// what its service worker did with the last pushes. For when a notification
/// does not show; the text can be copied and sent. Website only.
class PushDiagnosticsTile extends StatelessWidget {
  const PushDiagnosticsTile({super.key, this.web = kIsWeb, this.onTap});

  final bool web;

  /// What a tap does instead of opening the screen from here.
  final VoidCallback? onTap;

  static void open(BuildContext context) => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const PushDiagnosticsScreen()),
      );

  @override
  Widget build(BuildContext context) {
    if (!web) return const SizedBox.shrink();
    return SettingsGroup(children: [
      SettingsRow(
        icon: Icons.troubleshoot_rounded,
        color: AppColors.maroon,
        title: AppStrings.notificationsDiagnostics,
        help: AppStrings.notificationsDiagnosticsHelp,
        onTap: onTap ?? () => open(context),
      ),
    ]);
  }
}

class PushDiagnosticsScreen extends StatefulWidget {
  const PushDiagnosticsScreen({super.key, this.read});

  /// Replaces the browser read, for tests.
  final Future<List<(String, String)>> Function()? read;

  @override
  State<PushDiagnosticsScreen> createState() => _PushDiagnosticsScreenState();
}

class _PushDiagnosticsScreenState extends State<PushDiagnosticsScreen> {
  late Future<List<(String, String)>> _rows = _load();

  Future<List<(String, String)>> _load() async {
    final rows = await (widget.read ?? readPushDiagnostics)();
    final known = await PushService.instance.serverKnowsDevice();
    return [
      (
        'الجهاز متسجل عند السيرفر',
        known == null ? 'مش معروف' : (known ? 'أيوه' : 'لا'),
      ),
      ...rows,
    ];
  }

  String _text(List<(String, String)> rows) =>
      rows.map((r) => '${r.$1}: ${r.$2}').join('\n');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.notificationsDiagnostics)),
      body: FutureBuilder<List<(String, String)>>(
        future: _rows,
        builder: (context, snapshot) {
          final rows = snapshot.data;
          if (rows == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.$1,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                      SelectableText(r.$2,
                          style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('نسخ النص'),
                    onPressed: () async {
                      await Clipboard.setData(
                          ClipboardData(text: _text(rows)));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('اتنسخ')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('تحديث'),
                    onPressed: () => setState(() => _rows = _load()),
                  ),
                ),
              ]),
            ],
          );
        },
      ),
    );
  }
}
