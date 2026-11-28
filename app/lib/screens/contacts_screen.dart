import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

const _maxContacts = 5;

/// Emergency contacts: add / remove, and link each one's WhatsApp so the
/// server can message them automatically after a confirmed crash.
class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key, required this.device});
  final Device device;
  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  List<Contact>? _contacts;
  ContactsData? _data;
  int? _testing;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await Api.instance.contacts(widget.device.id);
      if (mounted) setState(() {
        _contacts = data.contacts;
        _data = data;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiException ? e.message : 'No internet connection?');
    }
  }

  Future<void> _add() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddContactSheet(deviceId: widget.device.id),
    );
    if (added == true) {
      await _load();
      if (mounted) toast(context, 'Contact added. Now tap "Connect Telegram" and send them the link.');
    }
  }

  Future<void> _remove(Contact c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${c.name}?'),
        content: const Text('They will no longer get accident alerts.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: C.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.instance.deleteContact(c.id);
      await _load();
    } catch (e) {
      if (mounted) toast(context, e is ApiException ? e.message : 'Could not remove', error: true);
    }
  }

  Future<void> _connectTelegram(Contact c) async {
    setState(() => _testing = c.id);
    try {
      final url = await Api.instance.telegramLink(contactId: c.id);
      final msg = 'Sanketak accident alerts: please open this link and tap Start, so you get an alert with my live '
          'location if I ever have an accident: $url';
      if (mounted) await openUrl(context, whatsappLink(c.phone, msg));
      if (mounted) toast(context, 'Send it to ${c.name}. When they tap Start, pull down here to refresh.');
    } catch (e) {
      if (mounted) toast(context, e is ApiException ? e.message : 'Could not make the link', error: true);
    } finally {
      if (mounted) setState(() => _testing = null);
    }
  }

  Future<void> _test(Contact c) async {
    setState(() => _testing = c.id);
    try {
      await Api.instance.testContact(c.id);
      if (mounted) toast(context, 'Test WhatsApp sent to ${c.name}');
    } catch (e) {
      if (mounted) toast(context, e is ApiException ? e.message : 'Could not send the test', error: true);
    } finally {
      if (mounted) setState(() => _testing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _contacts;
    final full = (list?.length ?? 0) >= _maxContacts;
    return Scaffold(
      appBar: AppBar(title: const Text('Emergency contacts')),
      floatingActionButton: list == null || full
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              backgroundColor: C.text,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add contact', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
      body: RefreshIndicator(
        color: C.text,
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 120), children: [
          const Text(
            'When a crash is confirmed, every contact connected on Telegram gets the alert with a live location pin, '
            'automatically. Each contact connects once: tap "Connect Telegram", send them the link, they tap Start.',
            style: TextStyle(color: C.muted, height: 1.4),
          ),
          const SizedBox(height: S.lg),
          if (_error != null && list == null)
            ErrorRetry(message: _error!, onRetry: _load)
          else if (list == null)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator(color: C.text, strokeWidth: 2.5)),
            )
          else if (list.isEmpty)
            EmptyState(
              icon: Icons.group_add_outlined,
              title: 'No emergency contacts yet',
              text: 'Add family or friends who should know if something happens. Up to $_maxContacts.',
            )
          else
            for (final c in list)
              Padding(
                padding: const EdgeInsets.only(bottom: S.sm),
                child: FadeIn(
                  child: _ContactCard(
                    contact: c,
                    reached: _data?.reaches(c) ?? false,
                    telegramReady: _data?.telegramReady ?? false,
                    busy: _testing == c.id,
                    onTest: () => _test(c),
                    onConnect: () => _connectTelegram(c),
                    onRemove: () => _remove(c),
                  ),
                ),
              ),
          if (full)
            const Padding(
              padding: EdgeInsets.only(top: S.sm),
              child: Text('Maximum $_maxContacts contacts', textAlign: TextAlign.center, style: TextStyle(color: C.muted)),
            ),
        ]),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.contact,
    required this.reached,
    required this.telegramReady,
    required this.busy,
    required this.onTest,
    required this.onConnect,
    required this.onRemove,
  });
  final Contact contact;
  final bool reached;
  final bool telegramReady;
  final bool busy;
  final VoidCallback onTest;
  final VoidCallback onConnect;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    final c = contact;
    return SCard(
      padding: const EdgeInsets.all(14),
      child: Column(children: [
        Row(children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: C.accentSoft, shape: BoxShape.circle),
            child: Text(c.name.isEmpty ? '?' : c.name.trim()[0].toUpperCase(),
                style: const TextStyle(color: C.accent, fontWeight: FontWeight.w800, fontSize: 17)),
          ),
          const SizedBox(width: S.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
              const SizedBox(height: 2),
              Text('${c.relation != null ? '${c.relation} · ' : ''}${c.phone}',
                  style: const TextStyle(fontSize: 12.5, color: C.muted)),
            ]),
          ),
          IconButton(
            onPressed: () => callNumber(context, c.phone),
            icon: const Icon(Icons.phone_outlined, size: 20),
            tooltip: 'Call',
          ),
          IconButton(
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline_rounded, size: 20, color: C.muted),
            tooltip: 'Remove',
          ),
        ]),
        const SizedBox(height: S.sm),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: reached ? C.greenSoft : C.soft, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Icon(reached ? Icons.check_circle_rounded : Icons.send_rounded, size: 18, color: reached ? C.green : C.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                reached
                    ? (c.telegramLinked ? 'Telegram connected' : 'Auto WhatsApp on')
                    : telegramReady
                        ? 'Not connected yet'
                        : 'Telegram alerts not set up on the server yet',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: reached ? C.green : C.muted),
              ),
            ),
            if (reached || telegramReady)
              TextButton(
                onPressed: busy ? null : (reached ? onTest : onConnect),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                child: Text(busy ? 'Wait…' : (reached ? 'Send test' : 'Connect Telegram')),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _AddContactSheet extends StatefulWidget {
  const _AddContactSheet({required this.deviceId});
  final int deviceId;
  @override
  State<_AddContactSheet> createState() => _AddContactSheetState();
}

class _AddContactSheetState extends State<_AddContactSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _relation = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _relation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (_name.text.trim().isEmpty || digits.length < 10) {
      toast(context, 'Enter a name and a phone number with at least 10 digits', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await Api.instance.addContact(widget.deviceId, _name.text.trim(), _phone.text.trim(), _relation.text.trim());
      if (mounted) Navigator.pop(context, true);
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
        Text('Add emergency contact', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: S.lg),
        TextField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Papa'),
        ),
        const SizedBox(height: S.md),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Phone number', hintText: '+91 98765 43210'),
        ),
        const SizedBox(height: S.md),
        TextField(
          controller: _relation,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Relation (optional)', hintText: 'Father, friend…'),
        ),
        const SizedBox(height: S.xl),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Saving…' : 'Save contact')),
      ]),
    );
  }
}
