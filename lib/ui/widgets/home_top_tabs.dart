import 'package:flutter/material.dart';

import '../../services/app_haptics.dart';
import 'app_selection_tabs.dart';

class HomeTopTabs extends StatelessWidget {
  const HomeTopTabs({required this.index, required this.onChanged, super.key});

  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => AppSelectionTabs(
    labels: const ['推荐', '排行榜', '电台', '听书'],
    icons: const [
      Icons.auto_awesome_rounded,
      Icons.leaderboard_rounded,
      Icons.radio_rounded,
      Icons.headphones_rounded,
    ],
    selectedIndex: index,
    showSelectedShadow: false,
    padding: const EdgeInsets.symmetric(vertical: 6),
    onChanged: (value) {
      AppHaptics.selectionClick();
      onChanged(value);
    },
  );
}
