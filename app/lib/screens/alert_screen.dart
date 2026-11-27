import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

/// Full-screen accident alert. While pending it shows the 15-second "I'm OK"
/// countdown; once confirmed it shows the emergency actions.
class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key, required this.dashboard, required this.alertId, required this.onRefresh});
  final ValueNotifier<Dashboard?> dashboard;
  final int alertId;
  final Future<void> Function() onRefresh;
  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> {
  Timer? _tick;
  int _lastSecond = -1;
  bool _busy = false;
  bool _closing = false;
  AlertItem? _last;
  List<Contact>? _contacts;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
    widget.dashboard.addListener(_onData);
    _loadContacts();
  }

  @override
  void dispose() {
    _tick?.cancel();
    widget.dashboard.removeListener(_onData);
    super.dispose();
  }

  Future<void> _loadContacts() async {
    final d = widget.dashboard.value;
    if (d == null) return;
    try {
      final list = await Api.instance.contacts(d.device.id);
      if (mounted) setState(() => _contacts = list);
    } catch (_) {}
  }

  void _onData() {
    final a = widget.dashboard.value?.openAlert;
    final stillOpen = a != null && a.id == widget.alertId && a.isOpen;
    if (!stillOpen && !_closing && _last != null) {
      _closing = true;
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) Navigator.of(context).maybePop();
      });
    }
    if (mounted) setState(() {});
  }

  Future<void> _resolve(String action) async {
    if (_busy || _last == null) return;
    setState(() => _busy = true);
    HapticFeedback.mediumImpact();
    try {
      await Api.instance.resolveAlert(_last!.id, action);
      if (mounted) toast(context, action == 'cancel' ? 'Alarm cancelled. Ride safe!' : 'Marked as handled');
      await widget.onRefresh();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
      await widget.onRefresh();
    } catch (_) {
      if (mounted) toast(context, 'No internet connection — try again', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.dashboard.value;
    final a = d?.openAlert;
    if (a != null && a.id == widget.alertId) _last = a;
    final alert = _last;
    if (d == null || alert == null) {
      return const Scaffold(backgroundColor: C.red, body: Center(child: CircularProgressIndicator(color: Colors.white)));
    }
    final resolved = !(a != null && a.id == widget.alertId && a.isOpen);
    final pending = !resolved && alert.status == 'pending';

    final now = DateTime.now().add(d.clockOffset);
    final deadline = alert.cancelDeadline ?? now;
    final msLeft = deadline.difference(now).inMilliseconds.clamp(0, 15000).toInt();
    final secondsLeft = (msLeft / 1000).ceil();
    if (pending && secondsLeft != _lastSecond) {
      _lastSecond = secondsLeft;
      if (secondsLeft > 0) HapticFeedback.heavyImpact();
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 500),
        color: resolved ? C.green : (pending ? C.red : C.redDeep),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: resolved
                  ? const _Resolved(key: ValueKey('resolved'))
                  : pending
                      ? _Pending(
                          key: const ValueKey('pending'),
                          alert: alert,
                          device: d.device,
                          secondsLeft: secondsLeft,
                          progress: msLeft / 15000,
                          busy: _busy,
                          onOk: () => _resolve('cancel'),
                        )
                      : _Confirmed(
                          key: const ValueKey('confirmed'),
                          alert: alert,
                          device: d.device,
                          contacts: _contacts,
                          busy: _busy,
                          onHandled: () => _resolve('acknowledge'),
                        ),
            ),
          ),
        ),
      ),
    );
  }
}

const _white70 = Color(0xB3FFFFFF);
const _white15 = Color(0x26FFFFFF);

class _Pending extends StatelessWidget {
  const _Pending({
    super.key,
    required this.alert,
    required this.device,
    required this.secondsLeft,
    required this.progress,
    required this.busy,
    required this.onOk,
  });
  final AlertItem alert;
  final Device device;
  final int secondsLeft;
  final double progress;
  final bool busy;
  final VoidCallback onOk;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(children: [
        _TopBar(alert: alert),
        const Spacer(),
        CountdownRing(
          progress: progress,
          size: 220,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('$secondsLeft',
                style: const TextStyle(fontSize: 84, height: 1, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -3)),
            const Text('seconds', style: TextStyle(color: _white70, fontWeight: FontWeight.w600)),
          ]),
        ),
        const SizedBox(height: S.xl),
        Text(alert.title,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.6)),
        const SizedBox(height: S.sm),
        Text(
          secondsLeft > 0
              ? "Is ${device.riderFirstName} OK? If no one cancels, emergency contacts get the location."
              : 'Alerting emergency contacts…',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _white70, fontSize: 15.5, height: 1.4),
        ),
        const Spacer(),
        SizedBox(
          height: 64,
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.red),
            onPressed: busy || secondsLeft == 0 ? null : onOk,
            icon: const Icon(Icons.verified_user_rounded),
            label: const Text("I'm OK — cancel", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    );
  }
}

class _Confirmed extends StatelessWidget {
  const _Confirmed({
    super.key,
    required this.alert,
    required this.device,
    required this.contacts,
    required this.busy,
    required this.onHandled,
  });
  final AlertItem alert;
  final Device device;
  final List<Contact>? contacts;
  final bool busy;
  final VoidCallback onHandled;

