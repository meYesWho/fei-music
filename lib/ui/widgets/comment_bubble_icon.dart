import 'package:flutter/material.dart';

/// 评论图标：右上角开缺口的气泡，数字骑在缺口里。
///
/// 有数字时顶边只画到 55% 处、右边从 43% 高度才起笔，中间留出缺口，
/// 数字从缺口里探出去、右端越过气泡右边界；无数字时缺口闭合，
/// 画成完整圆角气泡，避免露出空缺口。
///
/// 与同排 `_ProgressMvButton` 胶囊保持同一视觉量级与色深：
/// - 气泡高 0.84×宽 ≈ MV 胶囊高 20，整块（含骑在缺口上的数字）只比
///   MV 高出约 3dp，数字本身字号压到 7~8dp，不会压过 MV 文字。
/// - 内部底 18% + 描边 1.15dp / 62% + 圆点、数字 90%：
///   底色比 MV 的 12% 略深一档，因为气泡内部大面积是空的，同样 12%
///   会显得比「有粗字填底」的 MV 胶囊更浅更飘。
class CommentBubbleIcon extends StatelessWidget {
  const CommentBubbleIcon({
    super.key,
    this.count,
    this.color = Colors.white,
    this.bubbleWidth = 23,
  });

  /// 已格式化好的数字（如 `2w+`）；为 null 时画完整气泡，不带数字。
  final String? count;

  /// 基色：底色 18%、线条 62%、数字 90%，与 MV 胶囊同一色系档位。
  final Color color;

  /// 气泡宽度，高度按 0.84 比例推算。默认 23（气泡高约 19.3），
  /// 与同排 MV 胶囊（30×20）等高，避免评论图标显得比 MV 大一圈。
  final double bubbleWidth;

  @override
  Widget build(BuildContext context) {
    final w = bubbleWidth;
    final h = w * .84;
    final badge = count;
    final fontSize = h * .38;
    // 数字顶部高出气泡顶边，整块往下让出这一行，避免内容溢出错位。
    // lift 恒为正：播放页无评论数时也显示 0，缺口与数字的布局稳定不跳动。
    final lift = badge == null ? 0.0 : h * .09;
    // 气泡本体垂直居中：上方留出数字、下方留同样多的空，整块放进
    // 48 高的进度条行时视觉重心正好落在中线上，不会显歪。
    final pad = lift;
    // 气泡本体在整块里水平居中，数字往右侧探出去：这样外层 Center 时
    // 气泡中心和旁边的 MV 胶囊对齐，不会因为右侧多了数字而整体偏左。
    final boxW = w * 1.62;
    final bubbleLeft = (boxW - w) / 2;

    return SizedBox(
      width: boxW,
      height: h + pad * 2,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: bubbleLeft,
            top: pad,
            child: CustomPaint(
              size: Size(w, h),
              painter: _BubblePainter(
                color: color,
                notched: badge != null,
              ),
            ),
          ),
          if (badge != null)
            Positioned(
              left: bubbleLeft + w * .68,
              top: pad - lift,
              child: Text(
                badge,
                maxLines: 1,
                textHeightBehavior: const TextHeightBehavior(
                  applyHeightToFirstAscent: false,
                  applyHeightToLastDescent: false,
                ),
                style: TextStyle(
                  fontSize: fontSize,
                  height: 1,
                  letterSpacing: -fontSize * .02,
                  fontWeight: FontWeight.w800,
                  color: color.withValues(alpha: .90),
                  shadows: [
                    // 歌词页背景是模糊封面，加一层极淡暗影保证数字不糊。
                    Shadow(
                      color: Colors.black.withValues(alpha: .32),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 气泡轮廓：圆角矩形描边（右上可开缺口）+ 内部两个点。
class _BubblePainter extends CustomPainter {
  _BubblePainter({required this.color, required this.notched});

  final Color color;

  /// 右上角是否开缺口（有数字时开，没数字时闭合成完整气泡）。
  final bool notched;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = w * .84;
    // 描边宽度和透明度与 MV 胶囊的 Border.all 完全一致（1.15 / 58%）：
    // 两个并排时边框是同一根线，不会有谁厚谁薄、谁深谁浅的落差。
    final stroke = 1.15;
    final radius = h * .22;

    final rect = Rect.fromLTRB(
      stroke / 2,
      stroke / 2,
      w - stroke / 2,
      h - stroke / 2,
    );

    final line = Paint()
      ..color = color.withValues(alpha: .62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    // 内部底比 MV 胶囊的 12% 深一档（18%）：气泡里大部分是空面积，
    // 只有靠更深的底色才能和「粗字填满内部」的 MV 视觉色深拉平。
    final fill = Paint()
      ..color = color.withValues(alpha: .18)
      ..style = PaintingStyle.fill;

    if (notched) {
      // 顶边画到 55% 处收笔，右边从 43% 高度起笔，中间留出数字的位置。
      final notchX = rect.left + rect.width * .55;
      final notchY = rect.top + rect.height * .43;
      final path = Path()
        ..moveTo(notchX, rect.top)
        ..lineTo(rect.left + radius, rect.top)
        ..arcToPoint(
          Offset(rect.left, rect.top + radius),
          radius: Radius.circular(radius),
          // 路径整体是逆时针绕行（顶边→左→底→右），弧必须跟着走逆时针，
          // 用默认的顺时针会画成内凹的假折角。
          clockwise: false,
        )
        ..lineTo(rect.left, rect.bottom - radius)
        ..arcToPoint(
          Offset(rect.left + radius, rect.bottom),
          radius: Radius.circular(radius),
          clockwise: false,
        )
        ..lineTo(rect.right - radius, rect.bottom)
        ..arcToPoint(
          Offset(rect.right, rect.bottom - radius),
          radius: Radius.circular(radius),
          clockwise: false,
        )
        ..lineTo(rect.right, notchY);
      // 填充用同一条路径闭合：缺口那一角自然被切掉，数字正好落在切角外，
      // 不会在数字底下多出一条底色边。
      canvas.drawPath(Path.from(path)..close(), fill);
      canvas.drawPath(path, line);
    } else {
      final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      canvas.drawRRect(rrect, fill);
      canvas.drawRRect(rrect, line);
    }

    // 气泡内两个点。
    final dot = Paint()
      ..color = color.withValues(alpha: .90)
      ..style = PaintingStyle.fill;
    final dotR = h * .066;
    final dotY = h * .60;
    canvas.drawCircle(Offset(w * .40, dotY), dotR, dot);
    canvas.drawCircle(Offset(w * .60, dotY), dotR, dot);
  }

  @override
  bool shouldRepaint(covariant _BubblePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.notched != notched;
}
