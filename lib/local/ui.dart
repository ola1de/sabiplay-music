import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'store.dart';

ThemeData sabiTheme(Brightness b, Color accent, double fontScale) {
  final scheme = ColorScheme.fromSeed(
      seedColor: accent, brightness: b, surface: b == Brightness.dark
          ? const Color(0xFF0E0E11)
          : const Color(0xFFF7F5F2));
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Roboto',
    fontFamilyFallback: const ['Segoe UI', 'Helvetica Neue', 'sans-serif'],
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkSparkle.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(fontSizeFactor: fontScale),
    appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: TextStyle(
            color: scheme.onSurface, fontSize: 20, fontWeight: FontWeight.w800)),
    cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        side: BorderSide.none,
        backgroundColor: scheme.surfaceContainerHigh),
    listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2)),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surface,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
  );
}

final _artCache = <String, Uint8List?>{};

class Artwork extends StatelessWidget {
  final Track track;
  final AppStore store;
  final double size;
  final double radius;
  const Artwork(this.track, this.store,
      {super.key, this.size = 52, this.radius = 12});
  @override
  Widget build(BuildContext context) {
    final key = '${track.albumId}|${track.id}';
    Widget placeholder() {
      final seed = track.album.hashCode;
      final hue = (seed % 360).abs().toDouble();
      return Container(
        width: size, height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(colors: [
            HSLColor.fromAHSL(1, hue, .45, .32).toColor(),
            HSLColor.fromAHSL(1, (hue + 40) % 360, .5, .18).toColor(),
          ]),
        ),
        child: Icon(Icons.music_note_rounded,
            color: Colors.white70, size: size * .45),
      );
    }

    if (_artCache.containsKey(key)) {
      final bytes = _artCache[key];
      if (bytes == null) return placeholder();
      return ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: Image.memory(bytes,
              width: size, height: size, fit: BoxFit.cover,
              cacheWidth: (size * 3).round()));
    }
    return FutureBuilder<Uint8List?>(
      future: store.artwork(track).then((b) {
        _artCache[key] = b;
        while (_artCache.length > 300) {
          _artCache.remove(_artCache.keys.first);
        }
        return b;
      }),
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes == null) return placeholder();
        return ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Image.memory(bytes,
                width: size, height: size, fit: BoxFit.cover,
                cacheWidth: (size * 3).round()));
      },
    );
  }
}

void clearArtCache() => _artCache.clear();

class SectionTitle extends StatelessWidget {
  final String title;
  final VoidCallback? onMore;
  const SectionTitle(this.title, {super.key, this.onMore});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 8, 8),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w800))),
          if (onMore != null)
            TextButton(onPressed: onMore, child: const Text('See all')),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, body;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState(this.icon, this.title, this.body,
      {super.key, this.actionLabel, this.onAction});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(body,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]),
        ),
      );
}

void toast(BuildContext context, String msg, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), action: action));
}

/// Exact credit + animated coffee + tap-to-copy coins.
class CreditStrip extends StatefulWidget {
  const CreditStrip({super.key});
  @override
  State<CreditStrip> createState() => _CreditStripState();
}

class _CreditStripState extends State<CreditStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 2))
        ..repeat();
  static const coins = [
    ('BTC', '₿', 'bc1qylg5s8eta989ltn6ggyvrqfk0ptjztv3h5q3ty', Color(0xFFF7931A)),
    ('ETH', 'Ξ', '0x158Fe4B4e1d0F456586fcFE4D2F1a7e64aF50185', Color(0xFF627EEA)),
    ('BNB', '◆', '0x158Fe4B4e1d0F456586fcFE4D2F1a7e64aF50185', Color(0xFFF0B90B)),
  ];
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          AnimatedBuilder(
              animation: _c,
              builder: (context, _) => CustomPaint(
                  size: const Size(72, 56), painter: _CoffeePainter(_c.value))),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => launchUrl(Uri.parse('https://github.com/ola1de'),
                mode: LaunchMode.externalApplication),
            child: const Text(
                'Built by Omotoso Omotayo Olawande — github.com/ola1de',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 4),
          Text('Free forever • No ads • Buy the builder a coffee:',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < coins.length; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              AnimatedBuilder(
                animation: _c,
                builder: (context, child) => Transform.translate(
                    offset: Offset(0, math.sin((_c.value + i / 3) * math.pi * 2) * 3),
                    child: child),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: coins[i].$3));
                    if (context.mounted) {
                      toast(context, '${coins[i].$1} address copied');
                    }
                  },
                  child: Column(children: [
                    CircleAvatar(
                        radius: 22,
                        backgroundColor: coins[i].$4,
                        child: Text(coins[i].$2,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 18))),
                    const SizedBox(height: 4),
                    Text(coins[i].$1,
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ],
          ]),
        ]),
      ),
    );
  }
}

class _CoffeePainter extends CustomPainter {
  final double t;
  _CoffeePainter(this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final cup = Paint()..color = const Color(0xFFFF5A3C);
    final dark = Paint()..color = const Color(0xFF3E2723);
    final steam = Paint()
      ..color = Colors.grey.withValues(alpha: .65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final x = 22.0 + i * 14;
      final phase = (t + i / 3) % 1;
      final path = Path()
        ..moveTo(x, 22 - phase * 8)
        ..quadraticBezierTo(x + 5, 14 - phase * 8, x, 6 - phase * 4);
      canvas.drawPath(path, steam);
    }
    final body = RRect.fromRectAndRadius(
        Rect.fromLTWH(14, 24, 44, 28), const Radius.circular(6));
    canvas.drawRRect(body, cup);
    canvas.drawRect(const Rect.fromLTWH(14, 24, 44, 6), dark);
    final handle = Paint()
      ..color = const Color(0xFFFF5A3C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    canvas.drawArc(const Rect.fromLTWH(52, 30, 18, 16), -1.2, 2.4, false, handle);
  }

  @override
  bool shouldRepaint(_CoffeePainter old) => old.t != t;
}
