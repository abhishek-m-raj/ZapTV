import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_device_kit/flutter_device_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zaptv/app/home/domain/entities/channel.dart';
import 'package:zaptv/core/theme/app_theme.dart';
import 'package:zaptv/core/widgets/channel_number_dialer.dart';

class ChannelInfo extends StatelessWidget {
  final ChannelEntity currentChannel;
  final bool isPremiumError;
  final VoidCallback? onOpenMenu;

  const ChannelInfo({
    super.key,
    required this.currentChannel,
    this.isPremiumError = false,
    this.onOpenMenu,
  });

  String _formatTime(DateTime time) {
    int hour = time.hour;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    hour = hour % 12;
    if (hour == 0) hour = 12;
    return '$hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final String timeString = _formatTime(DateTime.now());

    return Positioned.fill(
      child: Stack(
        children: [
          if (onOpenMenu != null && !Device.isTv)
            Positioned(
              top: 16,
              right: 20,
              child: SafeArea(
                child: _ChannelInfoMenuButton(onTap: onOpenMenu!),
              ),
            ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 180,
              padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 30),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    AppColors.black.withValues(alpha: 0.95),
                    AppColors.black.withValues(alpha: 0.70),
                    Colors.transparent,
                  ],
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                ),
              ),
              child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Logo
            Container(
              width: 100,
              height: 100,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 10,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CachedNetworkImage(
                      imageUrl: currentChannel.image,
                      fit: BoxFit.contain,
                      memCacheWidth: 200,
                      fadeInDuration: const Duration(milliseconds: 150),
                      placeholder: (context, url) =>
                          const Icon(Icons.tv, size: 40, color: Colors.grey),
                      errorWidget: (context, url, error) =>
                          const Icon(Icons.tv, size: 40, color: Colors.grey),
                    ),
                  ),
                  if (isPremiumError)
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: AppColors.richMahogany,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.amber.shade600,
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.lock_rounded,
                          size: 14,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 30),
            // Channel Info
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (currentChannel.number > 0 || currentChannel.group.isNotEmpty) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (currentChannel.number > 0) ...[
                          ChannelNumberBadge(
                            number: currentChannel.number,
                            fontSize: 13,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                          ),
                          if (currentChannel.group.isNotEmpty)
                            const SizedBox(width: 8),
                        ],
                        if (currentChannel.group.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.richMahogany,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: AppColors.claySoil.withValues(alpha: 0.5),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              currentChannel.group.toUpperCase(),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: AppColors.almondSilk,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    currentChannel.name,
                    style: theme.textTheme.displaySmall?.copyWith(
                      color: AppColors.almondSilk,
                      fontWeight: FontWeight.bold,
                      shadows: const [
                        Shadow(color: Colors.black87, blurRadius: 4),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isPremiumError ? "Subscription Required" : "Now Playing",
                    style: TextStyle(
                      color: isPremiumError
                          ? Colors.amber.shade300
                          : AppColors.lightBronze,
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            // Time & LIVE
            Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  timeString,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: AppColors.almondSilk,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  "LIVE",
                  style: TextStyle(
                    color: Colors.redAccent,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
        ],
      ),
    );
  }
}

class _ChannelInfoMenuButton extends StatefulWidget {
  final VoidCallback onTap;

  const _ChannelInfoMenuButton({required this.onTap});

  @override
  State<_ChannelInfoMenuButton> createState() => _ChannelInfoMenuButtonState();
}

class _ChannelInfoMenuButtonState extends State<_ChannelInfoMenuButton> {
  bool _isHovered = false;
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final active = _isHovered || _isPressed;

    return Tooltip(
      message: 'Channels',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() {
          _isHovered = false;
          _isPressed = false;
        }),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) => setState(() => _isPressed = false),
          onTapCancel: () => setState(() => _isPressed = false),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: AppColors.black.withValues(alpha: active ? 0.72 : 0.45),
              border: Border.all(
                color: active
                    ? AppColors.lightBronze.withValues(alpha: 0.7)
                    : Colors.white.withValues(alpha: 0.16),
                width: 1,
              ),
            ),
            child: const Icon(
              Icons.menu_rounded,
              size: 20,
              color: AppColors.almondSilk,
            ),
          ),
        ),
      ),
    );
  }
}
