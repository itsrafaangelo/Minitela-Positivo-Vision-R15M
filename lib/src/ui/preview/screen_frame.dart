import 'package:material_ui/material_ui.dart';

import 'screen_theme.dart';

class ScreenFrame extends StatelessWidget {
  const ScreenFrame({
    super.key,
    required this.title,
    required this.clock,
    required this.child,
  });

  final String title;
  final String clock;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ScreenTheme.size,
      height: ScreenTheme.size,
      child: ColoredBox(
        color: ScreenTheme.paper,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              width: ScreenTheme.size,
              height: 32,
              child: ColoredBox(
                color: ScreenTheme.header,
                child: Stack(
                  children: [
                    const Positioned(
                      left: 0,
                      top: 0,
                      width: 4,
                      height: 32,
                      child: ColoredBox(color: ScreenTheme.accent),
                    ),
                    Positioned(
                      left: 12,
                      top: 6,
                      child: Text(title, style: ScreenTheme.titleStyle),
                    ),
                    Positioned(
                      right: 8,
                      top: 7,
                      width: 124,
                      child: Text(
                        clock,
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ScreenTheme.clockStyle,
                      ),
                    ),
                    const Positioned(
                      left: 8,
                      right: 8,
                      bottom: 0,
                      child: Divider(
                        height: 1,
                        thickness: 1,
                        color: ScreenTheme.line,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class ScreenRule extends StatelessWidget {
  const ScreenRule({super.key, required this.top});

  final double top;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 12,
      top: top,
      width: 216,
      child: const Divider(
        height: 1,
        thickness: 1,
        color: ScreenTheme.line,
      ),
    );
  }
}

class ScreenIcon extends StatelessWidget {
  const ScreenIcon({
    super.key,
    required this.asset,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final String asset;
  final double left;
  final double top;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Image.asset(asset, fit: BoxFit.contain),
    );
  }
}

class ScreenText extends StatelessWidget {
  const ScreenText({
    super.key,
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.style = ScreenTheme.bodyStyle,
    this.align = TextAlign.left,
    this.maxLines = 1,
  });

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;
  final TextStyle style;
  final TextAlign align;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textAlign: align,
        style: style,
      ),
    );
  }
}
