import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/discovery/application/single_flow_controller.dart';
import 'package:ortam_app/features/discovery/domain/single_flow_state.dart';

void main() {
  test('single flow starts and can reset', () {
    final controller = SingleFlowController();

    expect(controller.state.stage, SingleStage.idle);
    controller.startSearch();
    expect(controller.state.stage, SingleStage.searching);
    controller.reset();
    expect(controller.state.stage, SingleStage.idle);

    controller.dispose();
  });
}