  @override
  Widget build(BuildContext context) {
    final msg = accidentMessage(device: device, alert: alert);
    final list = contacts ?? const <Contact>[];
    final sentLine = alert.whatsappSent > 0
        ? 'WhatsApp with location sent to ${alert.whatsappSent} contact${alert.whatsappSent > 1 ? 's' : ''}'
            '${alert.whatsappFailed > 0 ? ' (${alert.whatsappFailed} failed)' : ''}.'
        : alert.whatsappFailed > 0
            ? 'Automatic WhatsApp failed — send it yourself below.'
            : 'Guardian notified. Send the location to contacts below.';

    return ListView(padding: const EdgeInsets.fromLTRB(24, 16, 24, 32), children: [
      _TopBar(alert: alert),
      const SizedBox(height: S.xl),
      Text(alert.title,
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.8)),
      const SizedBox(height: 6),
      Text('${device.riderFirstName} did not respond. $sentLine',
          style: const TextStyle(color: _white70, fontSize: 15, height: 1.4)),
      if (alert.escalatedAt != null) ...[
        const SizedBox(height: S.lg),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: _white15, borderRadius: BorderRadius.circular(16)),
          child: const Row(children: [
            Icon(Icons.timer_off_rounded, color: Colors.white),
            SizedBox(width: S.md),
            Expanded(
              child: Text('No one has responded for a while. Call 112 now.',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ],
      const SizedBox(height: S.xl),
      SizedBox(
        height: 62,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.red),
          onPressed: () => callNumber(context, '112'),
          icon: const Icon(Icons.call_rounded),
          label: const Text('Call 112', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        ),
      ),
      const SizedBox(height: S.md),
      Row(children: [
        if (device.riderPhone != null && device.riderPhone!.isNotEmpty) ...[
          Expanded(
            child: _GhostButton(
              icon: Icons.phone_rounded,
              label: 'Call ${device.riderFirstName}',
              onTap: () => callNumber(context, device.riderPhone!),
            ),
          ),
          const SizedBox(width: S.md),
        ],
        Expanded(
          child: _GhostButton(
            icon: Icons.place_rounded,
            label: 'Location',
            onTap: alert.hasLocation ? () => openUrl(context, mapsUrl(alert.lat!, alert.lng!)) : null,
          ),
        ),
      ]),
      const SizedBox(height: S.xl),
      const Text('EMERGENCY CONTACTS',
          style: TextStyle(color: _white70, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.1)),
      const SizedBox(height: S.sm),
      if (contacts == null)
        const Padding(
          padding: EdgeInsets.all(12),
          child: Center(child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
        )
      else if (list.isEmpty)
        const Text('No emergency contacts yet. Add them in Settings.', style: TextStyle(color: _white70))
      else ...[
        _GhostButton(
          icon: Icons.sms_rounded,
          label: 'SMS all ${list.length}',
          onTap: () => openUrl(context, smsLink(list.map((c) => c.phone).toList(), msg)),
        ),
        const SizedBox(height: S.sm),
        for (final c in list)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                child: Text('${c.name}${c.relation != null ? ' · ${c.relation}' : ''}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
              if (c.whatsappLinked) const Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
              const SizedBox(width: S.sm),
              _SmallButton(label: 'WhatsApp', onTap: () => openUrl(context, whatsappLink(c.phone, msg))),
              const SizedBox(width: 6),
              _SmallButton(icon: Icons.phone_rounded, onTap: () => callNumber(context, c.phone)),
            ]),
          ),
      ],
      const SizedBox(height: S.xl),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: _white70),
          minimumSize: const Size.fromHeight(54),
        ),
        onPressed: busy ? null : onHandled,
        child: const Text('Mark as handled', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
    ]);
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.alert});
  final AlertItem alert;
  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: _white15, borderRadius: BorderRadius.circular(99)),
        child: Text(
          '${alert.isDemo ? 'DEMO · ' : ''}${alert.severity == 'major' ? 'MAJOR' : 'MINOR'}'
          '${alert.impactG != null ? ' · ${alert.impactG!.toStringAsFixed(1)} g' : ''}',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12, letterSpacing: 0.6),
        ),
      ),
      const Spacer(),
      IconButton(
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(Icons.close_rounded, color: Colors.white),
        tooltip: 'Close (the alert stays open)',
      ),
    ]);
  }
}

class _Resolved extends StatelessWidget {
  const _Resolved({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.check_circle_rounded, color: Colors.white, size: 72),
        SizedBox(height: S.lg),
        Text('All clear', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class _GhostButton extends StatelessWidget {
  const _GhostButton({required this.icon, required this.label, this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: _white15,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: onTap == null ? _white70 : Colors.white, size: 20),
            const SizedBox(width: 8),
            Flexible(
              child: Text(label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: onTap == null ? _white70 : Colors.white, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({this.label, this.icon, required this.onTap});
  final String? label;
  final IconData? icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: _white15,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: label != null ? 14 : 10, vertical: 9),
          child: label != null
              ? Text(label!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13))
              : Icon(icon, color: Colors.white, size: 17),
        ),
      ),
    );
  }
}
