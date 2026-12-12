import 'dart:math' as math;
import '../../shared/widgets/pk_modal.dart';

import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _recentColorsKey = 'postkit:recent_colors';

class PkColorSwatchRow extends StatelessWidget {
  const PkColorSwatchRow({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.colors,
  });

  final Color selected;
  final ValueChanged<Color> onSelected;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final color in colors)
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: _ColorDot(
              color: color,
              selected: selected == color,
              onTap: () => onSelected(color),
            ),
          ),
        _ColorDot(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          icon: Icons.add_rounded,
          onTap: () => showPkColorPickerSheet(context, selected, onSelected),
        ),
      ],
    ),
  );
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.onTap,
    this.selected = false,
    this.icon,
  });

  final Color color;
  final bool selected;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    customBorder: const CircleBorder(),
    child: Container(
      width: 34,
      height: 34,
      margin: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? Colors.white : Colors.white24,
          width: selected ? 2.5 : 1,
        ),
      ),
      child: icon == null
          ? null
          : Icon(
              icon,
              size: 20,
              color: Theme.of(context).colorScheme.onSurface,
            ),
    ),
  );
}

Future<void> showPkColorPickerSheet(
  BuildContext context,
  Color initial,
  ValueChanged<Color> onSelected,
) async {
  final prefs = await SharedPreferences.getInstance();
  final history = (prefs.getStringList(_recentColorsKey) ?? const [])
      .map((value) => int.tryParse(value))
      .whereType<int>()
      .map(Color.new)
      .toList();
  if (!context.mounted) return;
  var color = initial;
  final hexController = TextEditingController(text: colorToHex(initial));
  await showPkModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheetState) {
        final width = math.min(
          MediaQuery.sizeOf(sheetContext).width - 40,
          340.0,
        );
        return SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .9,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Choose color',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        Center(
                          child: ColorPicker(
                            pickerColor: color,
                            onColorChanged: (value) {
                              setSheetState(() => color = value);
                              onSelected(value);
                            },
                            colorPickerWidth: width,
                            pickerAreaHeightPercent: .48,
                            paletteType: PaletteType.hsvWithHue,
                            enableAlpha: true,
                            hexInputBar: true,
                            hexInputController: hexController,
                            labelTypes: const [],
                            portraitOnly: true,
                            colorHistory: history,
                            onHistoryChanged: (values) {
                              history
                                ..clear()
                                ..addAll(values);
                              prefs.setStringList(
                                _recentColorsKey,
                                values
                                    .map((value) => value.toARGB32().toString())
                                    .toList(),
                              );
                            },
                          ),
                        ),
                        if (history.isNotEmpty) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Recent',
                              style: Theme.of(
                                sheetContext,
                              ).textTheme.labelLarge,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final recent in history.take(12))
                                _ColorDot(
                                  color: recent,
                                  selected: color == recent,
                                  onTap: () {
                                    setSheetState(() {
                                      color = recent;
                                      hexController.text = colorToHex(recent);
                                    });
                                    onSelected(recent);
                                  },
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      if (!history.contains(color)) history.insert(0, color);
                      prefs.setStringList(
                        _recentColorsKey,
                        history
                            .take(12)
                            .map((value) => value.toARGB32().toString())
                            .toList(),
                      );
                      Navigator.pop(sheetContext);
                    },
                    child: const Text('Choose'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  hexController.dispose();
}
