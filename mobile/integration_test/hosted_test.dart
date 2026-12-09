import 'dart:io';

import 'package:aviso_campus/main.dart';
import 'package:aviso_campus/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const password = String.fromEnvironment('P7_HOSTED_TEST_PASSWORD');

  testWidgets('app cliente contra el servidor autohospedado', (tester) async {
    expect(selfHosted, isTrue);
    expect(password.length, greaterThanOrEqualTo(8));
    final services = await CampusServices.initialize();
    final active = services.currentAccount;
    if (active != null) {
      final push = PushDevices(services, (_) {});
      await push.signOut(active);
    }
    await tester.pumpWidget(CampusApp(services: services));
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();

    Future<void> waitFor(Finder finder) async {
      for (var attempt = 0; attempt < 300; attempt++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (finder.evaluate().isNotEmpty) return;
      }
      expect(finder, findsWidgets);
    }

    Future<void> tap(Finder finder) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await waitFor(finder);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pump();
    }

    Future<void> enter(Finder finder, String value) async {
      await waitFor(finder);
      await tester.ensureVisible(finder);
      await tester.enterText(finder, value);
      await tester.pump();
    }

    Future<void> proof(String name) async {
      await tester.pumpAndSettle();
      await binding.takeScreenshot(name);
    }

    Future<void> login(String email, String secret) async {
      await waitFor(find.text('Inicia sesión'));
      await enter(find.byType(TextFormField).at(0), email);
      await enter(find.byType(TextFormField).at(1), secret);
      await tap(find.text('Entrar'));
    }

    Future<void> logout() async {
      await tap(find.byTooltip('Cerrar sesión'));
      await waitFor(find.text('Inicia sesión'));
    }

    final platform = Platform.isAndroid ? 'Android' : 'iOS';
    final runId = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final studentEmail = 'alumna-$runId@example.test';
    final studentName = 'Ana ($platform)';
    final updatedName = 'Ana verificada ($platform) $runId';
    final one = 'Aviso individual · $platform · $runId';
    final several = 'Aviso para dos · $platform · $runId';
    final all = 'Aviso general · $platform · $runId';
    const body = 'Consulta el calendario de la comunidad para más detalles.';

    await login('bruno@example.test', 'Incorrecta-2026!');
    await waitFor(find.text('Correo o contraseña incorrectos.'));
    await proof('01-credenciales');

    await tap(find.text('Crear una cuenta'));
    await enter(find.byType(TextFormField).at(0), studentName);
    await enter(find.byType(TextFormField).at(1), studentEmail);
    await enter(find.byType(TextFormField).at(2), password);
    await tap(find.text('Crear cuenta'));
    await waitFor(find.text('Historial de avisos'));
    await tap(find.text('Perfil'));
    await waitFor(find.text('Estudiante'));

    final student = services.currentAccount!;
    final restored = await CampusServices.initialize();
    expect(restored.currentAccount?.uid, student.uid);
    await expectLater(
      services.request(
        student,
        'PATCH',
        '/v1/profile',
        body: {'role': 'admin'},
      ),
      throwsA(isA<ServiceError>().having((error) => error.status, 'HTTP', 403)),
    );

    await enter(find.byType(TextField), updatedName);
    await tap(find.text('Guardar cambios'));
    await waitFor(find.text('Nombre actualizado.'));
    await proof('02-perfil');
    await logout();

    await login('admin@example.test', password);
    await tap(find.text('Enviar'));
    await waitFor(find.text('Redacta un aviso'));

    Future<void> compose(String title, int expected) async {
      await enter(find.byType(TextFormField).at(0), title);
      await enter(find.byType(TextFormField).at(1), body);
      await tap(find.text('Enviar aviso'));
      await waitFor(find.text('Resultado del envío'));
      expect(
        find.text('Guardado en el servidor · Historial'),
        findsAtLeastNWidgets(expected),
      );
    }

    await tap(find.widgetWithText(CheckboxListTile, updatedName));
    await compose(one, 1);
    await tap(find.widgetWithText(CheckboxListTile, 'Bruno'));
    await compose(several, 2);
    await tap(find.text('Todas las cuentas autorizadas'));
    await compose(all, 3);
    await tester.ensureVisible(find.text('Resultado del envío'));
    await proof('03-envio');

    await logout();
    await login('bruno@example.test', password);
    await waitFor(find.text(several));
    expect(find.text(one), findsNothing);
    expect(find.text(all), findsWidgets);
    await proof('04-bruno');

    await logout();
    await login(studentEmail, password);
    await waitFor(find.text(one));
    expect(find.text(several), findsWidgets);
    expect(find.text(all), findsWidgets);

    final inbox = await services.request(
      services.currentAccount!,
      'GET',
      '/v1/inbox',
    );
    final notices = (inbox['notices'] as List).cast<Map<String, dynamic>>();
    final id = notices.firstWhere((notice) => notice['title'] == one)['id'];
    await tap(find.text(one));
    await waitFor(find.text(body));
    await proof('05-detalle');

    await logout();
    await login('bruno@example.test', password);
    await waitFor(find.text(several));
    await expectLater(
      services.request(services.currentAccount!, 'GET', '/v1/inbox/$id'),
      throwsA(isA<ServiceError>().having((error) => error.status, 'HTTP', 404)),
    );
    await logout();
  });
}
