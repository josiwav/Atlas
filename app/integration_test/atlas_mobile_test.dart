import 'package:atlas/main.dart' as atlas;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/academic_scenario.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'onboards, organizes an undated activity, and finds it after a theme change',
    (tester) async {
      await atlas.main();
      await runAcademicScenario(tester);
    },
  );
}
