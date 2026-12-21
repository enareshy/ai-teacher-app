import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/catalogue.dart';
import 'offline/answer_store.dart';
import 'offline/net_status.dart';
import 'offline/offline_paths.dart';
import 'offline/offline_teacher.dart';
import 'offline/pack_service.dart';
import 'offline/sync_service.dart';
import 'services/ai_link_service.dart';
import 'services/app_state.dart';
import 'services/auth_service.dart';
import 'services/consent_service.dart';
import 'services/progress_service.dart';
import 'services/rewards_service.dart';
import 'services/teacher_api.dart';

/// Starts every service the app uses and returns them as providers.
/// Tests pass their own [net] to choose online or offline.
Future<List<SingleChildWidget>> startServices({required AuthService auth, NetStatus? net}) async {
  final state = AppState();
  final progress = ProgressService();
  final rewards = RewardsService();
  final netStatus = net ?? NetStatus();
  final link = AiLinkService();
  final results = await Future.wait([
    Catalogue.load(),
    auth.init(),
    state.init(),
    progress.init(),
    rewards.init(),
    SharedPreferences.getInstance(),
    OfflinePaths.init(),
    link.init(),
    if (net == null) netStatus.init(),
  ]);
  final catalogue = results[0] as Catalogue;
  final prefs = results[5] as SharedPreferences;
  final api = TeacherApi(auth, link: link)..language = state.language;
  state.addListener(() => api.language = state.language);
  final answers = AnswerStore(prefs);
  final packs = PackService(api: api, state: state, answers: answers, catalogue: catalogue);
  final consent = ConsentService(api);
  await consent.init(); // makes this phone's backup id before the sync service reads it
  final sync = SyncService(
      api: api,
      catalogue: catalogue,
      progress: progress,
      net: netStatus,
      consent: consent,
      rewards: rewards,
      state: state);
  await Future.wait([packs.init(), sync.init()]);
  return [
    ChangeNotifierProvider<AuthService>.value(value: auth),
    ChangeNotifierProvider<AppState>.value(value: state),
    ChangeNotifierProvider<ProgressService>.value(value: progress),
    ChangeNotifierProvider<RewardsService>.value(value: rewards),
    ChangeNotifierProvider<NetStatus>.value(value: netStatus),
    ChangeNotifierProvider<PackService>.value(value: packs),
    ChangeNotifierProvider<SyncService>.value(value: sync),
    ChangeNotifierProvider<ConsentService>.value(value: consent),
    ChangeNotifierProvider<AiLinkService>.value(value: link),
    Provider<Catalogue>.value(value: catalogue),
    Provider<TeacherApi>.value(value: api),
    Provider<AnswerStore>.value(value: answers),
    Provider<OfflineTeacher>.value(
        value: OfflineTeacher(catalogue: catalogue, state: state, store: answers)),
  ];
}
