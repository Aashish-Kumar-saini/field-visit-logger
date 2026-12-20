import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../data/network_monitor.dart';
import '../../data/visit.dart';
import '../controllers/log_visit_controller.dart';
import '../widgets/status_badge.dart';

class LogVisitScreen extends StatefulWidget {
  const LogVisitScreen({super.key});

  @override
  State<LogVisitScreen> createState() => _LogVisitScreenState();
}

class _LogVisitScreenState extends State<LogVisitScreen> {
  final _form = GlobalKey<FormState>();
  final _shopName = TextEditingController();
  final _note = TextEditingController();
  late final _controller = Get.find<LogVisitController>();
  VisitOutcome? _outcome;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final saved = await _controller.save(
      shopName: _shopName.text,
      outcome: _outcome!,
      note: _note.text,
    );
    if (saved && mounted && ModalRoute.of(context)?.isCurrent == true) {
      Get.back<void>();
    }
  }

  @override
  void dispose() {
    _shopName.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final saving = _controller.saving.value;
    final hasError = _controller.hasError.value;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Log visit')),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ValueListenableBuilder(
                        valueListenable: _controller.network.status,
                        builder: (context, status, _) {
                          if (status != NetworkStatus.offline) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 24),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                StatusBadge.network(status),
                                const SizedBox(height: 8),
                                const Text(
                                  'Your visit will be saved on this device and synced when you reconnect.',
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      TextFormField(
                        controller: _shopName,
                        enabled: !saving,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Shop name',
                        ),
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? 'Enter a shop name.'
                            : null,
                      ),
                      const SizedBox(height: 18),
                      DropdownButtonFormField<VisitOutcome>(
                        initialValue: _outcome,
                        isExpanded: true,
                        itemHeight: null,
                        decoration: const InputDecoration(labelText: 'Outcome'),
                        items: [
                          for (final outcome in VisitOutcome.values)
                            DropdownMenuItem(
                              value: outcome,
                              child: Text(outcome.label),
                            ),
                        ],
                        onChanged: saving ? null : (value) => _outcome = value,
                        validator: (value) =>
                            value == null ? 'Choose an outcome.' : null,
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _note,
                        enabled: !saving,
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.multiline,
                        minLines: 4,
                        maxLines: 8,
                        decoration: const InputDecoration(
                          labelText: 'Notes (optional)',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (hasError)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Couldn’t save the visit on this device. Try saving again.',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                            semanticsLabel: 'Save failed. Try saving again.',
                          ),
                        ),
                      FilledButton.icon(
                        onPressed: saving ? null : _save,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        icon: saving
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_rounded),
                        label: Text(saving ? 'Saving…' : 'Save visit'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  });
}
