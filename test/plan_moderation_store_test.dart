import 'package:flutter_test/flutter_test.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('plan owner can remove and ban a participant', () async {
    SharedPreferences.setMockInitialValues({});

    final created = await LocalPlanStore.create(
      neighborhoodId: 'konyaalti',
      title: 'Plan moderasyon testi',
      category: 'Kahve',
      time: 'Bugün 20:00',
      venue: 'Beach Park',
      capacity: 6,
      hostName: 'Furkan',
    );
    final withParticipant = created.copyWith(
      participants: 2,
      participantProfiles: [
        ...created.participantProfiles,
        const PlanParticipant(id: 'guest_1', displayName: 'Deniz'),
      ],
    );
    await LocalPlanStore.save(withParticipant);

    final updated = await LocalPlanStore.removeParticipant(
      planId: created.id,
      participantId: 'guest_1',
      banFromPlan: true,
    );

    expect(updated.participantProfiles, hasLength(1));
    expect(updated.bannedParticipantIds, contains('guest_1'));
    expect(updated.participants, 1);
  });

  test('deleted local plan does not reappear', () async {
    SharedPreferences.setMockInitialValues({});

    final created = await LocalPlanStore.create(
      neighborhoodId: 'lara',
      title: 'Silinecek plan',
      category: 'Sosyalleşme',
      time: 'Yarın 19:00',
      venue: 'Lara',
      capacity: 4,
      hostName: 'Furkan',
    );
    await LocalPlanStore.delete(created.id);

    expect(await LocalPlanStore.findById(created.id), isNull);
  });
}
