import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/discovery/application/duo_flow_controller.dart';
import 'package:ortam_app/features/discovery/domain/duo_flow_state.dart';

void main() {
  test('duo flow requires friend before search', () {
    final controller = DuoFlowController();

    expect(controller.state.stage, DuoStage.waitingFriend);
    controller.simulateFriendJoined();
    expect(controller.state.stage, DuoStage.duoReady);
    controller.startSearch();
    expect(controller.state.stage, DuoStage.searching);
    controller.reset();
    expect(controller.state.stage, DuoStage.waitingFriend);

    controller.dispose();
  });
}
