import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key, required this.deviceId});
  final int deviceId;
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  List<AlertItem>? _alerts;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Api.instance.alerts(widget.deviceId);
      if (mounted) setState(() {
        _alerts = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : 'No internet connection?');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _alerts;
    return RefreshIndicator(
      color: C.text,
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 32),
        children: [
          Text('Alerts', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 2),
          const Text('Crashes, falls, overspeeding and theft alerts.', style: TextStyle(color: C.muted)),
          const SizedBox(height: S.lg),
          if (_error != null && list == null)
            ErrorRetry(message: _error!, onRetry: _load)
          else if (list == null)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator(color: C.text, strokeWidth: 2.5)),
            )
          else if (list.isEmpty)
            const EmptyState(icon: Icons.verified_user_outlined, title: 'No alerts', text: 'All quiet. Ride safe!')
          else
            for (var i = 0; i < list.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: S.sm),
                child: FadeIn(delay: (i * 40).clamp(0, 300).toInt(), child: _AlertRow(alert: list[i])),
              ),
        ],
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({required this.alert});
  final AlertItem alert;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color color, Color bg) = switch (alert.kind) {
      'crash' => (Icons.car_crash_rounded, C.red, C.redSoft),
      'fall' => (Icons.trending_down_rounded, C.red, C.redSoft),
      'motion' => (Icons.lock_open_rounded, C.amber, C.amberSoft),
      _ => (Icons.speed_rounded, C.amber, C.amberSoft),
    };
    final (String statusText, Color statusColor) = switch (alert.status) {
      'pending' => ('Waiting', C.red),
      'confirmed' => (alert.isAccident ? 'Contacts alerted' : 'Notified', C.red),
      'cancelled' => ("Rider OK", C.green),
      _ => ('Handled', C.muted),
    };
    final details = <String>[
      fmtDate(alert.createdAt),
      if (alert.impactG != null) '${alert.impactG!.toStringAsFixed(1)} g',
      if (alert.whatsappSent > 0) 'WhatsApp ×${alert.whatsappSent}',
    ].join(' · ');

    return SCard(
      padding: const EdgeInsets.all(14),
      onTap: alert.hasLocation ? () => openUrl(context, mapsUrl(alert.lat!, alert.lng!)) : null,
      child: Row(children: [
        IconBubble(icon, color: color, bg: bg),
        const SizedBox(width: S.md),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text('${alert.isDemo ? 'Demo · ' : ''}${alert.title}',
                    overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 3),
            Text(details, style: const TextStyle(fontSize: 12.5, color: C.muted)),
          ]),
        ),
        const SizedBox(width: S.sm),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(statusText, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: statusColor)),
          if (alert.hasLocation) ...[
            const SizedBox(height: 4),
            const Icon(Icons.place_outlined, size: 16, color: C.faint),
          ],
        ]),
      ]),
    );
  }
}
