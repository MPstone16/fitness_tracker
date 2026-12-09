import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Tiempo sin respuesta tras el cual se muestra el mensaje de refuerzo.
const fallReminderDelay = Duration(seconds: 15);

/// Muestra el diálogo de caída. Devuelve true si el usuario está bien y
/// false si pidió ayuda.
Future<bool> showFallAlertDialog(
  BuildContext context, {
  required VoidCallback onReminder,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => FallAlertDialog(onReminder: onReminder),
  );
  return result ?? true;
}

class FallAlertDialog extends StatefulWidget {
  const FallAlertDialog({
    super.key,
    required this.onReminder,
    this.reminderDelay = fallReminderDelay,
  });

  final VoidCallback onReminder;
  final Duration reminderDelay;

  @override
  State<FallAlertDialog> createState() => _FallAlertDialogState();
}

class _FallAlertDialogState extends State<FallAlertDialog> {
  Timer? _reminderTimer;
  bool _showReminder = false;

  @override
  void initState() {
    super.initState();
    _reminderTimer = Timer(widget.reminderDelay, () {
      if (!mounted) return;
      setState(() => _showReminder = true);
      widget.onReminder();
    });
  }

  @override
  void dispose() {
    _reminderTimer?.cancel();
    super.dispose();
  }

  void _answer(bool isOk) {
    _reminderTimer?.cancel();
    Navigator.of(context).pop(isOk);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Obliga a responder con un botón (no se cierra con "atrás").
      canPop: false,
      child: AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded,
            size: 48, color: Colors.orange),
        title: const Text('¿Estás bien?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Detectamos un movimiento brusco que parece una caída.',
              textAlign: TextAlign.center,
            ),
            if (_showReminder) ...[
              const SizedBox(height: 16),
              Container(
                key: const Key('fall-reminder'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red),
                ),
                child: const Text(
                  'No hemos recibido tu respuesta. Por favor, confirma que '
                  'estás bien tocando uno de los botones.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          OutlinedButton(
            onPressed: () => _answer(false),
            child: const Text('Necesito ayuda'),
          ),
          FilledButton(
            onPressed: () => _answer(true),
            child: const Text('Estoy bien'),
          ),
        ],
      ),
    );
  }
}
