/// End-to-end tests of the single-school Shule Altra mobile app:
///  * official Shule Altra app icon on onboarding & GradientASCII sign-in
///  * NO "Connect my school" multi-school selector & ZERO demo buttons on login
///  * unified 5-tab floating frosted glass dock with center Hardened AI tab
///  * Command Deck website parity (150 learners, Follow-up queue, ledger stream)
///  * Learners directory, search & dossier
///  * School Day operational tabs (Attendance, Finance, Academics, Timetable)
///  * More & Settings (Auto/Light/Dark adaptive theme, permissions, modules & sign out)
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shule_altra_mobile/app/app.dart';
import 'package:shule_altra_mobile/data/demo_credentials.dart';
import 'package:shule_altra_mobile/data/sample_gateway.dart';
import 'package:shule_altra_mobile/design/dock.dart';
import 'package:shule_altra_mobile/design/gradient_ascii.dart';
import 'package:shule_altra_mobile/design/tokens.dart';
import 'package:shule_altra_mobile/design/widgets.dart';
import 'package:shule_altra_mobile/screens/home.dart';

import 'fake_gateway.dart';

Widget _app(FakeGateway gateway, {AppMode initialMode = AppMode.onboarding}) =>
    ShuleApp.withGateway(gateway: gateway, initialMode: initialMode);

