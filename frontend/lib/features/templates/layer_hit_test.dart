import 'dart:math' as math;

import 'package:flutter/widgets.dart';

enum EditorLayerType { photo, image, text, cta, logo, shape, gradient }

const defaultEditorLayerTypes = [
  EditorLayerType.photo,  // Full image layer
  EditorLayerType.text,   // One text layer on top
];

EditorLayerType editorLayerTypeFromName(Object? value) =>
    EditorLayerType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => EditorLayerType.text,
    );

List<EditorLayerType> editorLayerTypesFromDesignData(Object? designData) {
  final savedLayers = designData is Map ? designData['layers'] : null;
  if (savedLayers is! List) return const [];
  return [
    for (final layer in savedLayers)
      if (layer is Map) editorLayerTypeFromName(layer['type']),
  ];
}

enum EditorToolbarKind { text, image, logo, shape }

EditorToolbarKind? editorToolbarKind(EditorLayerType type) => switch (type) {
  EditorLayerType.text || EditorLayerType.cta => EditorToolbarKind.text,
  EditorLayerType.photo || EditorLayerType.image => EditorToolbarKind.image,
  EditorLayerType.logo => EditorToolbarKind.logo,
  EditorLayerType.shape => EditorToolbarKind.shape,
  EditorLayerType.gradient => null,
};

/// True if the layer type can be selected by tapping on the canvas.
/// Photo is selectable as a fallback, but gradients are never selectable.
bool isCanvasSelectable(EditorLayerType type) =>
    type != EditorLayerType.gradient;

Offset editorCanvasPointFromViewport(
  Offset point,
  Size canvasSize,
  Offset pan,
  double zoom,
) {
  final center = Offset(canvasSize.width / 2, canvasSize.height / 2);
  return (point - center - pan) / zoom + center;
}

class EditorSessionState<T> {
  final List<T> layers = [];
  final List<({int index, T layer, String id})> _undo = [];
  String? selectedLayerId;

  void startFresh(Iterable<T> initialLayers) {
    layers
      ..clear()
      ..addAll(initialLayers);
    selectedLayerId = null;
    _undo.clear();
  }

  void selectLayer(String? id) => selectedLayerId = id;

  void addLayer(T layer, {required String id, bool select = false}) {
    layers.add(layer);
    if (select) selectedLayerId = id;
  }

  void deleteLayer(T layer, {required String id}) {
    final index = layers.indexOf(layer);
    if (index < 0) return;
    _undo.add((index: index, layer: layer, id: id));
    layers.removeAt(index);
    if (selectedLayerId == id) selectedLayerId = null;
  }

  bool undoDelete() {
    if (_undo.isEmpty) return false;
    final last = _undo.removeLast();
    layers.insert(last.index.clamp(0, layers.length), last.layer);
    selectedLayerId = last.id;
    return true;
  }
}

class EditorHitLayer {
  const EditorHitLayer({
    required this.id,
    required this.bounds,
    this.selectable = true,
    this.rotation = 0,
    this.locked = false,
    this.visible = true,
  });

  final String id;
  final Rect bounds;
  final bool selectable;
  final double rotation;
  final bool locked;
  final bool visible;
}

/// Returns the topmost visible, unlocked layer containing [point].
String? hitTestEditorLayers(
  List<EditorHitLayer> layers,
  Offset point, {
  double minTouchSize = 44,
}) {
  for (final layer in layers.reversed) {
    if (!layer.selectable || !layer.visible || layer.locked) continue;
    final center = layer.bounds.center;
    final angle = -layer.rotation * math.pi / 180;
    final delta = point - center;
    final local =
        Offset(
          delta.dx * math.cos(angle) - delta.dy * math.sin(angle),
          delta.dx * math.sin(angle) + delta.dy * math.cos(angle),
        ) +
        center;
    final touchBounds = Rect.fromCenter(
      center: center,
      width: math.max(layer.bounds.width, minTouchSize),
      height: math.max(layer.bounds.height, minTouchSize),
    );
    if (touchBounds.contains(local)) return layer.id;
  }
  return null;
}
