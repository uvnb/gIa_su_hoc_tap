import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/providers.dart';
import 'features/ask/ask_screen.dart';
import 'features/break_time/break_time_screen.dart';
import 'features/break_time/sleep_screen.dart';
import 'features/capture/capture_screen.dart';
import 'features/capture/crop_screen.dart';
import 'features/english/english_island_screen.dart';
import 'features/friend/friend_screen.dart';
import 'features/english/english_topic_screen.dart';
import 'features/exam/exam_home_screen.dart';
import 'features/exam/exam_models.dart';
import 'features/exam/exam_result_screen.dart';
import 'features/exam/exam_service.dart';
import 'features/exam/exam_take_screen.dart';
import 'features/games/balloon/balloon_game_screen.dart';
import 'features/games/memory/memory_game_screen.dart';
import 'features/games/blocks/block_game_screen.dart';
import 'features/games/games_hub_screen.dart';
import 'features/games/runner/word_runner_screen.dart';
import 'features/games/wish_screen.dart';
import 'features/home/home_screen.dart';
import 'features/vietnam/vietnam_island_screen.dart';
import 'features/physics/physics_island_screen.dart';
import 'features/subjects/subjects_screen.dart';
import 'features/astronaut/astronaut_screen.dart';
import 'features/physics/phet_screen.dart';
import 'features/mystery/mystery_box_screen.dart';
import 'features/offline/offline_practice_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/onboarding/profile_form_screen.dart';
import 'features/parent/parent_gate_screen.dart';
import 'features/parent/parent_home_screen.dart';
import 'features/tutor/tutor_screen.dart';
import 'models/child_profile.dart';
import 'models/tutor_models.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final store = ref.read(localStoreProvider);
  return GoRouter(
    initialLocation: store.onboardingDone && store.profiles().isNotEmpty ? '/home' : '/onboarding',
    routes: [
      GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/home', builder: (_, __) => const HomeScreen()),
      GoRoute(
        path: '/capture',
        builder: (_, s) => CaptureScreen(subject: (s.extra as String?) ?? 'math'),
      ),
      GoRoute(
        path: '/crop',
        builder: (_, s) {
          final args = s.extra as (Uint8List, String);
          return CropScreen(bytes: args.$1, subject: args.$2);
        },
      ),
      GoRoute(path: '/ask', builder: (_, s) => AskScreen(subject: (s.extra as String?) ?? 'math')),
      GoRoute(path: '/tutor', builder: (_, s) => TutorScreen(launch: s.extra as TutorLaunch)),
      GoRoute(path: '/mystery', builder: (_, __) => const MysteryBoxScreen()),
      GoRoute(path: '/practice', builder: (_, s) => OfflinePracticeScreen(subject: (s.extra as String?) ?? 'math')),
      GoRoute(path: '/break', builder: (_, __) => const BreakTimeScreen()),
      GoRoute(path: '/english', builder: (_, __) => const EnglishIslandScreen()),
      GoRoute(
          path: '/vietnam', builder: (_, s) => VietnamIslandScreen(initialTopic: (s.extra as String?) ?? 'history')),
      GoRoute(path: '/friend', builder: (_, __) => const FriendScreen()),
      GoRoute(path: '/physics', builder: (_, __) => const PhysicsIslandScreen()),
      GoRoute(path: '/subjects', builder: (_, __) => const SubjectsScreen()),
      GoRoute(path: '/exam', builder: (_, __) => const ExamHomeScreen()),
      GoRoute(path: '/exam/take', builder: (_, s) => ExamTakeScreen(draft: s.extra as ExamDraft)),
      GoRoute(
        path: '/exam/result',
        builder: (_, s) {
          final a = s.extra as (Exam, ExamResult, Map<String, String>);
          return ExamResultScreen(exam: a.$1, result: a.$2, answers: a.$3);
        },
      ),
      GoRoute(path: '/astronaut', builder: (_, __) => const AstronautScreen()),
      GoRoute(path: '/physics/lab', builder: (_, s) => physicsLabScreen((s.extra as String?) ?? 'circuit')),
      GoRoute(path: '/physics/phet', builder: (_, s) => PhetScreen(simId: (s.extra as String?) ?? '')),
      GoRoute(
        path: '/english/topic',
        builder: (_, s) => EnglishTopicScreen(topicId: (s.extra as String?) ?? 'animals'),
      ),
      GoRoute(path: '/games', builder: (_, __) => const GamesHubScreen()),
      GoRoute(path: '/games/blocks', builder: (_, __) => const BlockGameScreen()),
      GoRoute(path: '/games/runner', builder: (_, __) => const WordRunnerScreen()),
      GoRoute(path: '/games/balloon', builder: (_, __) => const BalloonGameScreen()),
      GoRoute(path: '/games/memory', builder: (_, __) => const MemoryGameScreen()),
      GoRoute(path: '/wish', builder: (_, __) => const WishScreen()),
      GoRoute(path: '/sleep', builder: (_, s) => SleepScreen(reason: (s.extra as String?) ?? 'limit')),
      GoRoute(path: '/parent', builder: (_, s) => ParentGateScreen(next: (s.extra as String?) ?? '/parent/home')),
      GoRoute(path: '/parent/home', builder: (_, __) => const ParentHomeScreen()),
      GoRoute(
        path: '/profile',
        builder: (_, s) => ProfileFormScreen(existing: s.extra as ChildProfile?),
      ),
    ],
  );
});
