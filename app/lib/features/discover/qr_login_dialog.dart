import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/online_controller.dart';
import '../../core/user_error.dart';

Future<void> showQRLoginDialog(
  BuildContext context,
  String sourceId, {
  String sourceName = '',
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => QRLoginDialog(sourceId: sourceId, sourceName: sourceName),
  );
}

class QRLoginDialog extends StatefulWidget {
  const QRLoginDialog({
    super.key,
    required this.sourceId,
    this.sourceName = '',
  });

  final String sourceId;
  final String sourceName;

  @override
  State<QRLoginDialog> createState() => _QRLoginDialogState();
}

class _QRLoginDialogState extends State<QRLoginDialog> {
  QRLoginSession? _session;
  Timer? _timer;
  bool _busy = true;
  String _status = '正在创建扫码登录…';
  String? _error;
  String _loginType = 'qq';
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _timer?.cancel();
    setState(() {
      _busy = true;
      _error = null;
      _finished = false;
      _session = null;
      _status = '正在创建扫码登录…';
    });
    try {
      final online = context.read<OnlineController>();
      final loginType = widget.sourceId == 'qq' ? _loginType : '';
      final session = await online.createQRLogin(
        widget.sourceId,
        loginType: loginType,
      );
      if (!mounted) return;
      setState(() {
        _session = session;
        _busy = false;
        _status = '请使用对应 App 扫码';
      });
      _timer = Timer.periodic(const Duration(seconds: 2), (_) {
        unawaited(_poll(loginType));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _poll(String loginType) async {
    final session = _session;
    if (session == null || _finished) return;
    try {
      final online = context.read<OnlineController>();
      final result = await online.checkQRLogin(
        widget.sourceId,
        session.key,
        loginType: loginType,
      );
      if (!mounted) return;
      if (result.isSuccess) {
        _finished = true;
        _timer?.cancel();
        setState(() {
          _status = result.message.isNotEmpty
              ? result.message
              : '登录成功，Cookie 已保存到系统安全存储';
        });
        await Future<void>.delayed(const Duration(milliseconds: 600));
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (result.isTerminal) {
        _finished = true;
        _timer?.cancel();
        setState(() {
          _error = result.message.isNotEmpty ? result.message : '二维码已失效，请重新获取';
          _status = '';
        });
        return;
      }
      if (result.status == 'scanned' && mounted) {
        setState(
          () => _status = result.message.isNotEmpty
              ? result.message
              : '已扫码，请在手机上确认',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = '轮询失败：${friendlyError(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = _session;
    final title = widget.sourceName.isNotEmpty
        ? widget.sourceName
        : widget.sourceId;
    return AlertDialog(
      title: Text('登录 $title'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.sourceId == 'qq' && !_busy && !_finished)
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'qq', label: Text('QQ')),
                  ButtonSegment(value: 'wx', label: Text('微信')),
                ],
                selected: {_loginType},
                onSelectionChanged: (selection) {
                  _loginType = selection.first;
                  unawaited(_start());
                },
              ),
            const SizedBox(height: 12),
            if (_busy)
              const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              )
            else if (session != null) ...[
              if (session.imageUrl.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    session.imageUrl,
                    width: 180,
                    height: 180,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.qr_code_2_rounded, size: 120),
                  ),
                )
              else
                const Icon(Icons.qr_code_2_rounded, size: 120),
              if (session.url.isNotEmpty) ...[
                const SizedBox(height: 8),
                SelectableText(
                  session.url,
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ],
            const SizedBox(height: 10),
            if (_status.isNotEmpty)
              Text(
                _status,
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 8),
            Text(
              'Cookie 仅保存在系统安全存储，不会写入数据库或备份。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : _start, child: const Text('重新获取')),
        FilledButton(
          onPressed: () {
            _timer?.cancel();
            Navigator.of(context).pop();
          },
          child: const Text('取消'),
        ),
      ],
    );
  }
}
