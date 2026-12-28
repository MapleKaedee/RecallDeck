import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'formatters.dart';

enum AppDestination { decks, cardBrowser, statistics, downloadDecks }

class RecallDeckLogo extends StatelessWidget {
  const RecallDeckLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: const Color(0xFF1E50A2),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            left: 6,
            top: 7,
            child: Transform.rotate(
              angle: -10 * math.pi / 180,
              child: Container(
                width: 20,
                height: 26,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          Positioned(
            left: 13,
            top: 7,
            child: Transform.rotate(
              angle: 6 * math.pi / 180,
              child: Container(
                width: 20,
                height: 26,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
          Positioned(
            left: 21,
            top: 21,
            child: Transform.rotate(
              angle: 6 * math.pi / 180,
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: const Color(0xFFBE3119),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RecallDeckSidebar extends StatelessWidget {
  const RecallDeckSidebar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.dueTodayCount,
    this.storageStatus = 'Stored locally · Offline ready',
    this.statusIcon = Icons.smartphone_outlined,
    this.onTapStatus,
  });

  final AppDestination selected;
  final ValueChanged<AppDestination> onSelect;
  final int dueTodayCount;
  final String storageStatus;
  final IconData statusIcon;
  final VoidCallback? onTapStatus;

  void _handleTap(BuildContext context, AppDestination destination) {
    Navigator.pop(context);
    if (destination != selected) {
      onSelect(destination);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    return Drawer(
      width: 304,
      backgroundColor: const Color(0xFFF7F5EF),
      shape: const RoundedRectangleBorder(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: const BoxDecoration(color: Color(0xFF1E50A2)),
            clipBehavior: Clip.hardEdge,
            child: Stack(
              children: [
                Positioned(
                  left: 140,
                  bottom: -18,
                  child: ExcludeSemantics(
                    child: Text(
                      '覚',
                      style: TextStyle(
                        fontSize: 176,
                        height: 1.0,
                        fontWeight: FontWeight.w400,
                        fontFamily: 'serif',
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.only(top: topPadding + 12, bottom: 27),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 12),
                        child: RecallDeckLogo(),
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'RecallDeck',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w500,
                                height: 26 / 20,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              dueTodaySummary(dueTodayCount),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w400,
                                height: 17 / 13,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _SidebarNavItem(
            itemKey: const Key('sidebar_item_decks'),
            icon: Icons.layers,
            label: 'Deck List',
            isSelected: selected == AppDestination.decks,
            onTap: () => _handleTap(context, AppDestination.decks),
          ),
          _SidebarNavItem(
            itemKey: const Key('sidebar_item_card_browser'),
            icon: Icons.search,
            label: 'Card Browser',
            isSelected: selected == AppDestination.cardBrowser,
            onTap: () => _handleTap(context, AppDestination.cardBrowser),
          ),
          _SidebarNavItem(
            itemKey: const Key('sidebar_item_statistics'),
            icon: Icons.bar_chart,
            label: 'Statistics',
            isSelected: selected == AppDestination.statistics,
            onTap: () => _handleTap(context, AppDestination.statistics),
          ),
          _SidebarNavItem(
            itemKey: const Key('sidebar_item_download_decks'),
            icon: Icons.download_outlined,
            label: 'Download Decks',
            isSelected: selected == AppDestination.downloadDecks,
            onTap: () => _handleTap(context, AppDestination.downloadDecks),
          ),
          const Spacer(),
          Container(height: 1, color: const Color(0xFFDCD8CC)),
          SafeArea(
            top: false,
            child: InkWell(
              key: const Key('sidebar_sync_status'),
              onTap: onTapStatus == null
                  ? null
                  : () {
                      Navigator.pop(context);
                      onTapStatus!();
                    },
              child: SizedBox(
                height: 51,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(
                        statusIcon,
                        size: 24,
                        color: const Color(0xFF565862),
                      ),
                      const SizedBox(width: 32),
                      Expanded(
                        child: Text(
                          storageStatus,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w400,
                            height: 18 / 13,
                            color: Color(0xFF565862),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.itemKey,
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final Key itemKey;
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final backgroundColor = isSelected
        ? const Color(0xFFDDE5F3)
        : Colors.transparent;
    final iconColor = isSelected
        ? const Color(0xFF1E50A2)
        : const Color(0xFF565862);
    final labelColor = isSelected
        ? const Color(0xFF1E50A2)
        : const Color(0xFF1B1C22);

    return Material(
      key: itemKey,
      color: backgroundColor,
      child: Semantics(
        selected: isSelected,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(icon, size: 24, color: iconColor),
                  const SizedBox(width: 32),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        height: 20 / 15,
                        color: labelColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