void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text);
  expect(target, findsWidgets, reason: 'nothing on screen says "$text"');
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('animated brand shield splash draws and hands off smoothly to onboarding', (tester) async {
    usePhoneScreen(tester);
    final gateway = FakeGateway();
    await tester.pumpWidget(
      ShuleApp.withGateway(gateway: gateway, initialMode: AppMode.splash),
    );
    await tester.pump();
    expect(find.byType(ShuleShieldMark), findsOneWidget);
    expect(find.text('Shule Altra'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.textContaining('Shule yako,'), findsOneWidget);
    await gateway.close();
  });

  testWidgets('onboarding displays Shule Altra icon in Light theme with zero demo buttons', (tester) async {
    usePhoneScreen(tester);
    final gateway = FakeGateway();
    await tester.pumpWidget(_app(gateway));
    await tester.pumpAndSettle();

    final tokens = ShuleTokens.of(tester.element(find.byType(ShuleLogoMark).first));
    expect(tokens.brightness, Brightness.light);
    expect(find.byType(ShuleLogoMark), findsWidgets);
    expect(find.text('Connect my school'), findsNothing);
    expect(find.text('Explore with demo account'), findsNothing);
    expect(find.textContaining('Mwalimu'), findsNothing);
    expect(find.textContaining('Nyerere'), findsNothing);
    expect(find.textContaining('Shule yako,'), findsOneWidget);

    await tapText(tester, 'Endelea');
    expect(find.textContaining('Kuchapisha PDF'), findsOneWidget);

    await tapText(tester, 'Endelea');
    expect(find.textContaining('Imeundwa kwa kila'), findsOneWidget);
    expect(find.text('Ingia kwenye Shule Altra'), findsOneWidget);
    expect(find.text('Explore with demo account'), findsNothing);
    await gateway.close();
  });

  testWidgets('sign-in uses GradientASCII horizon with zero demo buttons', (tester) async {
    usePhoneScreen(tester);
    final gateway = FakeGateway();
    await tester.pumpWidget(_app(gateway));
    await tester.pumpAndSettle();

    await tapText(tester, 'Ruka');
    expect(find.byType(ShuleGradientAscii), findsOneWidget);
    expect(find.textContaining('Shughuli za shule,'), findsOneWidget);
    expect(find.text('Ingia'), findsOneWidget);
    expect(find.text('Endelea kwa Google'), findsOneWidget);
    expect(find.text('One-tap demo roles'), findsNothing);
    expect(find.text('Administrator · Head Master'), findsNothing);
    await gateway.close();
  });

  testWidgets('role-based 5-tab dock keeps AI dead-center for Admin, Hostel, and Bursar', (tester) async {
    usePhoneScreen(tester);
    final gateway = SampleGateway();
    await tester.pumpWidget(
      ShuleApp.withGateway(gateway: gateway, initialMode: AppMode.signIn),
    );
    await tester.pumpAndSettle();

    // Sign in via real form as Hostel Warden
    await tester.enterText(find.byType(TextField).first, 'warden@shule.pro');
    await tester.enterText(find.byType(TextField).last, DemoCredentials.demoPassword);
    await tapText(tester, 'Ingia');

    final dock = find.byType(ShuleGlassDock);
    expect(find.descendant(of: dock, matching: find.text('Hostels')), findsOneWidget);
    expect(find.descendant(of: dock, matching: find.text('Boarders')), findsOneWidget);
    expect(find.descendant(of: dock, matching: find.text('AI')), findsOneWidget);
    expect(find.descendant(of: dock, matching: find.text('Roll Call')), findsOneWidget);
    expect(find.descendant(of: dock, matching: find.text('More')), findsOneWidget);
    expect(find.text('Boarding Wings & Occupancy'), findsOneWidget);

    // Tap center AI tab directly from bottom dock
    await tester.tap(find.descendant(of: dock, matching: find.text('AI')));
    await tester.pumpAndSettle();
    expect(find.text('Shule Altra AI'), findsOneWidget);
    expect(find.text('Protected · n8n EC2'), findsOneWidget);

    // Tap Boarders tab -> pre-filtered to 101 boarders
    await tester.tap(find.descendant(of: dock, matching: find.text('Boarders')));
    await tester.pumpAndSettle();
    expect(find.text('101 zimeonyeshwa'), findsOneWidget);

    // Switch role to Bursar inside More -> Finance / Balances / AI / Analytics / More
    await tester.tap(find.descendant(of: dock, matching: find.text('More')));
    await tester.pumpAndSettle();
    await tapText(tester, 'Bursar');
    expect(find.descendant(of: dock, matching: find.text('Finance')), findsOneWidget);
    expect(find.descendant(of: dock, matching: find.text('Balances')), findsOneWidget);
    expect(find.descendant(of: dock, matching: find.text('AI')), findsOneWidget);
    expect(find.descendant(of: dock, matching: find.text('Analytics')), findsOneWidget);

    await tester.tap(find.descendant(of: dock, matching: find.text('Analytics')));
    await tester.pumpAndSettle();
    expect(find.text('Fee Collection'), findsOneWidget);
    await tapText(tester, '90D');
    expect(find.textContaining('90D window'), findsOneWidget);
    await gateway.dispose();
  });

  test('timeGreetingFor adapts accurately across morning, afternoon, evening, and night', () {
    expect(timeGreetingFor(sw: false, now: DateTime(2026, 1, 1, 8)), 'Good morning');
    expect(timeGreetingFor(sw: true, now: DateTime(2026, 1, 1, 8)), 'Habari za asubuhi');
    expect(timeGreetingFor(sw: false, now: DateTime(2026, 1, 1, 14)), 'Good afternoon');
    expect(timeGreetingFor(sw: true, now: DateTime(2026, 1, 1, 14)), 'Habari za mchana');
    expect(timeGreetingFor(sw: false, now: DateTime(2026, 1, 1, 19)), 'Good evening');
    expect(timeGreetingFor(sw: true, now: DateTime(2026, 1, 1, 19)), 'Habari za jioni');
    expect(timeGreetingFor(sw: false, now: DateTime(2026, 1, 1, 22)), 'Good evening');
    expect(timeGreetingFor(sw: true, now: DateTime(2026, 1, 1, 22)), 'Habari za usiku');
  });

  testWidgets('Command Deck home supports time-aware EN/SW greeting and Admin role preview', (tester) async {
    usePhoneScreen(tester);
    final gateway = FakeGateway();
    await tester.pumpWidget(_app(gateway, initialMode: AppMode.sample));
    await tester.pumpAndSettle();

    expect(find.byType(ShuleGlassDock), findsOneWidget);
    expect(find.textContaining(timeGreetingFor(sw: true)), findsOneWidget);
    expect(find.text('150'), findsOneWidget);

    await tapText(tester, 'SW');
    expect(find.textContaining(timeGreetingFor(sw: false)), findsOneWidget);
    await tapText(tester, 'EN');
    expect(find.textContaining(timeGreetingFor(sw: true)), findsOneWidget);

    // Admin can preview any role right from Home and see the preview banner to exit back to Admin.
    await tapText(tester, 'Bursar');
    expect(find.text('Admin preview · Bursar'), findsOneWidget);
    expect(find.descendant(of: find.byType(ShuleGlassDock), matching: find.text('Finance')), findsOneWidget);
    await tapText(tester, 'Exit');
    expect(find.text('Admin preview · Bursar'), findsNothing);
    expect(find.textContaining(timeGreetingFor(sw: true)), findsOneWidget);

    await gateway.close();
  });

  testWidgets('Learners tab searches real 150-student register and opens dossier', (tester) async {
    usePhoneScreen(tester);
    final gateway = FakeGateway();
    await tester.pumpWidget(_app(gateway, initialMode: AppMode.sample));
    await tester.pumpAndSettle();

    await tapText(tester, 'Learners');
    expect(find.text('150'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'ALT-2026-107');
    await tester.pumpAndSettle();
    expect(find.text('FARAJA MUSSA SHAYO'), findsOneWidget);

    await tapText(tester, 'FARAJA MUSSA SHAYO');
    expect(find.text('Picha ya Ghala'), findsOneWidget);
    expect(find.text('Piga Picha'), findsOneWidget);
    expect(find.text('Kitabu cha Matokeo'), findsOneWidget);
    expect(find.text('Taarifa ya ada'), findsOneWidget);
    expect(find.text('Kitambulisho cha Mwanafunzi'), findsOneWidget);
    await gateway.close();
  });

  testWidgets('School Day exposes Attendance, Finance, Academics and Timetable', (tester) async {
    usePhoneScreen(tester);
    final gateway = FakeGateway();
    await tester.pumpWidget(_app(gateway, initialMode: AppMode.sample));
    await tester.pumpAndSettle();

    await tapText(tester, 'School Day');
    expect(find.text('Form 4 Roll Call'), findsOneWidget);

    await tapText(tester, 'Finance');
    expect(find.text('Global balances'), findsOneWidget);

    await tapText(tester, 'Academics');
    expect(find.text('Form 4 NECTA Ranking'), findsOneWidget);

    await tapText(tester, 'Timetable');
    expect(find.text('Form 4 · Monday'), findsOneWidget);
    await gateway.close();
  });

  testWidgets('More supports Auto/Light/Dark switching, permissions, modules and sign out', (tester) async {
    usePhoneScreen(tester);
    final gateway = FakeGateway();
    await tester.pumpWidget(_app(gateway, initialMode: AppMode.sample));
    await tester.pumpAndSettle();

    await tapText(tester, 'More');

    await tester.scrollUntilVisible(
      find.text('Giza'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Giza');
    final darkTokens = ShuleTokens.of(tester.element(find.byType(ShuleGlassDock)));
    expect(darkTokens.brightness, Brightness.dark);

    await tapText(tester, 'Mwanga');
    final lightTokens = ShuleTokens.of(tester.element(find.byType(ShuleGlassDock)));
    expect(lightTokens.brightness, Brightness.light);

    await tester.scrollUntilVisible(
      find.text('Arifa'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Arifa'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Chakula, Jiko na Wasambazaji'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Chakula, Jiko na Wasambazaji'), findsOneWidget);
    expect(find.text('Shule Guide'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Toka'),
      -260,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Toka');
    expect(find.byType(ShuleGradientAscii), findsOneWidget);
    await gateway.close();
  });

  testWidgets('Android Back button walks back through tabs to Home before asking to exit', (tester) async {
    usePhoneScreen(tester);
    final gateway = FakeGateway();
    await tester.pumpWidget(_app(gateway, initialMode: AppMode.sample));
    await tester.pumpAndSettle();

    // Navigate Home -> AI -> More
    await tapText(tester, 'AI');
    expect(find.text('Shule Altra AI'), findsOneWidget);
    await tapText(tester, 'More');
    expect(find.text('Zaidi na Mipangilio'), findsOneWidget);

    // Back 1 -> returns to AI
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Shule Altra AI'), findsOneWidget);

    // Back 2 -> returns to Home
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.textContaining(timeGreetingFor(sw: true)), findsOneWidget);

    // Back 3 on Home -> shows exit confirmation instead of closing immediately
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Press back again to exit Shule Altra'), findsOneWidget);
    await gateway.close();
  });
}
