import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:zaptv/app/home/domain/entities/channel.dart';
import 'package:zaptv/core/theme/app_theme.dart';
import 'package:zaptv/core/widgets/tv_focusable_button.dart';

final Map<LogicalKeyboardKey, int> _digitKeyMap = {
  LogicalKeyboardKey.digit0: 0,
  LogicalKeyboardKey.digit1: 1,
  LogicalKeyboardKey.digit2: 2,
  LogicalKeyboardKey.digit3: 3,
  LogicalKeyboardKey.digit4: 4,
  LogicalKeyboardKey.digit5: 5,
  LogicalKeyboardKey.digit6: 6,
  LogicalKeyboardKey.digit7: 7,
  LogicalKeyboardKey.digit8: 8,
  LogicalKeyboardKey.digit9: 9,
  LogicalKeyboardKey.numpad0: 0,
  LogicalKeyboardKey.numpad1: 1,
  LogicalKeyboardKey.numpad2: 2,
  LogicalKeyboardKey.numpad3: 3,
  LogicalKeyboardKey.numpad4: 4,
  LogicalKeyboardKey.numpad5: 5,
  LogicalKeyboardKey.numpad6: 6,
  LogicalKeyboardKey.numpad7: 7,
  LogicalKeyboardKey.numpad8: 8,
  LogicalKeyboardKey.numpad9: 9,
};

/// Returns the integer digit `0..9` if [key] is a number or numpad key.
int? digitFromLogicalKey(LogicalKeyboardKey key) => _digitKeyMap[key];

/// Shared controller for dialing a channel by its global number from anywhere.
class ChannelNumberController extends ChangeNotifier {
  final List<ChannelEntity> Function() getChannels;
  final ValueChanged<ChannelEntity> onChannelMatched;
  final Duration submitDelay;
  final int maxDigits;

  String _buffer = '';
  String? _notFoundMessage;
  Timer? _submitTimer;
  Timer? _clearMessageTimer;

  ChannelNumberController({
    required this.getChannels,
    required this.onChannelMatched,
    this.submitDelay = const Duration(milliseconds: 1300),
    this.maxDigits = 5,
  });

  String get buffer => _buffer;
  String? get notFoundMessage => _notFoundMessage;
  bool get isVisible => _buffer.isNotEmpty || _notFoundMessage != null;

  ChannelEntity? get previewChannel {
    final number = int.tryParse(_buffer);
    if (number == null || number <= 0) return null;
    return _findChannel(number);
  }

  ChannelEntity? _findChannel(int number) {
    for (final ch in getChannels()) {
      if (ch.number == number) return ch;
    }
    return null;
  }

  /// Handles hardware keyboard / TV remote digit, enter, backspace, and cancel events.
  /// Returns `true` if the event was consumed by the dialer.
  bool handleKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    final digit = digitFromLogicalKey(key);

    if (digit != null) {
      if (event is KeyDownEvent) {
        appendDigit(digit);
      }
      // Consume both down and repeat for digit keys so holding a digit doesn't spam.
      return event is KeyDownEvent || event is KeyRepeatEvent;
    }

    if (_buffer.isEmpty) return false;
    if (event is! KeyDownEvent) return false;

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.select) {
      submit();
      return true;
    }
    if (key == LogicalKeyboardKey.backspace ||
        key == LogicalKeyboardKey.delete) {
      backspace();
      return true;
    }
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      cancel();
      return true;
    }
    return false;
  }

  void appendDigit(int digit) {
    if (getChannels().isEmpty) return;
    _clearMessageTimer?.cancel();
    _notFoundMessage = null;

    if (_buffer.length < maxDigits) {
      _buffer = '$_buffer$digit';
    } else {
      _buffer = '$digit';
    }
    _restartSubmitTimer();
    notifyListeners();
  }

  void backspace() {
    if (_buffer.isEmpty) return;
    _buffer = _buffer.substring(0, _buffer.length - 1);
    if (_buffer.isEmpty) {
      _submitTimer?.cancel();
    } else {
      _restartSubmitTimer();
    }
    notifyListeners();
  }

  void cancel() {
    _submitTimer?.cancel();
    _clearMessageTimer?.cancel();
    _buffer = '';
    _notFoundMessage = null;
    notifyListeners();
  }

  void submit() {
    _submitTimer?.cancel();
    final number = int.tryParse(_buffer);
    _buffer = '';

    if (number == null || number <= 0) {
      _showNotFound(number ?? 0);
      return;
    }

    final match = _findChannel(number);
    if (match != null) {
      _notFoundMessage = null;
      notifyListeners();
      onChannelMatched(match);
    } else {
      _showNotFound(number);
    }
  }

  void _showNotFound(int number) {
    _notFoundMessage = 'Channel #$number not found';
    notifyListeners();
    _clearMessageTimer?.cancel();
    _clearMessageTimer = Timer(const Duration(milliseconds: 1400), () {
      _notFoundMessage = null;
      notifyListeners();
    });
  }

  void _restartSubmitTimer() {
    _submitTimer?.cancel();
    _submitTimer = Timer(submitDelay, submit);
  }

  @override
  void dispose() {
    _submitTimer?.cancel();
    _clearMessageTimer?.cancel();
    super.dispose();
  }
}

