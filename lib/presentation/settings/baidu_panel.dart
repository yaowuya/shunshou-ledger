import 'dart:async';

import 'package:flutter/material.dart';

import '../../application/baidu_backup.dart';
import '../../domain/baidu.dart';
import '../../domain/ledger.dart';
import '../shared/ui.dart';

/// 当前账本的百度登录和直传。登录不上传账本，也不共用系统分享的结果。
class BaiduPanel extends StatefulWidget {
  const BaiduPanel({
    super.key,
    required this.backups,
    required this.book,
    required this.current,
  });
  final BaiduBackups? backups;
  final Book book;
  final bool Function() current;

  @override
  State<BaiduPanel> createState() => _BaiduPanelState();
}

class _BaiduPanelState extends State<BaiduPanel>
    with AutomaticKeepAliveClientMixin<BaiduPanel> {
  bool _working = false, _manual = false;

  // 滚出列表可视区时保留操作，离开备份页时仍由 dispose 取消。
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // 打开应用后新建的账本尚未经过前台检查，这里只读本地授权。
    unawaited(widget.backups?.load(book));
  }

  BaiduBackups get pan => widget.backups!;
  Book get book => widget.book;
  bool get _current =>
      mounted && widget.current() && ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    if (_manual) widget.backups?.cancelUpload(book);
    if (_working) widget.backups?.cancelBinding(book);
    super.dispose();
  }

  void _toast(String message) {
    if (_current) toast(context, message);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!_current || _working) return;
    setState(() => _working = true);
    try {
      await action();
    } on BaiduError catch (e) {
      _toast(e.message);
    } catch (_) {
      _toast('百度网盘操作未完成，请重试');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _login() {
    final state = pan.status(book);
    final previous = state.user;
    final switching = previous != null && !state.needsLogin;
    return pan.bind(
      book,
      stillWanted: () => _current,
      confirm: (next) async {
        // 百度已完成授权；首次登录不重复确认，也不在这里发起备份。
        if (previous == null) return true;
        if (previous.uk == next.uk) {
          if (!switching) return true;
          // 浏览器可能复用原账号，不能因此重置已有的自动备份许可和回执。
          throw const BaiduError('仍是原账号，请在百度授权页切换账号后重试');
        }
        return confirm(
          context,
          '切换百度网盘账号？',
          '「${book.name}」将从 ${previous.label} 切换到 ${next.label}。'
              '旧备份仍在原账号中，新账号的每日自动备份默认关闭。',
          action: '确认切换',
          destructive: false,
        );
      },
    );
  }

  Future<bool> _accept(
    String title,
    String message,
    String action, {
    bool destructive = false,
  }) async {
    final state = pan.status(book);
    final revision = state.revision;
    final account = state.user;
    if (account == null) return false;
    if (!await confirm(
          context,
          title,
          '「${book.name}」 · ${account.label}\n$message',
          action: action,
          destructive: destructive,
        ) ||
        !_current) {
      return false;
    }
    if (state.revision != revision || account != state.user) {
      throw const BaiduError('百度账号已变化，请重新核对');
    }
    return true;
  }

  Future<void> _upload() async {
    if (!await _accept(
      '备份到百度网盘？',
      '将当前完整账本备份到「${pan.config.backupDirectory}」。JSON 含明文金额和备注。',
      '确认备份',
    )) {
      return;
    }
    _manual = true;
    try {
      await pan.uploadNow(book);
      _toast('百度网盘已接收备份');
    } finally {
      _manual = false;
    }
  }

  Future<void> _automatic(bool value) async {
    if (value &&
        !await _accept(
          '开启每日自动备份？',
          '下次打开顺手记或返回前台时，将当天的完整快照上传到「${pan.config.backupDirectory}」。'
              '文件含明文金额和备注，每天最多自动备份一次，不会自动删除云端文件。',
          '开启备份',
        )) {
      return;
    }
    await pan.setAutomatic(book, value);
  }

  Future<void> _unbind() async {
    if (await _accept(
      '解除百度网盘绑定？',
      '停止上传并移除本账本的本机凭据，不删除网盘文件。要撤销平台授权，请在百度网盘的授权管理中操作。',
      '确认解绑',
      destructive: true,
    )) {
      await pan.unbind(book);
    }
  }

  Future<void> _clearUnreadable() async {
    final state = pan.status(book);
    final revision = state.revision;
    if (await confirm(
          context,
          '清除本机的百度授权？',
          '将清除「${book.name}」在本机的百度登录信息、自动备份设置和回执。账本和网盘中的文件都会保留。',
          action: '确认清除',
          destructive: true,
        ) &&
        _current &&
        !state.loaded &&
        state.revision == revision) {
      await pan.unbind(book);
    }
  }

  Widget _loginProgress(BaiduStatus state) {
    final switching = state.user != null && !state.needsLogin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          state.saving
              ? '正在保存登录信息…'
              : state.checkingUser
              ? '正在核对百度账号…'
              : switching
              ? '请在百度授权页选择其他账号并授权。'
              : '请在百度官方页面登录并授权，完成后会自动返回。',
          style: context.palette.small,
        ),
        if (!state.saving)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => pan.cancelBinding(book),
              child: const Text('取消登录'),
            ),
          ),
      ],
    );
  }

  Widget _detail(String name, String value) {
    final colors = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: colors.small.copyWith(fontSize: 13)),
          gap(12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: colors.small.copyWith(fontSize: 13, color: colors.ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _account(BaiduStatus state, BaiduUser user) {
    final colors = context.palette;
    // 自动上传尚未落盘时允许用户关闭；手动上传另有取消按钮。
    final canToggle =
        !_working &&
        (!state.busy || (state.uploading && state.automatic && !state.saving));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _detail('账号', user.label),
        _detail('备份目录', pan.config.backupDirectory),
        _detail('上次备份', state.lastUpload ?? '尚未备份'),
        if (state.fileId case final id?) _detail('文件 ID', id),
        _detail('授权有效期', '至 ${isoDay(state.expiresAt!)}'),
        const Divider(height: 16),
        MergeSemantics(
          child: Row(
            children: [
              Expanded(child: Text('每日自动备份', style: colors.strong)),
              Switch.adaptive(
                value: state.automatic,
                onChanged: canToggle ? (v) => _run(() => _automatic(v)) : null,
              ),
            ],
          ),
        ),
        if (state.uploading)
          Text(state.saving ? '正在保存回执…' : '正在上传…', style: colors.small),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = context.palette;
    final state = widget.backups?.status(book);
    final user = state?.user;
    final linked = state != null && user != null && !state.expired;
    final disabled = _working || (state?.busy ?? false);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text('百度网盘', style: colors.strong),
              if (linked && !state.authorizing)
                Text(
                  '已绑定',
                  style: colors.small.copyWith(
                    color: colors.income,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          gap(6),
          if (state == null)
            Text('当前版本未启用百度网盘登录。你仍可使用本地备份或 WebDAV。', style: colors.small)
          else if (state.authorizing)
            _loginProgress(state)
          else if (!state.loaded) ...[
            if (state.error case final error?) ...[
              Text(error, style: colors.small.copyWith(color: colors.expense)),
              gap(12),
              FilledButton(
                onPressed: disabled ? null : () => _run(() => pan.load(book)),
                child: const Text('重新读取'),
              ),
              TextButton(
                onPressed: disabled ? null : () => _run(_clearUnreadable),
                child: Text('清除本机授权', style: TextStyle(color: colors.expense)),
              ),
            ] else
              Text('正在读取当前账本的登录信息…', style: colors.small),
          ] else ...[
            if (linked)
              _account(state, user)
            else if (user != null)
              _detail('账号', user.label)
            else if (state.error == null)
              Text('登录后可将当前账本备份到你的百度网盘。登录不会上传账本。', style: colors.small),
            if (state.error case final error?)
              Text(error, style: colors.small.copyWith(color: colors.expense)),
            gap(12),
            if (state.uploading && !state.saving)
              OutlinedButton(
                onPressed: () => pan.cancelUpload(book),
                child: const Text('取消上传'),
              )
            else if (linked)
              FilledButton(
                onPressed: disabled ? null : () => _run(_upload),
                child: const Text('立即备份'),
              )
            else
              FilledButton(
                onPressed: disabled ? null : () => _run(_login),
                child: Text(state.expired ? '重新登录' : '登录百度网盘'),
              ),
            if (user != null)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  if (linked)
                    TextButton(
                      onPressed: disabled ? null : () => _run(_login),
                      child: Text(state.needsLogin ? '重新登录' : '切换账号'),
                    ),
                  TextButton(
                    onPressed: _working || state.saving
                        ? null
                        : () => _run(_unbind),
                    child: Text(
                      '解除绑定',
                      style: TextStyle(color: colors.expense),
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
