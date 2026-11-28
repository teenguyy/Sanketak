import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'contacts_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.user,
    required this.device,
    required this.devices,
    required this.onSelectDevice,
    required this.onLogout,
    required this.onChanged,
  });
  final AppUser user;
  final Device device;
  final List<Device> devices;
  final Future<void> Function(int id) onSelectDevice;
  final Future<void> Function() onLogout;
  final Future<void> Function() onChanged;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _name = TextEditingController(text: widget.device.name);
  late final _rider = TextEditingController(text: widget.device.riderName ?? '');
  late final _phone = TextEditingController(text: widget.device.riderPhone ?? '');
  late double _speed = widget.device.speedLimitKmh.toDouble();
  late double _impact = widget.device.impactThreshold;
  late double _tilt = widget.device.tiltThresholdDeg.toDouble();
  late bool _escalate = widget.device.escalationEnabled;
  late int _escalateMin = widget.device.escalationMinutes;
  bool _saving = false;
  bool _showKey = false;

  @override
  void dispose() {
    _name.dispose();
    _rider.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      toast(context, 'Vehicle name is required', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await Api.instance.updateDevice(widget.device.id, {
        'name': _name.text.trim(),
        'riderName': _rider.text.trim().isEmpty ? null : _rider.text.trim(),
        'riderPhone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'speedLimitKmh': _speed.round(),
        'impactThreshold': double.parse(_impact.toStringAsFixed(1)),
        'tiltThresholdDeg': _tilt.round(),
        'escalationEnabled': _escalate,
        'escalationMinutes': _escalateMin,
      });
      await widget.onChanged();
      if (mounted) toast(context, 'Saved. The module picks up new limits on its next check-in.');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (_) {
      if (mounted) toast(context, 'No internet connection?', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _connectGuardian() async {
    try {
      final url = await Api.instance.telegramLink(deviceId: widget.device.id);
      if (mounted) await openUrl(context, url);
      if (mounted) toast(context, 'Tap Start in Telegram. You will get a confirmation message there.');
      await widget.onChanged();
    } catch (e) {
      if (mounted) toast(context, e is ApiException ? e.message : 'Could not open Telegram', error: true);
    }
  }

  Future<void> _confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('This phone will stop showing live data and accident alerts until you log in again.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out', style: TextStyle(color: C.red)),
          ),
        ],
      ),
    );
    if (ok == true) await widget.onLogout();
  }

  Future<void> _addVehicle() async {
    final added = await showModalBottomSheet<Device>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddVehicleSheet(),
    );
    if (added == null) return;
    if (mounted) toast(context, '${added.name} added. Flash its own device key into its ESP8266.');
    await widget.onChanged();
    await widget.onSelectDevice(added.id);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.device;
    final key = d.deviceKey ?? '';
    return ListView(
      padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 40),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.headlineMedium),

        const SectionLabel('Safety'),
        SCard(
          padding: const EdgeInsets.symmetric(horizontal: S.lg, vertical: S.xs),
          child: Column(children: [
            RowTile(
              icon: Icons.contacts_rounded,
              iconColor: C.accent,
              iconBg: C.accentSoft,
              title: 'Emergency contacts',
              subtitle: 'Everyone here gets an automatic WhatsApp with the location',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ContactsScreen(device: d))),
            ),
            const Divider(),
            RowTile(
              icon: Icons.notifications_active_outlined,
              iconColor: d.guardianTelegram ? C.green : C.accent,
              iconBg: d.guardianTelegram ? C.greenSoft : C.accentSoft,
              title: d.guardianTelegram ? 'Telegram alerts: on' : 'Get alerts on this phone',
              subtitle: d.guardianTelegram
                  ? 'Ride started / finished, overspeed and crash alerts ring on your Telegram, even with this app closed.'
                  : 'Tap to connect Telegram: ride started / finished, overspeed and crash alerts with location, even when this app is closed.',
              trailing: Text(d.guardianTelegram ? 'Reconnect' : 'Connect',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: C.accent)),
              onTap: _connectGuardian,
            ),
          ]),
        ),

        const SectionLabel('If nobody responds'),
        SCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(
                child: Text('Escalate after a crash', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              Switch(value: _escalate, onChanged: (v) => setState(() => _escalate = v)),
            ]),
            const SizedBox(height: 4),
            const Text(
              'If the alert isn\'t marked handled in time, the guardian gets a loud reminder with a one-tap "Call 112", '
              'and contacts get a WhatsApp reminder — every 5 min. Phones can\'t dial 112 by themselves.',
              style: TextStyle(fontSize: 12.5, color: C.muted, height: 1.4),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              child: !_escalate
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: S.lg),
                      child: Row(children: [
                        const Text('Wait', style: TextStyle(fontWeight: FontWeight.w600)),
                        const Spacer(),
                        for (final m in const [2, 5, 10])
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: ChoiceChip(
                              label: Text('$m min'),
                              selected: _escalateMin == m,
                              showCheckmark: false,
                              selectedColor: C.text,
                              labelStyle: TextStyle(
                                color: _escalateMin == m ? Colors.white : C.text,
                                fontWeight: FontWeight.w700,
                              ),
                              side: const BorderSide(color: C.line),
                              shape: const StadiumBorder(),
                              onSelected: (_) => setState(() => _escalateMin = m),
                            ),
                          ),
                      ]),
                    ),
            ),
          ]),
        ),

        const SectionLabel('Vehicles'),
        SCard(
          padding: const EdgeInsets.symmetric(horizontal: S.lg, vertical: S.xs),
          child: Column(children: [
            for (final v in widget.devices) ...[
              RowTile(
                icon: Icons.two_wheeler_rounded,
                iconColor: v.id == d.id ? C.accent : C.text,
                iconBg: v.id == d.id ? C.accentSoft : C.soft,
                title: v.name,
                subtitle: (v.riderName ?? '').isEmpty ? 'No rider name' : 'Rider: ${v.riderName}',
                trailing: v.id == d.id
                    ? const Pill('Showing', color: C.green, bg: C.greenSoft, icon: Icons.check_rounded)
                    : const Text('Switch', style: TextStyle(fontWeight: FontWeight.w700, color: C.muted)),
                onTap: v.id == d.id
                    ? null
                    : () async {
                        await widget.onSelectDevice(v.id);
                      },
              ),
              const Divider(),
            ],
            RowTile(
              icon: Icons.add_rounded,
              title: 'Add another vehicle',
              subtitle: 'Each vehicle has its own module, key, contacts and trips',
              onTap: _addVehicle,
            ),
          ]),
        ),

        const SectionLabel('Vehicle & rider'),
        SCard(
          child: Column(children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Vehicle name')),
            const SizedBox(height: S.md),
            TextField(
              controller: _rider,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: "Rider's name"),
            ),
            const SizedBox(height: S.md),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: "Rider's phone", hintText: '+91 98765 43210'),
            ),
          ]),
        ),

        const SectionLabel('Limits'),
        SCard(
          child: Column(children: [
            _SliderRow(
              label: 'Speed limit',
              value: '${_speed.round()} km/h',
              slider: Slider(
                value: _speed, min: 20, max: 120, divisions: 20,
                activeColor: C.text, inactiveColor: C.soft,
                onChanged: (v) => setState(() => _speed = v),
              ),
            ),
            _SliderRow(
              label: 'Crash sensitivity',
              value: '${_impact.toStringAsFixed(1)} g',
              hint: 'Lower = more sensitive. Raise it if potholes trigger alarms.',
              slider: Slider(
                value: _impact.clamp(1.5, 6.0).toDouble(), min: 1.5, max: 6.0, divisions: 45,
                activeColor: C.text, inactiveColor: C.soft,
                onChanged: (v) => setState(() => _impact = v),
              ),
            ),
            _SliderRow(
              label: 'Fall angle',
              value: '${_tilt.round()}°',
              slider: Slider(
                value: _tilt.clamp(30.0, 85.0).toDouble(), min: 30, max: 85, divisions: 11,
                activeColor: C.text, inactiveColor: C.soft,
                onChanged: (v) => setState(() => _tilt = v),
              ),
            ),
          ]),
        ),
        const SizedBox(height: S.lg),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save changes')),

        const SectionLabel('Connect the ESP8266'),
        SCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Put these in the Arduino sketch. Keep the key secret.',
                style: TextStyle(fontSize: 12.5, color: C.muted)),
            const SizedBox(height: S.md),
            _KeyRow(
              label: 'DEVICE_KEY',
              value: _showKey ? key : '•' * key.length.clamp(8, 24).toInt(),
              onCopy: () => copyText(context, key, 'Device key'),
              trailing: IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(_showKey ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19, color: C.muted),
                onPressed: () => setState(() => _showKey = !_showKey),
              ),
            ),
            const SizedBox(height: S.sm),
            _KeyRow(label: 'SERVER_HOST', value: kServerHost, onCopy: () => copyText(context, kServerHost, 'Server host')),
          ]),
        ),

        const SectionLabel('Account'),
        SCard(
          padding: const EdgeInsets.symmetric(horizontal: S.lg, vertical: S.xs),
          child: RowTile(
            icon: Icons.person_outline_rounded,
            title: widget.user.displayName.isEmpty ? 'Account' : widget.user.displayName,
            subtitle: widget.user.email,
            trailing: TextButton(onPressed: _confirmLogout, child: const Text('Log out', style: TextStyle(color: C.red))),
          ),
        ),
        const SizedBox(height: S.xxl),
        const Center(
          child: Text(
            'Sanketak · Smart road safety\nAshutosh Yadav · Devanshu · Tanishk Choudhary · Nupur Shree · Prisha Jaggi',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: C.faint, height: 1.5),
          ),
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({required this.label, required this.value, required this.slider, this.hint});
  final String label;
  final String value;
  final Widget slider;
  final String? hint;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: S.sm),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          const Spacer(),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            overlayShape: SliderComponentShape.noOverlay,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
          ),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: slider),
        ),
        if (hint != null) Text(hint!, style: const TextStyle(fontSize: 12, color: C.muted)),
      ]),
    );
  }
}

