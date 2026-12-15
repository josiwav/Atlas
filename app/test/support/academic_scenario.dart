import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.pumpAndSettle();
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder.hitTestable(),
      150,
      scrollable: find.byType(Scrollable).last,
    );
  }
  await tester.tap(finder.hitTestable().last);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextField, label);
  if (field.hitTestable().evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      field.hitTestable(),
      120,
      scrollable: find.byType(Scrollable).last,
    );
  }
  await tester.enterText(field.hitTestable().last, value);
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> chooseDate(WidgetTester tester, String button) async {
  await tapVisible(tester, find.text(button));
  final dialog = find.byType(DatePickerDialog);
  expect(dialog, findsOneWidget);
  final label = MaterialLocalizations.of(tester.element(dialog)).okButtonLabel;
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> runAcademicScenario(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tapVisible(tester, find.text('Empezar'));
  await enter(tester, 'Nombre del programa', 'Ciencias ambientales');
  await enter(tester, 'Nombre del período', 'Bloque de prueba');
  await enter(tester, 'Tipo de período', 'Intensivo');
  await chooseDate(tester, 'Fecha de inicio');
  await chooseDate(tester, 'Fecha de fin');
  await tapVisible(tester, find.text('Guardar'));

  expect(
    find.text('Ciencias ambientales'),
    findsWidgets,
    reason: tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data)
        .join(' | '),
  );
  await tapVisible(tester, find.text('Nueva materia'));
  await enter(tester, 'Nombre de la materia', 'Ecología');
  await tapVisible(tester, find.text('Guardar'));
  expect(find.text('Ecología'), findsOneWidget);

  await tester.tap(find.text('Agenda'));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.text('Actividades'));
  await tapVisible(tester, find.text('Nueva actividad'));
  await enter(tester, 'Título', 'Informe sin fecha');
  await tapVisible(tester, find.text('Guardar actividad'));
  expect(find.text('Informe sin fecha'), findsOneWidget);
  final undated = find.widgetWithText(ChoiceChip, 'Sin fecha');
  expect(
    undated,
    findsOneWidget,
    reason: tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.data)
        .join(' | '),
  );
  await tapVisible(tester, undated);
  expect(find.text('Informe sin fecha'), findsOneWidget);

  await tester.tap(find.text('Materias').last);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Apariencia'));
  await tester.pumpAndSettle();
  await tapVisible(tester, find.text('Oscuro'));
  expect(
    tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
    ThemeMode.dark,
  );
  await tester.tap(find.byType(BackButton));
  await tester.pumpAndSettle();

  await tester.tap(find.byTooltip('Buscar'));
  await tester.pumpAndSettle();
  await enter(
    tester,
    'Buscar materias, actividades o documentos',
    'Informe sin fecha',
  );
  await tester.tap(find.byTooltip('Buscar').hitTestable().last);
  await tester.pumpAndSettle();
  await tapVisible(tester, find.text('Informe sin fecha'));
  expect(find.text('Estado de trabajo'), findsOneWidget);
  expect(tester.takeException(), isNull);
}
