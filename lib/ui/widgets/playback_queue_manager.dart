import 'package:flutter/material.dart';

import '../../controllers/player_controller.dart';
import '../../models/music_models.dart';
import 'toast.dart';

Future<void> showPlaybackQueueManager(
  BuildContext context,
  PlayerController player,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _QueueManager(player: player),
);

class _Entry {
  _Entry(this.id, this.song);
  final int id;
  final Song song;
}

class _QueueManager extends StatefulWidget {
  const _QueueManager({required this.player});
  final PlayerController player;

  @override
  State<_QueueManager> createState() => _QueueManagerState();
}

class _QueueManagerState extends State<_QueueManager> {
  late List<Song> _baseline;
  late List<_Entry> _entries;
  List<Song>? _undo;
  final _selected = <int>{};
  bool _busy = false;
  bool _dirty = false;
  int _nextId = 0;

  String _key(Song song) {
    final value = song.hash.isNotEmpty
        ? 'hash:${song.hash}'
        : song.albumAudioId?.isNotEmpty == true
        ? 'audio:${song.albumAudioId}'
        : 'id:${song.id}';
    return '${song.source.name}:$value';
  }

  bool _current(Song song) =>
      widget.player.currentSong != null &&
      _key(song) == _key(widget.player.currentSong!);

  @override
  void initState() {
    super.initState();
    _reload();
    widget.player.addListener(_onPlayer);
  }

  @override
  void dispose() {
    widget.player.removeListener(_onPlayer);
    super.dispose();
  }

  void _reload() {
    _baseline = widget.player.queue;
    _entries = [for (final song in _baseline) _Entry(_nextId++, song)];
    _selected.clear();
    _dirty = false;
  }

  void _onPlayer() {
    if (mounted) setState(() {});
  }

  void _deduplicate() {
    final seen = <String>{};
    setState(() {
      _entries.removeWhere((entry) => !seen.add(_key(entry.song)));
      _selected.clear();
      _dirty = true;
    });
  }

  Future<void> _apply({bool undo = false}) async {
    if (_busy) return;
    if (!identical(_baseline, widget.player.queue)) {
      setState(_reload);
      _undo = null;
      Toast.show('播放队列已变化，已重新载入，请重新调整');
      return;
    }
    final songs = undo ? _undo : _entries.map((entry) => entry.song).toList();
    if (songs == null) return;
    final before = List<Song>.of(widget.player.queue);
    setState(() => _busy = true);
    try {
      await widget.player.updateQueue(songs);
      if (!mounted) return;
      setState(() {
        _reload();
        _undo = undo ? null : before;
      });
      Toast.show(undo ? '已撤销队列修改' : '队列已更新');
    } catch (_) {
      if (mounted) {
        // The controller publishes its queue before updating system metadata.
        setState(() {
          _reload();
          _undo = before;
        });
        Toast.show('队列已保存，系统媒体信息同步失败');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '管理队列 · ${_entries.length} 首',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: _busy || _undo == null
                        ? null
                        : () => _apply(undo: true),
                    child: const Text('撤销'),
                  ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _busy ? null : _deduplicate,
                    child: const Text('去重'),
                  ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _selected.clear();
                            _selected.addAll(
                              _entries
                                  .where((e) => !_current(e.song))
                                  .map((e) => e.id),
                            );
                          }),
                    child: const Text('选择其余歌曲'),
                  ),
                  TextButton(
                    onPressed: _busy || _selected.isEmpty
                        ? null
                        : () => setState(() {
                            _entries.removeWhere(
                              (e) =>
                                  _selected.contains(e.id) && !_current(e.song),
                            );
                            _selected.clear();
                            _dirty = true;
                          }),
                    child: Text('删除选中 (${_selected.length})'),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('拖动右侧手柄排序，当前歌曲保留播放。'),
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: _entries.length,
                onReorder: (oldIndex, newIndex) {
                  if (_busy) return;
                  setState(() {
                    if (newIndex > oldIndex) newIndex--;
                    _entries.insert(newIndex, _entries.removeAt(oldIndex));
                    _dirty = true;
                  });
                },
                itemBuilder: (context, index) {
                  final entry = _entries[index];
                  final active = _current(entry.song);
                  return ListTile(
                    key: ValueKey(entry.id),
                    leading: Checkbox(
                      value: _selected.contains(entry.id),
                      onChanged: _busy || active
                          ? null
                          : (value) => setState(() {
                              if (value == true) {
                                _selected.add(entry.id);
                              } else {
                                _selected.remove(entry.id);
                              }
                            }),
                    ),
                    title: Text(
                      entry.song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      active
                          ? '${entry.song.artist} · 当前歌曲'
                          : entry.song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: ReorderableDragStartListener(
                      index: index,
                      enabled: !_busy,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.drag_handle),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy || !_dirty ? null : () => _apply(),
                  child: Text(_busy ? '正在保存…' : '保存队列'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
