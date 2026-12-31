import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

const _sourceLogoKeys = <String, String>{
  'netease': 'netease',
  '网易云音乐': 'netease',
  '网易云': 'netease',
  'qq': 'qq',
  'qq音乐': 'qq',
  'kugou': 'kugou',
  '酷狗音乐': 'kugou',
  '酷狗': 'kugou',
  'kuwo': 'kuwo',
  '酷我音乐': 'kuwo',
  '酷我': 'kuwo',
  'migu': 'migu',
  '咪咕音乐': 'migu',
  '咪咕': 'migu',
  'qianqian': 'qianqian',
  '千千音乐': 'qianqian',
  '千千': 'qianqian',
  'jamendo': 'jamendo',
  'fivesing': 'fivesing',
  '5sing': 'fivesing',
  'bilibili': 'bilibili',
  '哔哩哔哩': 'bilibili',
  'b站': 'bilibili',
  'apple': 'apple',
  'applemusic': 'apple',
  'spotify': 'spotify',
  'soda': 'soda',
  '汽水音乐': 'soda',
  'joox': 'joox',
  'youtube': 'youtubemusic',
  'youtubemusic': 'youtubemusic',
  'yunting': 'yunting',
  'mhub': 'mhub',
  'local': 'local',
  '本地': 'local',
};

const _qilvMarkAsset = 'assets/brand/qilv-mark.svg';

String _normalizeSourceKey(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');

/// Resolves a bundled provider logo asset from a source id or display name.
String? sourceLogoAsset(String sourceOrLabel) {
  final trimmed = sourceOrLabel.trim();
  if (trimmed.isEmpty) return null;
  final key =
      _sourceLogoKeys[_normalizeSourceKey(trimmed)] ??
      _sourceLogoKeys[trimmed.toLowerCase()];
  if (key == null) return null;
  if (key == 'local') return _qilvMarkAsset;
  return 'assets/icons/sources/$key.svg';
}

/// Provider logo that can be tinted to match its surrounding badge or pill.
class QilvSourceLogo extends StatelessWidget {
  const QilvSourceLogo({
    super.key,
    required this.source,
    this.size = 18,
    this.color,
    this.fallback,
  });

  final String source;
  final double size;
  final Color? color;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final effectiveColor =
        color ?? IconTheme.of(context).color ?? theme.colorScheme.primary;
    final asset = sourceLogoAsset(source);
    if (asset == null) {
      return SizedBox.square(
        dimension: size,
        child: Center(
          child:
              fallback ??
              Icon(Icons.music_note_rounded, size: size, color: effectiveColor),
        ),
      );
    }
    if (asset == _qilvMarkAsset) {
      return SvgPicture.asset(
        asset,
        width: size,
        height: size,
        semanticsLabel: source,
      );
    }
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(effectiveColor, BlendMode.srcIn),
      semanticsLabel: source,
    );
  }
}