class _KeyRow extends StatelessWidget {
  const _KeyRow({required this.label, required this.value, required this.onCopy, this.trailing});
  final String label;
  final String value;
  final VoidCallback onCopy;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(color: C.soft, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 10.5, letterSpacing: 1, fontWeight: FontWeight.w700, color: C.muted)),
            const SizedBox(height: 2),
            Text(value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600, fontSize: 13.5)),
          ]),
        ),
        if (trailing != null) trailing!,
        IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.copy_rounded, size: 18, color: C.muted),
          onPressed: onCopy,
        ),
      ]),
    );
  }
}

class _AddVehicleSheet extends StatefulWidget {
  const _AddVehicleSheet();
  @override
  State<_AddVehicleSheet> createState() => _AddVehicleSheetState();
}

class _AddVehicleSheetState extends State<_AddVehicleSheet> {
  final _name = TextEditingController();
  final _rider = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _rider.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      toast(context, 'Give the vehicle a name', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final d = await Api.instance.createDevice(_name.text.trim(), _rider.text.trim(), _phone.text.trim());
      if (mounted) Navigator.pop(context, d);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (_) {
      if (mounted) toast(context, 'No internet connection?', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Add a vehicle', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: S.lg),
        TextField(
          controller: _name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Vehicle name', hintText: "e.g. Papa's bike"),
        ),
        const SizedBox(height: S.md),
        TextField(
          controller: _rider,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: "Rider's name"),
        ),
        const SizedBox(height: S.md),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: "Rider's phone", hintText: '+91 98765 43210'),
        ),
        const SizedBox(height: S.xl),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Adding…' : 'Add vehicle')),
      ]),
    );
  }
}
