import 'package:flutter/material.dart';

import '../api.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

/// First run: add the vehicle the ESP8266 module is fitted to.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.onCreated, required this.onLogout});
  final Future<void> Function() onCreated;
  final Future<void> Function() onLogout;
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _name = TextEditingController(text: 'My bike');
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

  Future<void> _create() async {
    if (_name.text.trim().isEmpty) {
      toast(context, 'Give the vehicle a name', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await Api.instance.createDevice(_name.text.trim(), _rider.text.trim(), _phone.text.trim());
      await widget.onCreated();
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
    return Scaffold(
      appBar: AppBar(actions: [
        TextButton(onPressed: widget.onLogout, child: const Text('Log out', style: TextStyle(color: C.muted))),
      ]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 24, 32), children: [
          FadeIn(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const IconBubble(Icons.two_wheeler_rounded, size: 56, bg: C.accentSoft, color: C.accent),
              const SizedBox(height: S.lg),
              Text('Add your vehicle', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 6),
              const Text(
                "We'll create a device key for the Sanketak module. You can try everything with a demo ride before the hardware is ready.",
                style: TextStyle(color: C.muted, fontSize: 15),
              ),
            ]),
          ),
          const SizedBox(height: S.xxl),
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
          const SizedBox(height: S.xl),
          FilledButton(
            onPressed: _busy ? null : _create,
            child: Text(_busy ? 'Adding…' : 'Add vehicle'),
          ),
        ]),
      ),
    );
  }
}
