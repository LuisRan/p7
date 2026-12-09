import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import 'services.dart';
import 'widgets.dart';

class Composer extends StatefulWidget {
  const Composer({required this.services, required this.user, super.key});
  final CampusServices services;
  final CampusAccount user;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final form = GlobalKey<FormState>();
  final title = TextEditingController();
  final body = TextEditingController();
  final selected = <String>{};
  late Future<Map<String, dynamic>> recipients = directory();
  bool all = false;
  bool sending = false;
  String? error;
  Map<String, dynamic>? result;

  Future<Map<String, dynamic>> directory() =>
      widget.services.request(widget.user, 'GET', '/v1/recipients');

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (sending || !form.currentState!.validate()) return;
    if (!all && selected.isEmpty) {
      setState(() => error = 'Selecciona al menos un destinatario.');
      return;
    }
    final payload = {
      'title': title.text.trim(),
      'body': body.text.trim(),
      'audience': all ? 'all' : 'selected',
      'recipients': all ? <String>[] : (selected.toList()..sort()),
    };
    final prefs = widget.services.prefs;
    final digest = sha256.convert(utf8.encode(jsonEncode(payload)));
    final storageKey = 'pending.${widget.user.uid}.$digest';
    final key = prefs.getString(storageKey) ?? randomKey();
    setState(() {
      sending = true;
      error = null;
      result = null;
    });
    try {
      if (!await prefs.setString(storageKey, key)) {
        throw ServiceError('No se pudo guardar la clave del envío. Reintenta.');
      }
      final response = await widget.services.request(
        widget.user,
        'POST',
        '/v1/notifications',
        body: payload,
        idempotencyKey: key,
      );
      final outcomes = response['results'] as Map<String, dynamic>;
      if (!outcomes.containsValue('processing')) {
        await prefs.remove(storageKey);
        if (mounted) {
          title.clear();
          body.clear();
        }
      }
      if (mounted) setState(() => result = response);
    } catch (failure) {
      if (mounted) setState(() => error = errorText(failure));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  String statusLabel(Object? status) => switch (status) {
    'hosted_inbox_only' => 'Guardado en el servidor · Historial',
    'demo_history_only' => 'Guardado en historial · Demo',
    'fcm_accepted' => 'Aceptado por FCM',
    'no_device' => 'Sin dispositivo vinculado',
    'partial' => 'Aceptado en parte de los dispositivos',
    'processing' => 'En proceso · Reintenta el mismo aviso para consultar',
    'outcome_unknown' => 'Resultado de push indeterminado',
    _ => 'FCM reportó un error',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<Map<String, dynamic>>(
      future: recipients,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FeedbackText(errorText(snapshot.error!), isError: true),
              TextButton(
                onPressed: () => setState(() => recipients = directory()),
                child: const Text('Reintentar'),
              ),
            ],
          );
        }
        final names = <String, String>{
          for (final account in snapshot.data!['recipients'] as List<dynamic>)
            account['uid'] as String: account['displayName'] as String,
        };
        return Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Redacta un aviso',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'El contenido se guarda en el historial de las cuentas seleccionadas.',
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: title,
                enabled: !sending,
                maxLength: 80,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Título'),
                validator: (value) =>
                    value!.trim().isEmpty ? 'Escribe un título.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: body,
                enabled: !sending,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Mensaje'),
                validator: (value) =>
                    value!.trim().isEmpty ? 'Escribe un mensaje.' : null,
              ),
              const SizedBox(height: 16),
              Text('Destinatarios', style: theme.textTheme.titleMedium),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Todas las cuentas autorizadas'),
                value: all,
                onChanged: sending
                    ? null
                    : (value) => setState(() => all = value),
              ),
              if (!all)
                for (final account in names.entries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(account.value),
                    value: selected.contains(account.key),
                    onChanged: sending
                        ? null
                        : (value) => setState(() {
                            if (value == true) {
                              selected.add(account.key);
                            } else {
                              selected.remove(account.key);
                            }
                          }),
                  ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: sending ? null : send,
                icon: const Icon(Icons.send_outlined),
                label: Text(sending ? 'Procesando…' : 'Enviar aviso'),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                FeedbackText(error!, isError: true),
              ],
              if (result case final receipt?) ...[
                const SizedBox(height: 16),
                Text('Resultado del envío', style: theme.textTheme.titleMedium),
                SelectableText(
                  receipt['id'] as String,
                  style: theme.textTheme.bodySmall,
                ),
                for (final entry
                    in (receipt['results'] as Map<String, dynamic>).entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(names[entry.key] ?? entry.key),
                    subtitle: Text(statusLabel(entry.value)),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
