import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:novelty/app_services.dart';
import 'package:novelty/router/app_router.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';

/// Settings page for managing blocked authors.
class BlockedUsersSettingsPage extends StatelessWidget {
  /// Creates the page.
  const BlockedUsersSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.services.settings;

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: appRouter.pop),
          title: const Text('ブロックするユーザー'),
          actions: [
            IconButton(
              tooltip: 'ユーザーを追加',
              icon: const Icon(Icons.person_add_alt_1),
              onPressed: () => _addBlockedUser(context),
            ),
          ],
        ),
        body: _buildBody(context),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _addBlockedUser(context),
          tooltip: 'ユーザーを追加',
          child: const Icon(Icons.add),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final settings = context.services.settings;
    final users =
        <_BlockedUser>[
          for (final userId in settings.blockedUserIds)
            _BlockedUser(source: NovelSource.narou, value: '$userId'),
          for (final writer in settings.blockedWriterNames)
            _BlockedUser(source: NovelSource.kakuyomu, value: writer),
        ]..sort((a, b) {
          final sourceOrder = a.source.index.compareTo(b.source.index);
          return sourceOrder != 0 ? sourceOrder : a.value.compareTo(b.value);
        });

    if (users.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.block, size: 48, color: Colors.grey),
              SizedBox(height: 12),
              Text('ブロック中のユーザーはいません'),
              SizedBox(height: 4),
              Text('＋からユーザーIDまたは作者名を追加できます'),
            ],
          ),
        ),
      );
    }

    return ListView(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'ブロックした作者の作品は、ホームと検索結果に表示されません。',
          ),
        ),
        for (final user in users)
          ListTile(
            leading: Icon(
              user.source == NovelSource.narou
                  ? Icons.tag
                  : Icons.person_outline,
            ),
            title: Text(user.value),
            subtitle: Text(
              user.source == NovelSource.narou ? '小説家になろう' : 'カクヨム',
            ),
            trailing: IconButton(
              tooltip: 'ブロックを解除',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () => _removeBlockedUser(context, user),
            ),
          ),
      ],
    );
  }

  Future<void> _addBlockedUser(BuildContext context) async {
    final user = await showDialog<(NovelSource, String)>(
      context: context,
      builder: (_) => const _AddBlockedUserDialog(),
    );
    if (user == null || !context.mounted) return;

    final settings = context.services.settings;
    try {
      switch (user.$1) {
        case NovelSource.narou:
          final userId = int.parse(user.$2);
          if (settings.blockedUserIds.contains(userId)) {
            _showMessage(context, 'このユーザーはすでにブロックされています');
            return;
          }
          await settings.setUserBlocked(userId: userId, isBlocked: true);
        case NovelSource.kakuyomu:
          final exists = settings.blockedWriterNames.any(
            (name) => normalizeAuthorName(name) == normalizeAuthorName(user.$2),
          );
          if (exists) {
            _showMessage(context, 'この作者はすでにブロックされています');
            return;
          }
          await settings.setWriterBlocked(writer: user.$2, isBlocked: true);
      }
      if (context.mounted) _showMessage(context, 'ユーザーをブロックしました');
    } on Object catch (error) {
      if (context.mounted) {
        _showMessage(context, 'ユーザーをブロックできませんでした: $error');
      }
    }
  }

  Future<void> _removeBlockedUser(
    BuildContext context,
    _BlockedUser user,
  ) async {
    final settings = context.services.settings;
    try {
      switch (user.source) {
        case NovelSource.narou:
          await settings.setUserBlocked(
            userId: int.parse(user.value),
            isBlocked: false,
          );
        case NovelSource.kakuyomu:
          await settings.setWriterBlocked(writer: user.value, isBlocked: false);
      }
      if (context.mounted) _showMessage(context, 'ブロックを解除しました');
    } on Object catch (error) {
      if (context.mounted) {
        _showMessage(context, 'ブロックを解除できませんでした: $error');
      }
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _BlockedUser {
  const _BlockedUser({required this.source, required this.value});

  final NovelSource source;
  final String value;
}

class _AddBlockedUserDialog extends StatefulWidget {
  const _AddBlockedUserDialog();

  @override
  State<_AddBlockedUserDialog> createState() => _AddBlockedUserDialogState();
}

class _AddBlockedUserDialogState extends State<_AddBlockedUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _valueController = TextEditingController();
  NovelSource _source = NovelSource.narou;

  @override
  void dispose() {
    _valueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNarou = _source == NovelSource.narou;

    return AlertDialog(
      title: const Text('ユーザーを追加'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<NovelSource>(
              key: const Key('blocked_user_source'),
              initialValue: _source,
              decoration: const InputDecoration(labelText: 'サイト'),
              items: [
                for (final source in NovelSource.values)
                  DropdownMenuItem(
                    value: source,
                    child: Text(source.label),
                  ),
              ],
              onChanged: (source) {
                if (source != null) {
                  setState(() {
                    _source = source;
                    _valueController.clear();
                  });
                }
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('blocked_user_value'),
              controller: _valueController,
              autofocus: true,
              keyboardType: isNarou ? TextInputType.number : TextInputType.text,
              inputFormatters: isNarou
                  ? [FilteringTextInputFormatter.digitsOnly]
                  : null,
              decoration: InputDecoration(
                labelText: isNarou ? 'ユーザーID' : '作者名',
                hintText: isNarou ? '例: 123456' : '例: 作者名',
              ),
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return '入力してください';
                if (isNarou && (int.tryParse(text) ?? 0) <= 0) {
                  return '正の整数を入力してください';
                }
                return null;
              },
            ),
            if (!isNarou)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  '作者名が同じユーザーはまとめてブロックされます。',
                  style: TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              (_source, _valueController.text.trim()),
            );
          },
          child: const Text('追加'),
        ),
      ],
    );
  }
}
