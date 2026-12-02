import 'dart:io';

import 'package:aviso_campus/main.dart';
import 'package:aviso_campus/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('registro, envío autorizado, aislamiento y caché', (
    tester,
  ) async {
    final services = await CampusServices.initialize();
    await services.auth.signOut();
    await tester.pumpWidget(CampusApp(services: services));
    if (Platform.isAndroid) await binding.convertFlutterSurfaceToImage();

    Future<void> waitFor(Finder finder) async {
      for (var iteration = 0; iteration < 450; iteration++) {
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

    final platform = Platform.isAndroid ? 'Android' : 'iOS';
    final one = 'Aviso individual · $platform';
    final several = 'Aviso para dos · $platform';
    final all = 'Aviso general · $platform';

    await waitFor(find.text('Inicia sesión'));
    await enter(find.byType(TextFormField).at(0), 'ana@example.test');
    await enter(find.byType(TextFormField).at(1), 'Incorrecta-2026!');
    await tap(find.text('Entrar'));
    await waitFor(find.text('Correo o contraseña incorrectos.'));
    await proof('01-credenciales');

    await tap(find.text('Crear una cuenta'));
    await enter(find.byType(TextFormField).at(0), 'Participante de prueba');
    await enter(
      find.byType(TextFormField).at(1),
      'prueba-${DateTime.now().millisecondsSinceEpoch}@example.test',
    );
    await enter(find.byType(TextFormField).at(2), 'AvisoDemo2026!');
    await tap(find.text('Crear cuenta'));
    await waitFor(find.text('Historial de avisos'));
    await tap(find.text('Perfil'));
    await waitFor(find.text('Estudiante'));
    final uid = services.auth.currentUser!.uid;
    await expectLater(
      services.profile(uid).update({'role': 'admin'}),
      throwsA(
        isA<FirebaseException>().having(
          (error) => error.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    await expectLater(
      services.profile('demo-ana').get(const GetOptions(source: Source.server)),
      throwsA(
        isA<FirebaseException>().having(
          (error) => error.code,
          'code',
          'permission-denied',
        ),
      ),
    );
    await enter(find.byType(TextField), 'Participante verificado');
    await tap(find.text('Guardar cambios'));
    await waitFor(find.text('Nombre actualizado.'));
    await proof('02-perfil');

    await tap(find.byTooltip('Cerrar sesión'));
    await tap(find.widgetWithText(OutlinedButton, 'Administración'));
    await tap(find.text('Enviar'));
    await waitFor(find.text('Redacta un aviso'));

    Future<void> compose(String title, int expected) async {
      await enter(find.byType(TextFormField).at(0), title);
      await enter(
        find.byType(TextFormField).at(1),
        'Consulta el calendario de la comunidad para más detalles.',
      );
      await tap(find.text('Enviar aviso'));
      await waitFor(find.text('Resultado del envío'));
      expect(
        find.text('Guardado en historial · Demo'),
        findsAtLeastNWidgets(expected),
      );
    }

    await tap(find.text('Ana · Estudiante'));
    await compose(one, 1);
    await tap(find.text('Bruno · Estudiante'));
    await compose(several, 2);
    await tap(find.text('Todas las cuentas autorizadas'));
    await compose(all, 3);
    await tester.ensureVisible(find.text('Resultado del envío'));
    await proof('03-envio');

    await tap(find.byTooltip('Cerrar sesión'));
    await tap(find.widgetWithText(OutlinedButton, 'Bruno'));
    await waitFor(find.text(several));
    expect(find.text(one), findsNothing);
    expect(find.text(all), findsWidgets);
    await proof('04-bruno');

    await tap(find.byTooltip('Cerrar sesión'));
    await tap(find.widgetWithText(OutlinedButton, 'Ana'));
    await waitFor(find.text(one));
    await services.db.disableNetwork();
    await waitFor(
      find.text(
        'Mostrando la copia del dispositivo mientras Firestore se sincroniza.',
      ),
    );
    await proof('05-sin-red');
    await tap(find.text(one).first);
    await waitFor(
      find.text('Consulta el calendario de la comunidad para más detalles.'),
    );
    await proof('06-detalle');
    await services.db.enableNetwork();
    final synced = await services
        .inbox('demo-ana')
        .get(const GetOptions(source: Source.server));
    expect(synced.docs.any((doc) => doc.data()['title'] == one), isTrue);
    await tap(find.byTooltip('Cerrar sesión'));
    await waitFor(find.text('Inicia sesión'));
  });
}
