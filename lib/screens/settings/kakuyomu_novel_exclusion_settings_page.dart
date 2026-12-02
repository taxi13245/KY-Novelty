import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:novelty/app_services.dart';
import 'package:novelty/domain/kakuyomu_novel_exclusion_settings.dart';
import 'package:novelty/router/app_router.dart';

/// Settings page for excluding works from Kakuyomu rankings.
class KakuyomuNovelExclusionSettingsPage extends StatefulWidget {
  /// Creates the page.
  const KakuyomuNovelExclusionSettingsPage({super.key});

  @override
  State<KakuyomuNovelExclusionSettingsPage> createState() =>
      _KakuyomuNovelExclusionSettingsPageState();
}

class _KakuyomuNovelExclusionSettingsPageState
    extends State<KakuyomuNovelExclusionSettingsPage> {
  final _newSynopsisStringController = TextEditingController();
  final _newTagController = TextEditingController();
  final _maximumEpisodeCountController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isSynopsisCharacterEnabled = false;
  List<_SynopsisRuleDraft> _synopsisRules = <_SynopsisRuleDraft>[];
  bool _areTagsEnabled = false;
  bool _isMaximumEpisodeCountEnabled = false;
  List<String> _excludedTags = <String>[];
  bool _initialized = false;
  bool _isSaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;

    final settings = context.services.settings.kakuyomuNovelExclusionSettings;
    _isSynopsisCharacterEnabled = settings.isSynopsisCharacterEnabled;
    _synopsisRules = [
      for (final rule in settings.synopsisRules)
        _SynopsisRuleDraft(text: rule.text, minimumCount: rule.minimumCount),
    ];
    _areTagsEnabled = settings.areTagsEnabled;
    _excludedTags = List<String>.of(settings.excludedTags);
    _isMaximumEpisodeCountEnabled = settings.isMaximumEpisodeCountEnabled;
    _maximumEpisodeCountController.text = '${settings.maximumEpisodeCount}';
    _initialized = true;
  }

  @override
  void dispose() {
    _newSynopsisStringController.dispose();
    for (final rule in _synopsisRules) {
      rule.dispose();
    }
    _newTagController.dispose();
    _maximumEpisodeCountController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;

    if (_isSynopsisCharacterEnabled && _synopsisRules.isEmpty) {
      _showMessage('あらすじで数える文字列を1つ以上追加してください');
      return;
    }
    if (_areTagsEnabled && _excludedTags.isEmpty) {
      _showMessage('除外するタグを1つ以上追加してください');
      return;
    }

    setState(() => _isSaving = true);
    try {
      await context.services.settings.setKakuyomuNovelExclusionSettings(
        KakuyomuNovelExclusionSettings(
          isSynopsisCharacterEnabled: _isSynopsisCharacterEnabled,
          synopsisRules: [
            for (final rule in _synopsisRules) rule.toSetting(),
          ],
          areTagsEnabled: _areTagsEnabled,
          excludedTags: _excludedTags,
          isMaximumEpisodeCountEnabled: _isMaximumEpisodeCountEnabled,
          maximumEpisodeCount: int.parse(
            _maximumEpisodeCountController.text,
          ),
        ),
      );
      if (mounted) _showMessage('作品の除外設定を保存しました');
    } on Object catch (error, stackTrace) {
      debugPrint(
        'Failed to save Kakuyomu exclusion settings: '
        '$error\n$stackTrace',
      );
      if (mounted) {
        _showMessage('作品の除外設定を保存できませんでした');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _addSynopsisString(String input) {
    final text = input.trim();
    if (text.isEmpty) return;
    setState(() {
      if (!_synopsisRules.any((rule) => rule.text == text)) {
        _synopsisRules = [
          ..._synopsisRules,
          _SynopsisRuleDraft(text: text, minimumCount: 1),
        ];
      }
      _newSynopsisStringController.clear();
    });
  }

  void _removeSynopsisRule(_SynopsisRuleDraft rule) {
    setState(() {
      _synopsisRules.remove(rule);
      rule.dispose();
    });
  }

  void _addTag(String input) {
    final tag = input.trim();
    if (tag.isEmpty) return;
    setState(() {
      if (!_excludedTags.contains(tag)) {
        _excludedTags = [..._excludedTags, tag];
      }
      _newTagController.clear();
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildSynopsisRule(_SynopsisRuleDraft rule) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          border: Border.all(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.text_fields_rounded,
                  size: 20,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    rule.text,
                    style: theme.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: '文字列を削除',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close),
                  onPressed: () => _removeSynopsisRule(rule),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 28, right: 8),
              child: Row(
                children: [
                  Text('回数が', style: theme.textTheme.bodyMedium),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 76,
                    child: TextFormField(
                      key: Key(
                        'kakuyomu_exclusion_synopsis_rule_count_${rule.text}',
                      ),
                      controller: rule.minimumCountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      validator: _positiveIntegerValidator,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('回以上で除外', style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettings() {
    return Form(
      key: _formKey,
      child: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text('設定した条件はカクヨムのランキングにのみ適用されます。'),
          ),
          _sectionTitle(context, 'あらすじの文字数'),
          SwitchListTile(
            title: const Text('指定文字列の回数で除外'),
            subtitle: const Text('各文字列に指定した回数以上含まれる作品'),
            value: _isSynopsisCharacterEnabled,
            onChanged: (value) =>
                setState(() => _isSynopsisCharacterEnabled = value),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('kakuyomu_exclusion_new_synopsis_string'),
              controller: _newSynopsisStringController,
              textInputAction: TextInputAction.done,
              onSubmitted: _addSynopsisString,
              decoration: InputDecoration(
                labelText: '数える文字列',
                hintText: '文字列を入力して追加',
                helperText: '重ならない出現回数を数えます',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: '文字列を追加',
                  icon: const Icon(Icons.add),
                  onPressed: () =>
                      _addSynopsisString(_newSynopsisStringController.text),
                ),
              ),
            ),
          ),
          if (_synopsisRules.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                children: [
                  for (final rule in _synopsisRules) _buildSynopsisRule(rule),
                ],
              ),
            ),
          _sectionTitle(context, 'タグ'),
          SwitchListTile(
            title: const Text('指定タグを含む作品を除外'),
            subtitle: const Text('指定タグのいずれかに部分一致した作品（大文字・小文字を区別）'),
            value: _areTagsEnabled,
            onChanged: (value) => setState(() => _areTagsEnabled = value),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const Key('kakuyomu_exclusion_new_tag'),
              controller: _newTagController,
              textInputAction: TextInputAction.done,
              onSubmitted: _addTag,
              decoration: InputDecoration(
                labelText: '除外するタグ',
                hintText: 'タグを入力して追加',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: 'タグを追加',
                  icon: const Icon(Icons.add),
                  onPressed: () => _addTag(_newTagController.text),
                ),
              ),
            ),
          ),
          if (_excludedTags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final tag in _excludedTags)
                    InputChip(
                      label: Text(tag),
                      onDeleted: () =>
                          setState(() => _excludedTags.remove(tag)),
                    ),
                ],
              ),
            ),
          _sectionTitle(context, '話数'),
          SwitchListTile(
            title: const Text('話数が指定数以下の作品を除外'),
            value: _isMaximumEpisodeCountEnabled,
            onChanged: (value) =>
                setState(() => _isMaximumEpisodeCountEnabled = value),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: TextFormField(
              key: const Key('kakuyomu_exclusion_episode_count'),
              controller: _maximumEpisodeCountController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: '除外する話数（以下）',
              ),
              validator: _positiveIntegerValidator,
            ),
          ),
        ],
      ),
    );
  }

  String? _positiveIntegerValidator(String? value) {
    final number = int.tryParse(value ?? '');
    if (number == null || number < 1) return '1以上の整数を入力してください';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final state = context.services.settings.state;

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: appRouter.pop),
        title: const Text('作品の除外設定'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('保存'),
          ),
        ],
      ),
      body: state.when(
        data: (_) => _buildSettings(),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('Error: $error')),
      ),
    );
  }
}

class _SynopsisRuleDraft {
  _SynopsisRuleDraft({required this.text, required int minimumCount})
    : minimumCountController = TextEditingController(
        text: '$minimumCount',
      );

  final String text;
  final TextEditingController minimumCountController;

  SynopsisStringExclusionRule toSetting() => SynopsisStringExclusionRule(
    text: text,
    minimumCount: int.parse(minimumCountController.text),
  );

  void dispose() => minimumCountController.dispose();
}
