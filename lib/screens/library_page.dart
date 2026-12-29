import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/app_services.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/domain/library_filter_state.dart';
import 'package:novelty/models/novel_info_extension.dart';
import 'package:novelty/models/novel_search_query.dart';
import 'package:novelty/repositories/novel_repository.dart';
import 'package:novelty/router/app_router.dart';
import 'package:novelty/router/destinations.dart';
import 'package:novelty/sites/novel_site_registry.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/widgets/app_bar_source_dropdown.dart';
import 'package:novelty/widgets/novel_list_tile.dart';
import 'package:novelty/widgets/ranking_filter_sheet.dart';
import 'package:novelty/widgets/remove_from_library_dialog.dart';
import 'package:novelty/widgets/search_modal.dart';
import 'package:tiny_state/tiny_state.dart';

/// "ライブラリ"ページのウィジェット。
class LibraryPage extends StatefulWidget {
  /// コンストラクタ。
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _filter = LibraryFilterController();
  Stream<List<LibraryNovelEntry>>? _novels;
  bool _isRefreshing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _novels ??= watchLibraryNovels(context.services.db);
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  bool _matches(Novel novel, LibraryFilterState filter) {
    if (filter.source != null && novel.source != filter.source) return false;
    if (filter.showOnlyOngoing && novel.end != 1) return false;
    if (filter.selectedGenreId != null &&
        novel.genreId != filter.selectedGenreId) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _filter,
      builder: (context, _) => _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final repository = context.services.repository;
    final filter = _filter.state;

    void showFilterSheet() {
      // ジャンル一覧は選択中のサイトのマスタデータを使用する
      final genres =
          defaultNovelSiteRegistry[filter.source ?? NovelSource.narou]!.genres;
      unawaited(
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (context) => RankingFilterSheet(
            genres: genres,
            preferences: context.services.prefs,
            initialShowOnlyOngoing: filter.showOnlyOngoing,
            initialSelectedGenreId: filter.selectedGenreId,
            onApply:
                ({
                  required showOnlyOngoing,
                  required selectedGenreId,
                  required includedTags,
                  required excludedTags,
                }) {
                  _filter
                    ..setShowOnlyOngoing(value: showOnlyOngoing)
                    ..setSelectedGenreId(selectedGenreId);
                },
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('ライブラリ'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              unawaited(
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (context) => SearchModal(
                    initialQuery: const NovelSearchQuery(),
                    onSearch: (query) {
                      Navigator.pop(context);
                      appRouter.push(SearchDest(query: query));
                    },
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: showFilterSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                AppBarSourceDropdown(
                  sources: NovelSource.values,
                  selected: filter.source,
                  allLabel: 'すべて',
                  onChanged: _filter.setSource,
                ),
                Tooltip(
                  message: '更新を一括確認',
                  child: TextButton.icon(
                    onPressed: _isRefreshing
                        ? null
                        : () => _refreshLibrary(context),
                    icon: _isRefreshing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    label: const Text('更新を一括確認'),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamLoader<List<LibraryNovelEntry>>(
              stream: _novels!,
              builder: (context, state) => state.when(
                data: (novels) {
                  final all = novels;
                  // Materialise the filtered results to avoid quadratic
                  // predicate work across visible rows.
                  final filtered = all
                      .where((entry) => _matches(entry.novel, filter))
                      .toList();
                  if (filtered.isEmpty) {
                    return Center(
                      child: Text(
                        all.isEmpty ? 'ライブラリに小説がありません' : '条件に一致する小説がありません',
                      ),
                    );
                  }
                  return ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final entry = filtered[index];
                      final novel = entry.novel;
                      final totalEpisodes = novel.generalAllNo;
                      final unreadEpisodes = totalEpisodes == null
                          ? null
                          : (totalEpisodes - (entry.lastReadEpisode ?? 0))
                                .clamp(0, totalEpisodes);
                      final titlePrefix =
                          totalEpisodes != null &&
                              unreadEpisodes != null &&
                              totalEpisodes > 0 &&
                              unreadEpisodes > 0
                          ? '【$unreadEpisodes】'
                          : '';

                      return NovelListTile(
                        item: novel.toModel(),
                        titlePrefix: titlePrefix,
                        onRead: () {
                          final workId = novel.workId;
                          final isShortStory =
                              novel.novelType == 2 || novel.generalAllNo == 1;
                          final targetEpisode = isShortStory
                              ? 1
                              : (entry.lastReadEpisode ?? 1);
                          appRouter.pushOverlay(
                            NovelEpisodeDest(
                              source: novel.source,
                              workId: workId,
                              episode: targetEpisode,
                            ),
                          );
                        },
                        onLongPress: () =>
                            _removeFromLibrary(context, repository, novel),
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, stackTrace) => Center(child: Text('Error: $err')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refreshLibrary(BuildContext context) async {
    final services = context.services;
    final messenger = ScaffoldMessenger.of(context);
    if (services.settings.isOfflineMode) {
      messenger.showSnackBar(
        const SnackBar(content: Text('オフラインモードでは更新を確認できません')),
      );
      return;
    }

    setState(() => _isRefreshing = true);
    try {
      final novels = await services.db.getLibraryNovels();
      var successCount = 0;
      var newEpisodeCount = 0;
      final failures = <String>[];
      for (final novel in novels) {
        try {
          await services.repository.refreshNovelInfo(
            novel.source,
            novel.workId,
          );
          successCount++;
          final refreshedNovel = await services.db.getNovel(
            novel.source,
            novel.workId,
          );
          final previousEpisodeCount = novel.generalAllNo;
          final refreshedEpisodeCount = refreshedNovel?.generalAllNo;
          if (previousEpisodeCount != null && refreshedEpisodeCount != null) {
            final addedEpisodes = refreshedEpisodeCount - previousEpisodeCount;
            if (addedEpisodes > 0) newEpisodeCount += addedEpisodes;
          }
        } on Object catch (error) {
          failures.add('${novel.title ?? novel.workId}: $error');
        }
      }

      if (!mounted) return;
      final message = failures.isEmpty
          ? '更新を確認しました（$successCount作品、うち最新$newEpisodeCount話）'
          : [
              '更新確認: 成功 $successCount作品、失敗 ${failures.length}作品、',
              'うち最新$newEpisodeCount話\n',
              failures.first,
            ].join();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } on Object catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('更新を一括確認できませんでした: $error')),
      );
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _removeFromLibrary(
    BuildContext context,
    NovelRepository repository,
    Novel novel,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final action = await showRemoveFromLibraryDialog(
      context,
      novelTitle: novel.title ?? 'タイトルなし',
    );
    if (action == null || action == RemoveFromLibraryAction.cancel) {
      return;
    }

    try {
      await repository.removeFromLibrary(
        novel.source,
        novel.workId,
        deleteDownloads: action == RemoveFromLibraryAction.deleteDownloads,
      );

      if (!messenger.mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('ライブラリから削除しました')),
      );
    } on Object catch (e) {
      if (!messenger.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('ライブラリから削除できませんでした: $e')),
      );
    }
  }
}
