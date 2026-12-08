import 'package:material_ui/material_ui.dart';

import '../data/bisindo_curriculum.dart';
import '../models/bisindo_word.dart';
import '../screens/auth_screen.dart';
import '../screens/boss_level_ai_roleplay_screen.dart';
import '../screens/feelsound_musik_taktil_screen.dart';
import '../screens/feelsound_radar_musik_taktil_screen.dart';
import '../screens/home_learning_path_screen.dart';
import '../screens/kamus_dialek_pribadi_screen.dart';
import '../screens/kamus_isyarat_screen.dart';
import '../screens/leaderboard_screen.dart';
import '../screens/lesson_ai_camera_practice_screen.dart';
import '../screens/lesson_peragaan_gerakan_screen.dart';
import '../screens/mode_jembatan_komunikasi_screen.dart';
import '../screens/mode_meja_bicara_screen.dart';
import '../screens/pengaturan_aksesibilitas_screen.dart';
import '../screens/profil_pengguna_screen.dart';
import '../screens/streak_screen.dart';

class AppRouter {
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case '/auth':
        return _page(const AuthScreen(), settings);
      case '/':
        return _page(const HomeLearningPathScreen(), settings);
      case '/streak':
        return _page(const StreakScreen(), settings);
      case '/leaderboard':
        return _page(const LeaderboardScreen(), settings);
      case '/lesson-demo':
        final word = settings.arguments is BisindoWord
            ? settings.arguments as BisindoWord
            : BisindoCurriculum.findById('halo');
        return _page(LessonPeragaanGerakanScreen(word: word), settings);
      case '/lesson-practice':
        final word = settings.arguments is BisindoWord
            ? settings.arguments as BisindoWord
            : BisindoCurriculum.findById('halo');
        return _page(LessonAiCameraPracticeScreen(word: word), settings);
      case '/boss-roleplay':
        final scenario = settings.arguments is RoleplayScenario
            ? settings.arguments as RoleplayScenario
            : BisindoCurriculum.units.first.bossScenario;
        return _page(BossLevelAiRoleplayScreen(scenario: scenario), settings);
      case '/jembatan':
        return _page(const ModeJembatanKomunikasiScreen(), settings);
      case '/meja-bicara':
        return _page(const ModeMejaBicaraScreen(), settings);
      case '/kamus':
        return _page(const KamusIsyaratScreen(), settings);
      case '/dialek-pribadi':
        return _page(const KamusDialekPribadiScreen(), settings);
      case '/feelsound':
        return _page(const FeelSoundRadarScreen(), settings);
      case '/musik-taktil':
        return _page(const FeelSoundMusikTaktilScreen(), settings);
      case '/aksesibilitas':
        return _page(const PengaturanAksesibilitasScreen(), settings);
      case '/profil':
        return _page(const ProfilPenggunaScreen(), settings);
      default:
        return _page(const HomeLearningPathScreen(), settings);
    }
  }

  static MaterialPageRoute<dynamic> _page(Widget child, RouteSettings settings) {
    return MaterialPageRoute<dynamic>(
      builder: (_) => child,
      settings: settings,
    );
  }
}
