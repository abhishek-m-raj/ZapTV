import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:custom_tv_text_field/custom_tv_text_field.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:zaptv/app/home/domain/entities/channel.dart';
import 'package:zaptv/app/menu/view/widgets/channel_options_dialog.dart';
import 'package:zaptv/app/menu/view/widgets/sidebar.dart';
import 'package:zaptv/app/settings/view/pages/settings_page.dart';
import 'package:zaptv/core/config/locator.dart';
import 'package:zaptv/core/services/hive_db.dart';
import 'package:zaptv/core/theme/app_theme.dart';
import 'package:zaptv/core/widgets/channel_number_dialer.dart';

class MenuPage extends StatefulWidget {
  final ChannelEntity currentChannel;
  final List<ChannelEntity> channels;
  final int initialCategoryIndex;
  final Function(
    ChannelEntity channel,
    List<ChannelEntity> playlist,
    int categoryIndex,
  )
  onChannelSelected;
  final VoidCallback onPop;
  final VoidCallback? onJioLoginSuccess;

  const MenuPage({
    super.key,
    required this.currentChannel,
    required this.channels,
    this.initialCategoryIndex = 0,
    required this.onChannelSelected,
    required this.onPop,
    this.onJioLoginSuccess,
  });

  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  late ChannelEntity currentChannel;
  late int _selectedCategoryIndex; // 0: All, 1: Favorites, 2: JioTV, 3: IPTV
  final HiveDb _hiveDb = loc<HiveDb>();

  // Channel Lists
  late final List<ChannelEntity> _allChannels;
  late final List<ChannelEntity> _jioChannels;
  late final List<ChannelEntity> _iptvChannels;
  List<ChannelEntity> _displayedChannels = const [];

  late final ValueNotifier<ChannelEntity?> _focusedChannelNotifier;

  // Scroll controller to safely reset/manage grid viewport
  final ScrollController _scrollController = ScrollController();