/// Compact pill badge displaying a channel's global number (e.g. `#42`).
class ChannelNumberBadge extends StatelessWidget {
  final int number;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  const ChannelNumberBadge({
    super.key,
    required this.number,
    this.fontSize = 11,
    this.padding = const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
  });

  @override
  Widget build(BuildContext context) {
    if (number <= 0) return const SizedBox.shrink();
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xD90C0E14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: AppColors.lightBronze.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: Text(
        '#$number',
        style: TextStyle(
          color: AppColors.lightBronze,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// Floating cable-TV style OSD showing typed channel digits and live match preview.
class ChannelNumberOsd extends StatelessWidget {
  final ChannelNumberController controller;

  const ChannelNumberOsd({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isVisible) return const SizedBox.shrink();

        final preview = controller.previewChannel;
        final notFound = controller.notFoundMessage;

        return Positioned(
          top: 28,
          right: 36,
          child: IgnorePointer(
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceDialog.withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: notFound != null
                        ? const Color(0xFFCF6679)
                        : AppColors.lightBronze,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.65),
                      blurRadius: 18,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (controller.buffer.isNotEmpty) ...[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'CH',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            controller.buffer,
                            style: const TextStyle(
                              color: AppColors.almondSilk,
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2.0,
                            ),
                          ),
                        ],
                      ),
                      if (preview != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (preview.image.isNotEmpty) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: CachedNetworkImage(
                                  imageUrl: preview.image,
                                  width: 24,
                                  height: 24,
                                  fit: BoxFit.contain,
                                  errorWidget: (_, __, ___) => const Icon(
                                    Icons.tv_rounded,
                                    size: 18,
                                    color: AppColors.lightBronze,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Flexible(
                              child: Text(
                                preview.name,
                                style: const TextStyle(
                                  color: AppColors.lightBronze,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ] else if (notFound != null) ...[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: Color(0xFFCF6679),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              notFound,
                              style: const TextStyle(
                                color: Color(0xFFCF6679),
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// D-pad / touch numeric keypad dialog for calling a channel by number.
class ChannelDialPadDialog extends StatefulWidget {
  final List<ChannelEntity> allChannels;

  const ChannelDialPadDialog({super.key, required this.allChannels});

  @override
  State<ChannelDialPadDialog> createState() => _ChannelDialPadDialogState();
}

class _ChannelDialPadDialogState extends State<ChannelDialPadDialog> {
  String _digits = '';
  String? _error;

  ChannelEntity? get _matchedChannel {
    final num = int.tryParse(_digits);
    if (num == null || num <= 0) return null;
    for (final ch in widget.allChannels) {
      if (ch.number == num) return ch;
    }
    return null;
  }

  void _append(int digit) {
    if (_digits.length >= 5) return;
    setState(() {
      _error = null;
      _digits = '$_digits$digit';
    });
  }

  void _backspace() {
    if (_digits.isEmpty) return;
    setState(() {
      _error = null;
      _digits = _digits.substring(0, _digits.length - 1);
    });
  }

  void _submit() {
    final match = _matchedChannel;
    if (match != null) {
      Navigator.of(context).pop(match);
    } else {
      setState(() {
        _error = _digits.isEmpty
            ? 'Enter a channel number (1–${widget.allChannels.length})'
            : 'Channel #$_digits not found';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = _matchedChannel;

    return Focus(
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final digit = digitFromLogicalKey(event.logicalKey);
        if (digit != null) {
          _append(digit);
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.backspace ||
            event.logicalKey == LogicalKeyboardKey.delete) {
          _backspace();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AlertDialog(
        backgroundColor: AppColors.surfaceDialog,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: AppColors.claySoil.withValues(alpha: 0.5),
            width: 1.2,
          ),
        ),
        title: const Row(
          children: [
            Icon(Icons.dialpad_rounded, color: AppColors.lightBronze),
            SizedBox(width: 10),
            Text(
              'Dial Channel Number',
              style: TextStyle(
                color: AppColors.almondSilk,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Display box
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0C0E14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _error != null
                        ? const Color(0xFFCF6679)
                        : const Color(0xFF1E212D),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _digits.isEmpty ? 'Enter # (1–${widget.allChannels.length})' : '#$_digits',
                      style: TextStyle(
                        color: _digits.isEmpty
                            ? AppColors.textMuted
                            : AppColors.almondSilk,
                        fontSize: _digits.isEmpty ? 15 : 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: _digits.isEmpty ? 0 : 1.5,
                      ),
                    ),
                    if (match != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        match.name,
                        style: const TextStyle(
                          color: AppColors.lightBronze,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ] else if (_error != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: Color(0xFFCF6679),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // 3x4 keypad grid
              for (final row in const [
                [1, 2, 3],
                [4, 5, 6],
                [7, 8, 9],
              ]) ...[
                Row(
                  children: [
                    for (int i = 0; i < row.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: TvFocusableButton(
                          autofocus: row[i] == 1,
                          onPressed: () => _append(row[i]),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          label: Text('${row[i]}'),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: TvFocusableButton(
                      onPressed: _backspace,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      label: const Icon(Icons.backspace_outlined, size: 18),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TvFocusableButton(
                      onPressed: () => _append(0),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      label: const Text('0'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TvFocusableButton(
                      onPressed: _submit,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      label: const Text('Go'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
