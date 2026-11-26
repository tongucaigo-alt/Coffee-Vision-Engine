import 'package:flutter/material.dart';

/// Adds Umay to an existing final photo-validation message. The original
/// status keeps its exact layout and retry controls. Education is independent.
class UmayValidationNotice extends StatefulWidget {
  const UmayValidationNotice({
    required this.identity,
    required this.message,
    required this.child,
    super.key,
  });
  final String identity, message;
  final Widget child;
  @override
  State<UmayValidationNotice> createState() => _UmayValidationNoticeState();
}

class _UmayValidationNoticeState extends State<UmayValidationNotice> {
  final _shown = <String>{};
  DialogRoute<void>? _dialog;
  NavigatorState? _navigator;
  bool _scheduled = false;

  @override
  Widget build(BuildContext context) {
    if (!_scheduled && _dialog == null && !_shown.contains(widget.identity)) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scheduled = false;
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        _shown.add(widget.identity);
        final navigator = Navigator.of(context);
        final dialog = DialogRoute<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Image.asset(
                    'assets/umay/umay-speaking-right.png',
                    key: const ValueKey('umay-validation-avatar'),
                    height: 76,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(height: 12),
                Text(widget.message),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Tamam'),
              ),
            ],
          ),
        );
        setState(() {
          _navigator = navigator;
          _dialog = dialog;
        });
        navigator.push(dialog).whenComplete(() {
          if (mounted && identical(_dialog, dialog)) {
            setState(() => _dialog = null);
          }
        });
      });
    }
    return Visibility(
      visible: _dialog == null,
      maintainSize: true,
      maintainState: true,
      maintainAnimation: true,
      child: widget.child,
    );
  }

  @override
  void dispose() {
    final dialog = _dialog;
    final navigator = _navigator;
    if (dialog != null && navigator != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigator.mounted && dialog.isActive) navigator.removeRoute(dialog);
      });
    }
    super.dispose();
  }
}
