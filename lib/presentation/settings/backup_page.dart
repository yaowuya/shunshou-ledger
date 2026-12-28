import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../../application/backup_actions.dart';
import '../../application/backup_controller.dart';
import '../../application/ledger_store.dart';
import '../../domain/ledger.dart';
import '../../domain/webdav_account.dart';
import '../shared/ui.dart';
import 'baidu_panel.dart';

/// 只显示当前账本的备份和授权状态，不直接读写文件或创建网络请求。
class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    required this.store,
    required this.controller,
    required this.preview,
    required this.saveCopy,
  });

  final LedgerStore store;
  final BackupController controller;
  final Future<void> Function(BackupSnapshot file) preview, saveCopy;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  BackupController get controller => widget.controller;
  Book get book => widget.store.book;
  late final _bookId = book.id;
  bool _busy = false, _expanded = false;
  BackupSnapshot? _exported;
  String? _shareMessage;

  bool get _current => mounted && book.id == _bookId;

  Future<void> _run(Future<void> Function() action) async {
    if (!_current || _busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on WebDavException catch (e) {
      if (mounted) toast(context, e.message);
    } on PlatformException {
      if (mounted) toast(context, '无法访问设备安全存储，请解锁后再试');
    } catch (e) {
      if (mounted) toast(context, errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    if (!await confirm(
          context,
          '分享账本文件？',
          '将生成「${book.name}」的完整 JSON 快照，包含明文金额和备注。请只选择你信任的应用，分享不代表网盘已保存。',
          action: '继续分享',
          destructive: false,
        ) ||
        !_current) {
      return;
    }
    final session = controller.session;
    final file = await BackupActions(widget.store, controller).save();
    if (!mounted ||
        session != controller.session ||
        book.id != _bookId ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _exported = file;
    _shareMessage = await file.share();
  }

  Future<void> _configure() async {
    final account = controller.status(book).account;
    await sheet<void>(
      context,
      '配置 WebDAV',
      _DavForm(
        initial: account,
        save: (next, beginSave) async {
          void checkTarget() {
            if (!_current) throw const WebDavException('账本已切换，请重试');
            if (controller.status(book).account != account) {
              throw const WebDavException('连接已变化，请关闭后重新配置');
            }
          }

          checkTarget();
          await controller.connect(
            book,
            next,
            beforeSave: () async {
              if (!await beginSave()) return false;
              checkTarget();
              return true;
            },
          );
        },
      ),
      // 下拉会直接弹出路由，绕过写入期间的 PopScope。
      enableDrag: false,
    );
  }

  bool _sameAccount(WebDavAccount? expected) {
    if (!_current) return false;
    if (expected == null || controller.status(book).account != expected) {
      throw const WebDavException('连接已变化，请核对目标后重试');
    }
    return true;
  }

  Future<void> _automatic(bool enabled) async {
    final target = controller.status(book).account;
    if (enabled &&
        !await confirm(
          context,
          '开启每日上传？',
          '仅在打开顺手记或返回前台时，将「${book.name}」当天的自动快照上传到 ${target?.directory.host}。文件含明文金额和备注，云端文件不会自动删除。',
          action: '开启上传',
          destructive: false,
        )) {
      return;
    }
    if (_sameAccount(target)) await controller.setAutomatic(book, enabled);
  }

  Future<void> _upload() async {
    final target = controller.status(book).account;
    if (!await confirm(
          context,
          '立即上传到 WebDAV？',
          '将「${book.name}」此刻的完整账本上传到 ${target?.directory.host}，包含明文金额和备注。不会覆盖已有云端文件。',
          action: '确认上传',
          destructive: false,
        ) ||
        !_sameAccount(target)) {
      return;
    }
    await controller.uploadNow(book);
    if (mounted) toast(context, '已上传到 WebDAV');
  }

  Future<void> _disconnect() async {
    final target = controller.status(book).account;
    if (await confirm(
          context,
          '断开 WebDAV？',
          '移除「${book.name}」的连接信息并停止自动上传。云端文件和本地备份不会删除。',
          action: '断开连接',
        ) &&
        _sameAccount(target)) {
      await controller.disconnect(book);
    }
  }

  @override
  Widget build(BuildContext context) => PageFrame(
    child: ListenableBuilder(
      listenable: Listenable.merge([controller, widget.store]),
      builder: (context, _) {
        final colors = context.palette;
        final state = controller.status(book);
        return ListView(
          padding: screenPadding,
          children: [
            Heading(
              '备份与网盘',
              subtitle: book.name,
              onBack: () => Navigator.pop(context),
            ),
            gap(16),
            if (!_current)
              Text('账本已切换，请返回设置重新打开。', style: colors.small)
            else ...[
              _local(state),
              gap(14),
              BaiduPanel(
                backups: controller.baidu,
                book: book,
                current: () => _current,
              ),
              gap(14),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('夸克网盘', style: colors.strong),
                    gap(6),
                    Text('暂不支持账号绑定和直接上传。', style: colors.small),
                  ],
                ),
              ),
              gap(14),
              _remote(state),
              gap(14),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('导出当前账本', style: colors.strong)),
                        TextButton(
                          onPressed: _busy ? null : () => _run(_share),
                          child: const Text('分享文件'),
                        ),
                      ],
                    ),
                    Text(
                      _shareMessage ?? '生成 JSON 并交给其他应用。需在接收方确认保存，不会绑定网盘。',
                      style: colors.small,
                    ),
                    if (_exported case final file?)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _busy
                              ? null
                              : () => _run(() => widget.saveCopy(file)),
                          child: const Text('另存这份快照'),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
  );

  Widget _local(BackupStatus state) {
    final colors = context.palette;
    final today = isoDay(DateTime.now());
    final snapshots = controller.snapshots(book);
    final saved = snapshots.any((f) => f.date == today);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('本地自动备份', style: colors.strong)),
              if (state.localError == null)
                Text(
                  state.checking
                      ? '检查中'
                      : saved
                      ? '今日已备份'
                      : '下次打开时检查',
                  style: colors.small.copyWith(
                    color: saved ? colors.income : colors.muted,
                  ),
                ),
            ],
          ),
          gap(6),
          Text('只在打开应用或返回前台时检查。每个账本每天一份，保留最近 7 份，卸载后会移除。', style: colors.small),
          if (state.localError case final error?)
            Text(error, style: colors.small.copyWith(color: colors.expense)),
          if (snapshots.isNotEmpty) ...[
            const Divider(height: 18),
            InkWell(
              onTap: () => setState(() => _expanded = !_expanded),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '自动备份记录（${snapshots.length}/7）',
                        style: colors.strong,
                      ),
                    ),
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      color: colors.muted,
                    ),
                  ],
                ),
              ),
            ),
            if (_expanded)
              for (final file in snapshots)
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: _busy
                            ? null
                            : () => _run(() => widget.preview(file)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          child: Text(
                            '${file.date}　预览恢复 ›',
                            style: colors.small.copyWith(color: colors.ink),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '另存自动备份',
                      onPressed: _busy
                          ? null
                          : () => _run(() => widget.saveCopy(file)),
                      icon: Icon(
                        Icons.file_download_outlined,
                        color: colors.accent,
                        size: 20,
                      ),
                    ),
                  ],
                ),
          ],
        ],
      ),
    );
  }

  Widget _remote(BackupStatus state) {
    final colors = context.palette;
    final account = state.account;
    final disabled = _busy || state.busy;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('WebDAV', style: colors.strong),
          gap(6),
          Text(
            account == null
                ? '连接已有的 HTTPS 目录，手动备份或在打开应用时自动上传。'
                : account.directory.toString(),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: colors.small,
          ),
          if (state.remoteError case final error?)
            Text(error, style: colors.small.copyWith(color: colors.expense)),
          gap(12),
          if (account == null)
            FilledButton(
              onPressed: disabled ? null : () => _run(_configure),
              child: const Text('配置 WebDAV'),
            )
          else ...[
            Row(
              children: [
                Expanded(child: Text('每日自动上传', style: colors.strong)),
                Switch.adaptive(
                  value: state.automatic,
                  onChanged: disabled ? null : (v) => _run(() => _automatic(v)),
                ),
              ],
            ),
            Text(
              state.uploading
                  ? '正在上传…'
                  : state.lastUpload == null
                  ? '尚未上传此账本'
                  : '上次上传：${state.lastUpload}',
              style: colors.small,
            ),
            gap(12),
            FilledButton(
              onPressed: disabled ? null : () => _run(_upload),
              child: const Text('立即上传'),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: disabled ? null : () => _run(_configure),
                  child: const Text('重新配置'),
                ),
                TextButton(
                  onPressed: disabled ? null : () => _run(_disconnect),
                  child: Text('断开连接', style: TextStyle(color: colors.expense)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DavForm extends StatefulWidget {
  const _DavForm({required this.initial, required this.save});
  final WebDavAccount? initial;
  final Future<void> Function(WebDavAccount, Future<bool> Function()) save;
  @override
  State<_DavForm> createState() => _DavFormState();
}

class _DavFormState extends State<_DavForm> {
  late final _url = TextEditingController(
    text: widget.initial?.directory.toString(),
  );
  late final _username = TextEditingController(text: widget.initial?.username);
  final _password = TextEditingController();
  bool _busy = false, _saving = false;
  String? _error;

  bool get _open => mounted && ModalRoute.of(context)?.isCurrent == true;

  Future<bool> _beginSave() async {
    if (!_open) return false;
    // 网络测试可取消，系统安全存储一旦开始写入便不可取消。
    setState(() => _saving = true);
    await WidgetsBinding.instance.endOfFrame;
    return _open;
  }

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(
        WebDavAccount(
          url: _url.text.trim(),
          username: _username.text.trim(),
          password: _password.text,
        ),
        _beginSave,
      );
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = _saving = false;
          _error = error is WebDavException
              ? error.message
              : '无法保存连接，请检查设备安全存储';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.palette;
    Widget field(
      String title,
      TextEditingController input, {
      bool password = false,
      String? hint,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: colors.strong),
        gap(6),
        TextField(
          controller: input,
          enabled: !_busy,
          autocorrect: false,
          enableSuggestions: false,
          obscureText: password,
          keyboardType: input == _url ? TextInputType.url : null,
          textInputAction: password
              ? TextInputAction.done
              : TextInputAction.next,
          decoration: InputDecoration(hintText: hint),
          style: TextStyle(fontSize: 14, color: colors.ink),
        ),
        gap(14),
      ],
    );
    return PopScope<void>(
      canPop: !_saving,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '使用服务商提供的应用密码，填写已创建的子目录（如坚果云需先建文件夹，不能填 /dav/ 根目录）。连接信息只存于本机安全存储。保存时仅测试目录，不上传账本，自动上传默认关闭。',
            style: colors.small,
          ),
          gap(16),
          field('HTTPS 目录地址', _url, hint: 'https://example.com/dav/backup/'),
          field('用户名', _username),
          field('应用密码', _password, password: true),
          if (_error case final message?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                message,
                style: colors.small.copyWith(color: colors.expense),
              ),
            ),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(
              _saving
                  ? '正在保存…'
                  : _busy
                  ? '正在测试…'
                  : '测试并保存',
            ),
          ),
        ],
      ),
    );
  }
}
