import 'dart:async';

import 'package:flutter/material.dart';

import '../../application/baidu_backup.dart';
import '../../domain/baidu.dart';
import '../../domain/ledger.dart';
import '../shared/ui.dart';

/// 百度直传与导出到分享面板是两种独立操作，不共用登录状态或上传结果。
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

  Future<void> _run(Future<void> Function() action) async {
    if (!_current || _working) return;
    setState(() => _working = true);
    try {
      await action();
    } on BaiduError catch (e) {
      if (mounted) toast(context, e.message);
    } catch (_) {
      if (mounted) toast(context, '百度网盘操作未完成，请重试');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _bind() => pan.bind(
    book,
    stillWanted: () => _current,
    confirm: (user) => confirm(
      context,
      '绑定到当前账本？',
      '「${book.name}」将绑定百度网盘 ${user.label}。绑定不会上传账本，每日自动上传默认关闭。',
      action: '确认绑定',
      destructive: false,
    ),
  );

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
      '将当前完整账本直接上传到「我的应用数据/${pan.config.appName}」。JSON 含明文金额和备注。',
      '确认备份',
    )) {
      return;
    }
    _manual = true;
    try {
      await pan.uploadNow(book);
      if (mounted) toast(context, '百度网盘已接收备份');
    } finally {
      _manual = false;
    }
  }

  Future<void> _automatic(bool value) async {
    if (value &&
        !await _accept(
          '开启每日上传？',
          '只在下次打开或回到前台时上传当日快照，含明文金额和备注。不会自动删除云端备份。',
          '开启上传',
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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = context.palette;
    final state = widget.backups?.status(book);
    final user = state?.user;
    final waiting = state?.authorizing ?? false;
    final disabled = _working || (state?.busy ?? false);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('百度网盘', style: colors.strong),
          gap(6),
          if (state == null)
            Text('此版本尚未配置百度网盘，不能绑定账号。', style: colors.small)
          else if (!state.loaded && state.error == null && !waiting)
            Text('正在核对本账本的绑定状态…', style: colors.small)
          else if (waiting) ...[
            Text(
              state.saving ? '正在保存绑定…' : '请在系统浏览器完成授权，返回后核对账号。',
              style: colors.small,
            ),
            if (!state.saving)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => pan.cancelBinding(book),
                  child: const Text('取消绑定'),
                ),
              ),
          ] else ...[
            if (user != null) Text(user.label, style: colors.strong),
            if (state.expired)
              Text(
                state.error ?? '授权已失效，请重新绑定。',
                style: colors.small.copyWith(color: colors.expense),
              )
            else if (user == null)
              Text('通过百度授权，直接备份本账本。授权通常有效 30 天，到期需重新绑定。', style: colors.small)
            else ...[
              Text(
                '授权至 ${isoDay(state.expiresAt!)} · 我的应用数据/${pan.config.appName}',
                style: colors.small,
              ),
              gap(10),
              Row(
                children: [
                  Expanded(child: Text('每日自动上传', style: colors.strong)),
                  Switch.adaptive(
                    value: state.automatic,
                    onChanged:
                        disabled &&
                            !(state.uploading &&
                                state.automatic &&
                                !_working &&
                                !state.saving)
                        ? null
                        : (v) => _run(() => _automatic(v)),
                  ),
                ],
              ),
              Text(
                state.uploading
                    ? '正在上传…'
                    : state.lastUpload == null
                    ? '尚未上传此账本'
                    : '上次上传：${state.lastUpload}\n文件 ID：${state.fileId}',
                style: colors.small,
              ),
            ],
            if (!state.expired && state.error != null)
              Text(
                state.error!,
                style: colors.small.copyWith(color: colors.expense),
              ),
            gap(12),
            if (state.uploading && !state.saving)
              OutlinedButton(
                onPressed: () => pan.cancelUpload(book),
                child: const Text('取消上传'),
              )
            else if (user == null || state.expired)
              FilledButton(
                onPressed: disabled ? null : () => _run(_bind),
                child: Text(user == null ? '绑定百度网盘' : '重新绑定'),
              )
            else
              FilledButton(
                onPressed: disabled ? null : () => _run(_upload),
                child: const Text('立即备份'),
              ),
            if (user != null)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  if (!state.expired)
                    TextButton(
                      onPressed: disabled ? null : () => _run(_bind),
                      child: const Text('更换账号'),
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
