enum PlayerCoverStyle {
  classic('当前封面', '保留慧声飞扬现有封面舞台'),
  vinyl('精密黑胶', '唱片旋转与 S 型唱臂'),
  prism('棱镜方形', '色散光晕与流光边框'),
  immersive('沉浸渐变', '封面融入全屏背景');

  const PlayerCoverStyle(this.label, this.description);

  final String label;
  final String description;

  static PlayerCoverStyle fromStorage(String? value) =>
      PlayerCoverStyle.values.firstWhere(
        (style) => style.name == value,
        orElse: () => PlayerCoverStyle.classic,
      );
}

enum PlayerBackgroundStyle {
  coverBlur('封面虚化', '柔和色彩弥散'),
  fluidAurora('流体极光', '缓慢流动的多色光带'),
  rhythmHalo('律动光晕', '随播放呼吸的环形光晕'),
  starlightNebula('暗夜星尘', '深色星云与微光星点');

  const PlayerBackgroundStyle(this.label, this.description);

  final String label;
  final String description;

  static PlayerBackgroundStyle fromStorage(String? value) =>
      PlayerBackgroundStyle.values.firstWhere(
        (style) => style.name == value,
        orElse: () => PlayerBackgroundStyle.coverBlur,
      );
}
