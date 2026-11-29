import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zaptv/app/home/domain/entities/channel.dart';
import 'package:zaptv/core/widgets/channel_number_dialer.dart';

void main() {
  final sampleChannels = [
    const ChannelEntity(
      number: 1,
      id: '101-jiotv',
      name: 'Jio One',
      image: '',
      group: 'Entertainment',
      streamUrl: 'http://localhost:5050/live/101.m3u8',
    ),
    const ChannelEntity(
      number: 2,
      id: '102-jiotv',
      name: 'Jio Two',
      image: '',
      group: 'News',
      streamUrl: 'http://localhost:5050/live/102.m3u8',
    ),
    const ChannelEntity(
      number: 12,
      id: 'iptv-12',
      name: 'IPTV Twelve',
      image: '',
      group: 'IPTV',
      streamUrl: 'https://example.com/12.m3u8',
    ),
  ];

  group('digitFromLogicalKey', () {
    test('maps top-row and numpad digit keys', () {
      expect(digitFromLogicalKey(LogicalKeyboardKey.digit0), 0);
      expect(digitFromLogicalKey(LogicalKeyboardKey.digit9), 9);
      expect(digitFromLogicalKey(LogicalKeyboardKey.numpad0), 0);
      expect(digitFromLogicalKey(LogicalKeyboardKey.numpad7), 7);
      expect(digitFromLogicalKey(LogicalKeyboardKey.keyA), isNull);
    });
  });

  group('ChannelNumberController', () {
    test('appends digits, previews match, and submits on Enter', () {
      ChannelEntity? matched;
      final controller = ChannelNumberController(
        getChannels: () => sampleChannels,
        onChannelMatched: (ch) => matched = ch,
        submitDelay: const Duration(seconds: 5),
      );
      addTearDown(controller.dispose);

      expect(
        controller.handleKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.digit1,
            logicalKey: LogicalKeyboardKey.digit1,
            timeStamp: Duration.zero,
          ),
        ),
        isTrue,
      );
      expect(controller.buffer, '1');
      expect(controller.previewChannel?.id, '101-jiotv');

      // KeyRepeatEvent for digit should be consumed without appending a duplicate.
      expect(
        controller.handleKeyEvent(
          const KeyRepeatEvent(
            physicalKey: PhysicalKeyboardKey.digit1,
            logicalKey: LogicalKeyboardKey.digit1,
            timeStamp: Duration.zero,
          ),
        ),
        isTrue,
      );
      expect(controller.buffer, '1');

      controller.appendDigit(2);
      expect(controller.buffer, '12');
      expect(controller.previewChannel?.id, 'iptv-12');

      expect(
        controller.handleKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.enter,
            logicalKey: LogicalKeyboardKey.enter,
            timeStamp: Duration.zero,
          ),
        ),
        isTrue,
      );
      expect(matched?.id, 'iptv-12');
      expect(controller.buffer, isEmpty);
      expect(controller.notFoundMessage, isNull);
    });

    test('supports backspace, cancel, and auto-submit timer', () async {
      ChannelEntity? matched;
      final controller = ChannelNumberController(
        getChannels: () => sampleChannels,
        onChannelMatched: (ch) => matched = ch,
        submitDelay: const Duration(milliseconds: 50),
      );
      addTearDown(controller.dispose);

      controller.appendDigit(1);
      controller.appendDigit(9);
      controller.backspace();
      expect(controller.buffer, '1');

      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(matched?.number, 1);

      controller.appendDigit(2);
      controller.cancel();
      expect(controller.isVisible, isFalse);
    });

    test('sets notFoundMessage when channel number does not exist', () {
      ChannelEntity? matched;
      final controller = ChannelNumberController(
        getChannels: () => sampleChannels,
        onChannelMatched: (ch) => matched = ch,
      );
      addTearDown(controller.dispose);

      controller.appendDigit(9);
      controller.appendDigit(9);
      controller.submit();

      expect(matched, isNull);
      expect(controller.notFoundMessage, 'Channel #99 not found');
    });
  });
}
