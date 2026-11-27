import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await Api.instance.contacts(widget.device.id);
      if (mounted) setState(() {
        _contacts = list;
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
      if (mounted) toast(context, 'Contact added. Turn on auto WhatsApp for it.');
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

  Future<void> _whatsapp(Contact c) async {
    if (c.whatsappLinked) {
      try {
        await Api.instance.linkWhatsapp(c.id, null);
        await _load();
        if (mounted) toast(context, 'Auto WhatsApp turned off for ${c.name}');
      } catch (e) {
        if (mounted) toast(context, e is ApiException ? e.message : 'Could not change it', error: true);
      }
      return;
    }
    final linked = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LinkWhatsappSheet(contact: c),
    );
    if (linked == true) {
      await _load();
      if (mounted) toast(context, 'Auto WhatsApp is on — ${c.name} got a test message');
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
            'When a crash is confirmed, contacts with auto WhatsApp get the alert and location automatically — '
            'nobody has to open the app.',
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
                child: FadeIn(child: _ContactCard(contact: c, onWhatsapp: () => _whatsapp(c), onRemove: () => _remove(c))),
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
  const _ContactCard({required this.contact, required this.onWhatsapp, required this.onRemove});
  final Contact contact;
  final VoidCallback onWhatsapp;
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
        Material(
          color: c.whatsappLinked ? C.greenSoft : C.soft,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onWhatsapp,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Icon(c.whatsappLinked ? Icons.check_circle_rounded : Icons.chat_bubble_outline_rounded,
                    size: 18, color: c.whatsappLinked ? C.green : C.text),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.whatsappLinked ? 'Auto WhatsApp on' : 'Turn on auto WhatsApp',
                    style: TextStyle(fontWeight: FontWeight.w700, color: c.whatsappLinked ? C.green : C.text),
                  ),
                ),
                Text(c.whatsappLinked ? 'Turn off' : 'Set up',
                    style: const TextStyle(fontSize: 12.5, color: C.muted, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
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

class _LinkWhatsappSheet extends StatefulWidget {
  const _LinkWhatsappSheet({required this.contact});
  final Contact contact;
  @override
  State<_LinkWhatsappSheet> createState() => _LinkWhatsappSheetState();
}

class _LinkWhatsappSheetState extends State<_LinkWhatsappSheet> {
  final _key = TextEditingController();
  bool _busy = false;
  static const _activation = 'I allow callmebot to send me messages';

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    if (_key.text.trim().length < 3) {
      toast(context, 'Enter the API key the bot sent', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await Api.instance.linkWhatsapp(widget.contact.id, _key.text.trim());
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
    final name = widget.contact.name;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Auto WhatsApp for $name', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 4),
        const Text('One-time setup on their phone, about a minute.', style: TextStyle(color: C.muted)),
        const SizedBox(height: S.lg),
        _Step(
          n: 1,
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('On $name\'s phone, save the CallMeBot number shown on ', style: const TextStyle(height: 1.4)),
            GestureDetector(
              onTap: () => openUrl(context, 'https://www.callmebot.com/blog/free-api-whatsapp-messages/'),
              child: const Text('this page ↗',
                  style: TextStyle(color: C.accent, fontWeight: FontWeight.w700, height: 1.4)),
            ),
          ]),
        ),
        _Step(
          n: 2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Send it this WhatsApp message:', style: TextStyle(height: 1.4)),
            const SizedBox(height: 6),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                Clipboard.setData(const ClipboardData(text: _activation));
                toast(context, 'Message copied');
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: C.soft, borderRadius: BorderRadius.circular(10)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(child: Text(_activation, style: TextStyle(fontFamily: 'monospace', fontSize: 12.5))),
                  SizedBox(width: 6),
                  Icon(Icons.copy_rounded, size: 15, color: C.muted),
                ]),
              ),
            ),
          ]),
        ),
        const _Step(n: 3, child: Text('The bot replies with an API key. Enter it below.', style: TextStyle(height: 1.4))),
        const SizedBox(height: S.md),
        TextField(
          controller: _key,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'API key', hintText: 'e.g. 1234567'),
        ),
        const SizedBox(height: S.lg),
        FilledButton(onPressed: _busy ? null : _link, child: Text(_busy ? 'Sending test message…' : 'Link & send test')),
        const SizedBox(height: S.sm),
        const Text(
          'CallMeBot is a free service for personal use; messages can take a few seconds.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11.5, color: C.faint),
        ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.child});
  final int n;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: S.md),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: C.text, shape: BoxShape.circle),
          child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
        ),
        const SizedBox(width: S.md),
        Expanded(child: child),
      ]),
    );
  }
}