  // Search box state
  final TextEditingController _searchController = TextEditingController();
  final GlobalKey<CustomTVTextFieldState> _searchFieldKey =
      GlobalKey<CustomTVTextFieldState>();
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'ChannelSearch');
  bool _isSearchFocused = false;
  String _searchQuery = '';

  // Managed FocusNodes for Grid channel tiles
  final Map<String, FocusNode> _tileFocusNodes = {};
  late final ChannelNumberController _dialController;
  final GlobalKey _gridContainerKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    currentChannel = widget.currentChannel;
    _selectedCategoryIndex = widget.initialCategoryIndex;

    _allChannels = widget.channels;
    _jioChannels = widget.channels
        .where((c) => c.id.endsWith('-jiotv'))
        .toList();
    _iptvChannels = widget.channels
        .where((c) => !c.id.endsWith('-jiotv'))
        .toList();
    _updateDisplayedChannels();

    _searchFocusNode.addListener(_handleSearchFocusChange);
    _searchFocusNode.onKeyEvent = _handleSearchKeyEvent;
    _searchController.addListener(_handleSearchChanged);

    _dialController = ChannelNumberController(
      getChannels: () => _allChannels,
      onChannelMatched: _jumpToChannel,
    );
    ServicesBinding.instance.keyboard.addHandler(_onKeyEvent);

    final hasCurrent = _displayedChannels.any((c) => c.id == currentChannel.id);
    _focusedChannelNotifier = ValueNotifier<ChannelEntity?>(
      hasCurrent
          ? currentChannel
          : (_displayedChannels.isNotEmpty
                ? _displayedChannels.first
                : currentChannel),
    );
  }

  @override
  void dispose() {
    ServicesBinding.instance.keyboard.removeHandler(_onKeyEvent);
    _dialController.dispose();
    _searchFocusNode.removeListener(_handleSearchFocusChange);
    _searchController.removeListener(_handleSearchChanged);
    _searchFocusNode.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    _focusedChannelNotifier.dispose();
    for (final node in _tileFocusNodes.values) {
      node.dispose();
    }
    _tileFocusNodes.clear();
    super.dispose();
  }

  void _handleSearchFocusChange() {
    final hasFocus = _searchFocusNode.hasFocus;
    if (mounted && _isSearchFocused != hasFocus) {
      setState(() {
        _isSearchFocused = hasFocus;
      });
    }
  }

  void _handleSearchChanged() {
    final nextQuery = _searchController.text;
    if (nextQuery == _searchQuery) return;
    setState(() {
      _searchQuery = nextQuery;
      _updateDisplayedChannels();
      if (_displayedChannels.isNotEmpty) {
        final currentFocused = _focusedChannelNotifier.value;
        final hasFocused =
            currentFocused != null &&
            _displayedChannels.any((c) => c.id == currentFocused.id);
        if (!hasFocused) {
          _focusedChannelNotifier.value = _displayedChannels.first;
        }
      } else {
        _focusedChannelNotifier.value = null;
      }
    });
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _clearSearch() {
    _searchController.clear();
  }

  KeyEventResult _handleSearchKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.arrowDown) {
      if (_displayedChannels.isNotEmpty) {
        _getTileFocusNode(_displayedChannels.first.id).requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.gameButtonA)) {
      _searchFieldKey.currentState?.toggleKeyboard();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
      final text = _searchController.text;
      if (text.isNotEmpty) {
        final nextText = text.substring(0, text.length - 1);
        _searchController.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextText.length),
        );
      }
      return KeyEventResult.handled;
    }

    if (event is KeyDownEvent && key == LogicalKeyboardKey.escape) {
      if (_searchController.text.isNotEmpty) {
        _clearSearch();
        return KeyEventResult.handled;
      }
      if (_displayedChannels.isNotEmpty) {
        _getTileFocusNode(_displayedChannels.first.id).requestFocus();
        return KeyEventResult.handled;
      }
      _searchFocusNode.unfocus();
      return KeyEventResult.handled;
    }

    final char = event.character;
    if (char != null && char.length == 1) {
      final code = char.codeUnitAt(0);
      if (code >= 32 && code != 127) {
        final nextText = _searchController.text + char;
        _searchController.value = TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextText.length),
        );
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  bool _onKeyEvent(KeyEvent event) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    if (_searchFocusNode.hasFocus) return false;
    if (_dialController.handleKeyEvent(event)) return true;
    // Let platform back navigation (Android TV remote / system back) handle
    // goBack/browserBack via Navigator/PopScope to avoid double-popping.
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return true;
    }
    return false;
  }

  void _jumpToChannel(ChannelEntity target) {
    setState(() {
      if (!_displayedChannels.any((c) => c.id == target.id)) {
        _selectedCategoryIndex = 0;
        _searchQuery = '';
        _searchController.clear();
        _updateDisplayedChannels();
      }
      currentChannel = target;
      _focusedChannelNotifier.value = target;
    });
    widget.onChannelSelected(target, _displayedChannels, _selectedCategoryIndex);

    final targetIndex = _displayedChannels.indexWhere((c) => c.id == target.id);
    if (targetIndex < 0) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scrollController.hasClients) {
        final box =
            _gridContainerKey.currentContext?.findRenderObject() as RenderBox?;
        final gridWidth = box?.size.width ?? 800.0;
        final usableWidth = (gridWidth - 48.0 - 48.0).clamp(200.0, 4000.0);
        final tileWidth = usableWidth / 4.0;
        final tileHeight = tileWidth / (16.0 / 9.5);
        final rowHeight = tileHeight + 16.0;
        final targetOffset = ((targetIndex ~/ 4) * rowHeight).clamp(
          0.0,
          _scrollController.position.maxScrollExtent,
        );
        _scrollController.jumpTo(targetOffset);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _getTileFocusNode(target.id).requestFocus();
      });
    });
  }

  FocusNode _getTileFocusNode(String channelId) {
    return _tileFocusNodes.putIfAbsent(
      channelId,
      () => FocusNode(debugLabel: 'ChannelTile_$channelId'),
    );
  }

  void _updateDisplayedChannels() {
    List<ChannelEntity> baseList;
    if (_selectedCategoryIndex == 1) {
      baseList = widget.channels.where((c) => _isFavorite(c)).toList();
    } else if (_selectedCategoryIndex == 2) {
      baseList = _jioChannels;
    } else if (_selectedCategoryIndex == 3) {
      baseList = _iptvChannels;
    } else {
      baseList = _allChannels;
    }

    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) {
      _displayedChannels = baseList;
    } else {
      _displayedChannels = baseList.where((c) {
        return c.name.toLowerCase().contains(query) ||
            c.group.toLowerCase().contains(query) ||
            (c.number > 0 && c.number.toString().contains(query));
      }).toList();
    }
  }

  bool _isFavorite(ChannelEntity channel) {
    return _hiveDb.getData(channel.id, 'fav') == true;
  }

  void _toggleFavorite(ChannelEntity channel) {
    final isFav = _isFavorite(channel);
    if (isFav) {
      _hiveDb.deleteItem(channel.id, 'fav');
    } else {
      _hiveDb.putData(channel.id, true, 'fav');
    }
    setState(() {
      _updateDisplayedChannels();
      if (_selectedCategoryIndex == 1 &&
          isFav &&
          _focusedChannelNotifier.value == channel) {
        _focusedChannelNotifier.value = _displayedChannels.isNotEmpty
            ? _displayedChannels.first
            : null;
      } else if (_focusedChannelNotifier.value == channel) {
        // Trigger ValueNotifier update to refresh favorite star in header
        _focusedChannelNotifier.value = null;
        _focusedChannelNotifier.value = channel;
      }
    });
  }

  void _showChannelOptionsDialog(ChannelEntity channel) {
    final displayed = _displayedChannels;
    showDialog(
      context: context,
      builder: (context) => ChannelOptionsDialog(
        channel: channel,
        isFavorite: _isFavorite(channel),
        onToggleFavorite: () => _toggleFavorite(channel),
        onPlay: () {
          widget.onChannelSelected(channel, displayed, _selectedCategoryIndex);
          setState(() {
            currentChannel = channel;
          });
        },
      ),
    );
  }

  void _onCategorySelect(int index) {
    if (_selectedCategoryIndex == index) return;
    setState(() {
      _selectedCategoryIndex = index;
      _updateDisplayedChannels();
      if (_displayedChannels.isNotEmpty) {
        final hasCurrent = _displayedChannels.any(
          (c) => c.id == currentChannel.id,
        );
        _focusedChannelNotifier.value = hasCurrent
            ? currentChannel
            : _displayedChannels.first;
      } else {
        _focusedChannelNotifier.value = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _displayedChannels;

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          widget.onPop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.black,
        body: SafeArea(
          child: Stack(
          children: [
            Row(
              children: [
                // SIDEBAR
                Sidebar(
                  selectedCategoryIndex: _selectedCategoryIndex,
                  onCategorySelected: _onCategorySelect,
                  onBackPressed: () => Navigator.of(context).maybePop(),
                  onSettingsPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => SettingsPage(
                          allChannels: _allChannels,
                          onJumpToChannel: (channel) {
                            Navigator.of(context).pop();
                            _jumpToChannel(channel);
                          },
                          onJioLoginSuccess: () {
                            widget.onJioLoginSuccess?.call();
                          },
                        ),
                      ),
                    );
                  },
                ),

            // MAIN CONTENT (TOP CHANNEL PREVIEW & CHANNEL GRID)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // TOP CHANNEL PREVIEW HEADER
                  ValueListenableBuilder<ChannelEntity?>(
                    valueListenable: _focusedChannelNotifier,
                    builder: (context, activeChannel, child) {
                      if (activeChannel == null) {
                        return Container(
                          height: 200,
                          decoration: const BoxDecoration(
                            color: AppColors.black,
                            border: Border(
                              bottom: BorderSide(
                                color: Color(0xFF161822),
                                width: 1.0,
                              ),
                            ),
                          ),
                        );
                      }

                      return Container(
                        height: 200,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28.0,
                          vertical: 20.0,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.black,
                          border: Border(
                            bottom: BorderSide(
                              color: Color(0xFF161822),
                              width: 1.0,
                            ),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Channel Details
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    activeChannel.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.almondSilk,
                                      fontSize: 28,
                                      letterSpacing: -0.5,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      if (activeChannel.number > 0) ...[
                                        ChannelNumberBadge(
                                          number: activeChannel.number,
                                          fontSize: 12,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                      ],
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10121A),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                          border: Border.all(
                                            color: const Color(0xFF1E212D),
                                            width: 1,
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.fiber_manual_record,
                                              color: AppColors.lightBronze,
                                              size: 8,
                                            ),
                                            SizedBox(width: 5),
                                            Text(
                                              "LIVE",
                                              style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 11,
                                                color: AppColors.almondSilk,
                                                letterSpacing: 0.8,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (activeChannel.group.isNotEmpty) ...[
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF10121A),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: const Color(0xFF1E212D),
                                              width: 1,
                                            ),
                                          ),
                                          child: Text(
                                            activeChannel.group,
                                            style: const TextStyle(
                                              color: AppColors.lightBronze,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (_isFavorite(activeChannel)) ...[
                                        const SizedBox(width: 10),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF10121A),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: const Color(0xFF1E212D),
                                              width: 1,
                                            ),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.star_rounded,
                                                color: AppColors.lightBronze,
                                                size: 14,
                                              ),
                                              SizedBox(width: 4),
                                              Text(
                                                "Favorite",
                                                style: TextStyle(
                                                  color: AppColors.lightBronze,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 28),
                            // Channel Logo Card Preview
                            Container(
                              width: 240,
                              height: 140,
                              clipBehavior: Clip.antiAlias,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0C0E14),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFF1E212D),
                                  width: 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.5),
                                    blurRadius: 16,
                                    spreadRadius: 2,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(16.0),
                                    child: CachedNetworkImage(
                                      imageUrl: activeChannel.image,
                                      fit: BoxFit.contain,
                                      memCacheWidth: 400,
                                      fadeInDuration: const Duration(
                                        milliseconds: 150,
                                      ),
                                      placeholder: (context, url) => const Icon(
                                        Icons.tv_rounded,
                                        size: 60,
                                        color: AppColors.claySoil,
                                      ),
                                      errorWidget: (context, url, error) =>
                                          const Icon(
                                            Icons.tv_rounded,
                                            size: 60,
                                            color: AppColors.claySoil,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  // CHANNEL SEARCH BOX
                  if (displayed.isNotEmpty || _searchQuery.trim().isNotEmpty)
                    SizedBox(
                    height: 76,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24.0, 14.0, 24.0, 14.0),
                      child: Row(
                        children: [
                        Expanded(
                          child: Focus(
                            focusNode: _searchFocusNode,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              curve: Curves.easeOutCubic,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: _isSearchFocused
                                    ? [
                                        BoxShadow(
                                          color: AppColors.lightBronze
                                              .withValues(alpha: 0.25),
                                          blurRadius: 12,
                                          spreadRadius: 1,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: ExcludeFocus(
                                child: legacy.Material(
                                  type: legacy.MaterialType.transparency,
                                  child: CustomTVTextField(
                                    key: _searchFieldKey,
                                    controller: _searchController,
                                    isFocused: _isSearchFocused,
                                    hint:
                                        'Search channels by name, group, or number...',
                                    keyboardType: KeyboardType.alphabetic,
                                    textFieldType: TextFieldType.other,
                                    backgroundColor: _isSearchFocused
                                        ? const Color(0xFF141622)
                                        : const Color(0xFF0C0E14),
                                    borderColor: const Color(0xFF1E212D),
                                    focusedBorderColor: AppColors.lightBronze,
                                    borderRadius: 12,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    textStyle: const TextStyle(
                                      color: AppColors.almondSilk,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    hintStyle: TextStyle(
                                      color: AppColors.almondSilk.withValues(
                                        alpha: 0.4,
                                      ),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w400,
                                    ),
                                    prefixIcon: Padding(
                                      padding: const EdgeInsets.only(
                                        left: 14,
                                        right: 10,
                                      ),
                                      child: Icon(
                                        Icons.search_rounded,
                                        size: 20,
                                        color: _isSearchFocused
                                            ? AppColors.lightBronze
                                            : AppColors.lightBronze.withValues(
                                                alpha: 0.7,
                                              ),
                                      ),
                                    ),
                                    onFieldSubmitted: (_) {
                                      if (_displayedChannels.isNotEmpty) {
                                        _getTileFocusNode(
                                          _displayedChannels.first.id,
                                        ).requestFocus();
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_searchQuery.trim().isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10121A),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(0xFF1E212D),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              '${displayed.length}',
                              style: const TextStyle(
                                color: AppColors.lightBronze,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                        if (_searchQuery.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          _SearchClearButton(onPressed: _clearSearch),
                        ],
                        ],
                      ),
                    ),
                  ),

                  // GRID OF CHANNELS
                  Expanded(
                    key: _gridContainerKey,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24.0),
                      child: displayed.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 56,
                                    color: AppColors.claySoil.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _searchQuery.trim().isNotEmpty
                                        ? 'No channels found for "${_searchQuery.trim()}"'
                                        : 'No channels found in this category',
                                    style: const TextStyle(
                                      color: AppColors.lightBronze,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : GridView.builder(
                              controller: _scrollController,
                              // ignore: deprecated_member_use
                              cacheExtent: 800.0,
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 4,
                                    childAspectRatio: 16 / 9.5,
                                    crossAxisSpacing: 16,
                                    mainAxisSpacing: 16,
                                  ),
                              itemCount: displayed.length,
                              itemBuilder: (context, index) {
                                final channel = displayed[index];
                                final node = _getTileFocusNode(channel.id);

                                final isAutofocus =
                                    !_isSearchFocused &&
                                    (channel.id == currentChannel.id ||
                                        (index == 0 &&
                                            !displayed.any(
                                              (c) => c.id == currentChannel.id,
                                            )));

                                return ChannelGridTile(
                                  key: ValueKey(channel.id),
                                  channel: channel,
                                  focusNode: node,
                                  isFavorite: _isFavorite(channel),
                                  isPlaying: channel == currentChannel,
                                  autofocus: isAutofocus,
                                  onFocus: () {
                                    _focusedChannelNotifier.value = channel;
                                  },
                                  onTap: () {
                                    widget.onChannelSelected(
                                      channel,
                                      displayed,
                                      _selectedCategoryIndex,
                                    );
                                    setState(() {
                                      currentChannel = channel;
                                    });
                                  },
                                  onLongPress: () =>
                                      _showChannelOptionsDialog(channel),
                                  onToggleFavorite: () =>
                                      _toggleFavorite(channel),
                                );
                              },
                            ),
                    ),
                  ),
                ],
              ),
            ),
              ],
            ),
            ChannelNumberOsd(controller: _dialController),
          ],
        ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// CHANNEL GRID TILE - CRISP SOLID SURFACES & HAIRLINE EDGES
// ---------------------------------------------------------------------------
class ChannelGridTile extends StatefulWidget {
  final ChannelEntity channel;
  final FocusNode focusNode;
  final bool isFavorite;
  final bool isPlaying;
  final bool autofocus;
  final VoidCallback onFocus;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onToggleFavorite;

  const ChannelGridTile({
    super.key,
    required this.channel,
    required this.focusNode,
    required this.isFavorite,
    required this.isPlaying,
    required this.autofocus,
    required this.onFocus,
    required this.onTap,
    required this.onLongPress,
    required this.onToggleFavorite,
  });

  @override
  State<ChannelGridTile> createState() => _ChannelGridTileState();
}

class _ChannelGridTileState extends State<ChannelGridTile> {
  bool _isFocused = false;
  Timer? _longPressTimer;
  bool _isSelectPressed = false;
  bool _isLongPressTriggered = false;

  @override
  void initState() {
    super.initState();
    _isFocused = widget.focusNode.hasFocus;
    widget.focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant ChannelGridTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_handleFocusChange);
      widget.focusNode.addListener(_handleFocusChange);
      _isFocused = widget.focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    _cancelLongPress();
    widget.focusNode.removeListener(_handleFocusChange);
    super.dispose();
  }

  void _handleFocusChange() {
    final hasFocus = widget.focusNode.hasFocus;
    if (mounted && _isFocused != hasFocus) {
      setState(() {
        _isFocused = hasFocus;
      });
    }
    if (!hasFocus) {
      _cancelLongPress();
    } else {
      widget.onFocus();
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _cancelLongPress() {
    _longPressTimer?.cancel();
    _longPressTimer = null;
    _isSelectPressed = false;
    _isLongPressTriggered = false;
  }

  bool _isSelectKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.gameButtonA;
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Focus(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.keyF ||
                event.logicalKey == LogicalKeyboardKey.asterisk) {
              widget.onToggleFavorite();
              return KeyEventResult.handled;
            } else if (event.logicalKey == LogicalKeyboardKey.contextMenu ||
                event.logicalKey == LogicalKeyboardKey.keyM) {
              HapticFeedback.mediumImpact();
              widget.onLongPress();
              return KeyEventResult.handled;
            } else if (_isSelectKey(event.logicalKey)) {
              if (!_isSelectPressed) {
                _isSelectPressed = true;
                _isLongPressTriggered = false;
                _longPressTimer?.cancel();
                _longPressTimer = Timer(const Duration(milliseconds: 500), () {
                  if (mounted && widget.focusNode.hasFocus) {
                    _isLongPressTriggered = true;
                    HapticFeedback.mediumImpact();
                    widget.onLongPress();
                  }
                });
              }
              return KeyEventResult.handled;
            }
          } else if (event is KeyRepeatEvent) {
            if (_isSelectKey(event.logicalKey)) {
              return KeyEventResult.handled;
            }
          } else if (event is KeyUpEvent) {
            if (_isSelectKey(event.logicalKey)) {
              final timerWasActive = _longPressTimer?.isActive ?? false;
              _cancelLongPress();
              if (!_isLongPressTriggered && timerWasActive) {
                widget.focusNode.requestFocus();
                widget.onTap();
              }
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          onTap: () {
            widget.focusNode.requestFocus();
            widget.onTap();
          },
          onLongPress: () {
            widget.focusNode.requestFocus();
            HapticFeedback.mediumImpact();
            widget.onLongPress();
          },
          onSecondaryTap: () {
            widget.focusNode.requestFocus();
            widget.onLongPress();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            transform: Matrix4.diagonal3Values(
              _isFocused ? 1.05 : 1.0,
              _isFocused ? 1.05 : 1.0,
              1.0,
            ),
            decoration: BoxDecoration(
              color: _isFocused
                  ? const Color(0xFF141622)
                  : const Color(0xFF0C0E14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _isFocused
                    ? AppColors.lightBronze
                    : (widget.isPlaying
                          ? AppColors.lightBronze
                          : const Color(0xFF1A1C26)),
                width: _isFocused ? 2.5 : (widget.isPlaying ? 2 : 1),
              ),
              boxShadow: _isFocused
                  ? [
                      BoxShadow(
                        color: AppColors.lightBronze.withValues(alpha: 0.35),
                        blurRadius: 16,
                        spreadRadius: 1,
                      ),
                    ]
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.4),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Logo Background
                Padding(
                  padding: const EdgeInsets.all(18.0),
                  child: CachedNetworkImage(
                    imageUrl: widget.channel.image,
                    fit: BoxFit.contain,
                    memCacheWidth: 200,
                    fadeInDuration: const Duration(milliseconds: 150),
                    fadeOutDuration: const Duration(milliseconds: 100),
                    placeholder: (context, url) => const Icon(
                      Icons.tv_rounded,
                      size: 40,
                      color: AppColors.claySoil,
                    ),
                    errorWidget: (context, url, error) => const Icon(
                      Icons.tv_rounded,
                      size: 40,
                      color: AppColors.claySoil,
                    ),
                  ),
                ),
                // Gradient Overlay for text
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    gradient: LinearGradient(
                      colors: [
                        AppColors.black.withValues(alpha: 0.92),
                        Colors.transparent,
                      ],
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      stops: const [0.0, 0.48],
                    ),
                  ),
                ),
                // Title & Favorite Icon
                Positioned(
                  bottom: 8,
                  left: 10,
                  right: 10,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.channel.name,
                          style: const TextStyle(
                            color: AppColors.almondSilk,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            shadows: [
                              Shadow(
                                color: Colors.black,
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: widget.isFavorite
                            ? const Padding(
                                key: ValueKey("fav_star"),
                                padding: EdgeInsets.only(left: 4.0),
                                child: Icon(
                                  Icons.star_rounded,
                                  color: AppColors.lightBronze,
                                  size: 16,
                                ),
                              )
                            : const SizedBox.shrink(key: ValueKey("no_fav")),
                      ),
                    ],
                  ),
                ),
                // Channel Number Indicator
                if (widget.channel.number > 0)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: ChannelNumberBadge(number: widget.channel.number),
                  ),
                // Playing Indicator
                if (widget.isPlaying)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.richMahogany,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: AppColors.lightBronze,
                          width: 1,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            size: 12,
                            color: AppColors.almondSilk,
                          ),
                          SizedBox(width: 2),
                          Text(
                            "NOW",
                            style: TextStyle(
                              color: AppColors.almondSilk,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchClearButton extends StatefulWidget {
  final VoidCallback onPressed;

  const _SearchClearButton({required this.onPressed});

  @override
  State<_SearchClearButton> createState() => _SearchClearButtonState();
}

class _SearchClearButtonState extends State<_SearchClearButton> {
  bool _isFocused = false;

  bool _isSelectKey(LogicalKeyboardKey key) {
    return key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.gameButtonA;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onFocusChange: (focused) {
        if (mounted && _isFocused != focused) {
          setState(() => _isFocused = focused);
        }
      },
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent && _isSelectKey(event.logicalKey)) {
          widget.onPressed();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: _isFocused ? AppColors.lightBronze : const Color(0xFF10121A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _isFocused
                  ? AppColors.almondSilk
                  : const Color(0xFF1E212D),
              width: _isFocused ? 2.0 : 1.0,
            ),
          ),
          child: Icon(
            Icons.close_rounded,
            size: 18,
            color: _isFocused ? AppColors.black : AppColors.almondSilk,
          ),
        ),
      ),
    );
  }
}
