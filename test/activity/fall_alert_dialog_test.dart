import 'package:fitness_tracker/features/activity/presentation/widgets/fall_alert_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('muestra el refuerzo a los 15 s sin respuesta', (tester) async {
    var reminders = 0;
    bool? answer;

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () async {
            answer = await showFallAlertDialog(
              context,
              onReminder: () => reminders++,
            );
          },
          child: const Text('abrir'),
        ),
      ),
    ));

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('¿Estás bien?'), findsOneWidget);
    expect(find.byKey(const Key('fall-reminder')), findsNothing);

    await tester.pump(const Duration(seconds: 14));
    expect(find.byKey(const Key('fall-reminder')), findsNothing);

    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('fall-reminder')), findsOneWidget);
    expect(reminders, 1);

    await tester.tap(find.text('Estoy bien'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
    expect(find.text('¿Estás bien?'), findsNothing);
  });

  testWidgets('responder antes de 15 s cancela el refuerzo', (tester) async {
    var reminders = 0;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => ElevatedButton(
          onPressed: () =>
              showFallAlertDialog(context, onReminder: () => reminders++),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Necesito ayuda'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));
    expect(reminders, 0);
  });
}
