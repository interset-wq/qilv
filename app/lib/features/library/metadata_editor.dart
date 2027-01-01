import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/local_metadata.dart';
import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../shared/cover_art.dart';

/// Result of editing a local track's library-side metadata and optional cover.
class TrackMetadataEdit {
  const TrackMetadataEdit({
    required this.title,
    required this.artist,
    required this.album,
    this.coverUrl = '',
    this.coverSource = '',
  });

  final String title;
  final String artist;
  final String album;
  final String coverUrl;
  final String coverSource;
}

Future<TrackMetadataEdit?> showTrackMetadataEditor(
  BuildContext context,
  LocalTrack track,
) {
  return showDialog<TrackMetadataEdit>(
    context: context,
    builder: (_) => _MetadataEditorDialog(track: track),
  );
}

class _MetadataEditorDialog extends StatefulWidget {
  const _MetadataEditorDialog({required this.track});

  final LocalTrack track;

  @override
  State<_MetadataEditorDialog> createState() => _MetadataEditorDialogState();
}

class _MetadataEditorDialogState extends State<_MetadataEditorDialog> {
  late final TextEditingController _title;
  late final TextEditingController _artist;
  late final TextEditingController _album;
  String? _error;
  String? _matchError;
  bool _searching = false;
  int _searchGeneration = 0;
  List<RemoteTrack> _matches = const [];
  String _selectedKey = '';
  String _coverUrl = '';
  String _coverSource = '';

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.track.title);
    _artist = TextEditingController(text: widget.track.artist);
    _album = TextEditingController(text: widget.track.album);
    _title.addListener(_onFieldChanged);
    _artist.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _title.removeListener(_onFieldChanged);
    _artist.removeListener(_onFieldChanged);
    _title.dispose();
    _artist.dispose();
    _album.dispose();
    super.dispose();
  }

  String _keyFor(RemoteTrack track) => '${track.source}:${track.id}';

  String get _filenameStem => metadataFilenameStem(widget.track.filename);

  List<FilenameMetadataCandidate> get _filenameCandidates =>
      filenameMetadataCandidates(widget.track.filename);

  void _applyFilenameCandidate(FilenameMetadataCandidate candidate) {
    _title.text = candidate.title;
    _artist.text = candidate.artist;
    _error = null;
    setState(() => _selectedKey = '');
  }

  void _applyFilenameTitle() {
    _title.text = _filenameStem;
    _error = null;
    setState(() => _selectedKey = '');
  }

  void _swapTitleArtist() {
    final title = _title.text;
    _title.text = _artist.text;
    _artist.text = title;
    _error = null;
    setState(() => _selectedKey = '');
  }

  Future<void> _searchOnline() async {
    final query = metadataSearchQuery(title: _title.text, artist: _artist.text);
    if (query.isEmpty) {
      setState(() => _matchError = '请先填写曲目名称或歌手');
      return;
    }
    final online = context.read<OnlineController>();
    if (!online.online.enabled) {
      setState(() => _matchError = '请先在「设置 → 音源与账号」中开启在线功能');
      return;
    }
    final sources = online.activeSources
        .where(
          (source) =>
              source.search &&
              (source.capabilities?.metadata ?? false) &&
              !(source.capabilities?.previewOnly ?? false),
        )
        .toList();
    if (sources.isEmpty) {
      setState(() => _matchError = '当前没有支持元数据搜索的在线音源');
      return;
    }
    final generation = ++_searchGeneration;
    final failures = <String>[];
    setState(() {
      _searching = true;
      _matchError = null;
      _matches = const [];
      _selectedKey = '';
    });
    final groups = await Future.wait([
      for (final source in sources)
        () async {
          try {
            final tracks = await online.searchTracksOnSource(source.id, query);
            return tracks.take(8).toList();
          } on ApiException catch (exception) {
            failures.add('${source.name}：${exception.friendlyMessage}');
            return const <RemoteTrack>[];
          } catch (exception) {
            failures.add('${source.name}：$exception');
            return const <RemoteTrack>[];
          }
        }(),
    ]);
    if (!mounted || generation != _searchGeneration) return;
    final seen = <String>{};
    final matches = <RemoteTrack>[];
    for (final group in groups) {
      for (final track in group) {
        if (track.name.trim().isEmpty) continue;
        if (seen.add(_keyFor(track))) matches.add(track);
      }
    }
    setState(() {
      _searching = false;
      _matches = matches;
      _matchError = matches.isEmpty
          ? (failures.isEmpty
                ? '没有找到匹配的在线曲目，请调整曲名或歌手后重试'
                : '在线匹配失败：${failures.first}')
          : (failures.isEmpty ? null : '部分来源未返回结果：${failures.first}');
    });
  }

  void _selectCandidate(RemoteTrack candidate) {
    _title.text = candidate.name;
    _artist.text = candidate.artist;
    _album.text = candidate.album;
    final cover = candidate.cover.trim();
    setState(() {
      _selectedKey = _keyFor(candidate);
      _coverUrl = cover;
      _coverSource = cover.isEmpty ? '' : candidate.source;
      _matchError = null;
    });
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = '曲目名称不能为空');
      return;
    }
    Navigator.of(context).pop(
      TrackMetadataEdit(
        title: title,
        artist: _artist.text.trim(),
        album: _album.text.trim(),
        coverUrl: _coverUrl.trim(),
        coverSource: _coverSource.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final online = context.watch<OnlineController>();
    final previewCover = _coverUrl.isNotEmpty ? _coverUrl : widget.track.cover;
    final previewSource = _coverUrl.isNotEmpty ? _coverSource : '';
    final filename = widget.track.filename;
    final filenameStem = _filenameStem;
    final filenameCandidates = _filenameCandidates;
    final canSwap =
        _title.text.trim().isNotEmpty && _artist.text.trim().isNotEmpty;
    return AlertDialog(
      title: const Text('校准歌曲信息'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  QilvCoverArt(
                    seed: widget.track.path,
                    size: 64,
                    radius: 16,
                    coverUrl: previewCover,
                    source: previewSource,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '封面预览',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _coverUrl.isNotEmpty
                              ? '已选择在线封面，保存后缓存到本地曲库。'
                              : widget.track.cover.trim().isNotEmpty
                              ? '当前封面来自音频内嵌图片或本地缓存。'
                              : '暂无封面，可在下方匹配在线曲目后补全。',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (filename.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: .38,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.description_outlined,
                            size: 16,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '从文件名校准',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        filename,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final candidate in filenameCandidates)
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _applyFilenameCandidate(candidate),
                              icon: Icon(
                                candidate.artistFirst
                                    ? Icons.person_outline_rounded
                                    : Icons.music_note_outlined,
                                size: 16,
                              ),
                              label: Text(
                                candidate.artistFirst ? '歌手 - 歌曲' : '歌曲 - 歌手',
                              ),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                            ),
                          if (filenameCandidates.isEmpty &&
                              filenameStem.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: _applyFilenameTitle,
                              icon: const Icon(
                                Icons.music_note_outlined,
                                size: 16,
                              ),
                              label: const Text('使用文件名作歌名'),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                              ),
                            ),
                          TextButton.icon(
                            onPressed: canSwap ? _swapTitleArtist : null,
                            icon: const Icon(
                              Icons.swap_horiz_rounded,
                              size: 16,
                            ),
                            label: const Text('交换歌手与歌名'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _title,
                decoration: InputDecoration(
                  labelText: '曲目名称',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _artist,
                decoration: const InputDecoration(labelText: '歌手'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _album,
                decoration: const InputDecoration(labelText: '专辑'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _searching ? null : _searchOnline,
                    icon: _searching
                        ? const SizedBox.square(
                            dimension: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.travel_explore_rounded, size: 18),
                    label: Text(_matches.isEmpty ? '在线匹配信息与封面' : '重新匹配'),
                  ),
                  if (_searching) ...[
                    const SizedBox(width: 10),
                    Text(
                      '正在搜索多个音源…',
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                    ),
                  ],
                ],
              ),
              if (_matchError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _matchError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              if (_matches.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  '选择匹配结果（填入曲目信息与封面，可再手动修改）',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 236),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _matches.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final candidate = _matches[index];
                      final selected = _selectedKey == _keyFor(candidate);
                      final sourceName =
                          online.sourceById(candidate.source)?.name ??
                          candidate.source;
                      final subtitle = [
                        candidate.artist,
                        candidate.album,
                        sourceName,
                      ].where((value) => value.trim().isNotEmpty).join(' · ');
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _selectCandidate(candidate),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: selected
                                ? theme.colorScheme.primaryContainer.withValues(
                                    alpha: .65,
                                  )
                                : theme.colorScheme.surfaceContainerHighest
                                      .withValues(alpha: .4),
                            border: selected
                                ? Border.all(color: theme.colorScheme.primary)
                                : null,
                          ),
                          child: Row(
                            children: [
                              QilvCoverArt(
                                seed: candidate.id,
                                size: 44,
                                radius: 12,
                                coverUrl: candidate.cover,
                                source: candidate.source,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      candidate.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    if (subtitle.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        subtitle,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(fontSize: 11.5),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (selected) ...[
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 19,
                                  color: theme.colorScheme.primary,
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                '只修改栖律曲库里的显示信息和缓存封面，不会改写原始音频文件；重新扫描会重新读取音频内嵌标签和封面。',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _save, child: const Text('保存')),
      ],
    );
  }
}
