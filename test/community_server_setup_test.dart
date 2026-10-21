import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sign_swipe/community/community_state.dart';
import 'package:sign_swipe/ui/screens/community/community_page.dart';

import 'support/pump_app.dart';

/// Learners are never asked for a server's IP address (QA M-2): the address
/// comes with the build (COMMUNITY_URL); only a developer build lets one be
/// typed in.
void main() {
  Future<void> openCommunity(WidgetTester tester, {required bool developer}) async {
    await pumpApp(tester, overrides: [serverSetupAllowedProvider.overrideWithValue(developer)]);
    tester.state<NavigatorState>(find.byType(Navigator).first).push(MaterialPageRoute<void>(builder: (_) => const CommunityPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('a learner without a configured server sees that it is not open, no address box', (tester) async {
    await openCommunity(tester, developer: false);
    expect(find.text('Connect to the community server'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('192.168'), findsNothing);
    expect(find.text("The community isn't open yet"), findsOneWidget);
  });

  testWidgets('a developer build still lets the address be typed in', (tester) async {
    await openCommunity(tester, developer: true);
    expect(find.text('Connect to the community server'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
}
