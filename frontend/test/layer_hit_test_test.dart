import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:social_marketing/features/templates/layer_hit_test.dart';

void main() {
  test('selects text above a full-canvas photo and gradient', () {
    const layers = [
      EditorHitLayer(
        id: 'photo',
        bounds: Rect.fromLTWH(0, 0, 300, 300),
        selectable: false,
      ),
      EditorHitLayer(
        id: 'gradient',
        bounds: Rect.fromLTWH(0, 0, 300, 300),
        selectable: false,
      ),
      EditorHitLayer(id: 'text', bounds: Rect.fromLTWH(90, 120, 100, 35)),
    ];

    expect(hitTestEditorLayers(layers, const Offset(110, 130)), 'text');
  });

  test(
    'selects two independent layers and clears selection on empty canvas',
    () {
      const layers = [
        EditorHitLayer(id: 'text', bounds: Rect.fromLTWH(10, 10, 50, 20)),
        EditorHitLayer(id: 'image', bounds: Rect.fromLTWH(180, 180, 80, 80)),
        EditorHitLayer(
          id: 'background',
          bounds: Rect.fromLTWH(0, 0, 300, 300),
          selectable: false,
        ),
      ];

      expect(hitTestEditorLayers(layers, const Offset(25, 18)), 'text');
      expect(hitTestEditorLayers(layers, const Offset(200, 200)), 'image');
      expect(hitTestEditorLayers(layers, const Offset(150, 70)), isNull);
    },
  );

  test('a new text layer stays selectable after deleting every old layer', () {
    final session = EditorSessionState<String>();
    session.startFresh(['photo', 'gradient', 'old text']);
    session.selectLayer('old text');
    session.deleteLayer('old text', id: 'old text');
    session.deleteLayer('gradient', id: 'gradient');
    session.deleteLayer('photo', id: 'photo');
    session.addLayer('new text', id: 'new text', select: true);

    expect(session.layers, ['new text']);
    expect(session.selectedLayerId, 'new text');
    expect(
      hitTestEditorLayers([
        const EditorHitLayer(
          id: 'new text',
          bounds: Rect.fromLTWH(10, 10, 60, 20),
        ),
      ], const Offset(20, 18)),
      'new text',
    );
  });

  test('opening a fresh editor session clears selection and undo history', () {
    final session = EditorSessionState<String>();
    session.startFresh(['old']);
    session.selectLayer('old');
    session.deleteLayer('old', id: 'old');
    session.startFresh(['new template']);

    expect(session.layers, ['new template']);
    expect(session.selectedLayerId, isNull);
    expect(session.undoDelete(), isFalse);
  });

  test('viewport tap coordinates invert canvas pan and zoom', () {
    expect(
      editorCanvasPointFromViewport(
        const Offset(70, 70),
        const Size(300, 300),
        const Offset(20, 0),
        2,
      ),
      const Offset(100, 110),
    );
  });

  test('default template layers retain their separate types', () {
    expect(defaultEditorLayerTypes, [
      EditorLayerType.photo,
      EditorLayerType.text,
      EditorLayerType.text,
      EditorLayerType.cta,
    ]);
  });

  test(
    'saved design data restores every typed layer, not its preview image',
    () {
      expect(
        editorLayerTypesFromDesignData({
          'layers': [
            {'type': 'photo'},
            {'type': 'gradient'},
            {'type': 'text'},
            {'type': 'shape'},
            {'type': 'image'},
          ],
        }),
        [
          EditorLayerType.photo,
          EditorLayerType.gradient,
          EditorLayerType.text,
          EditorLayerType.shape,
          EditorLayerType.image,
        ],
      );
      expect(
        editorLayerTypesFromDesignData({'preview_image': 'flattened'}),
        isEmpty,
      );
    },
  );

  test('toolbar kind follows selected layer type', () {
    expect(editorToolbarKind(EditorLayerType.text), EditorToolbarKind.text);
    expect(editorToolbarKind(EditorLayerType.image), EditorToolbarKind.image);
  });

  test(
    'skips locked or hidden selectable layers and keeps small targets usable',
    () {
      const layers = [
        EditorHitLayer(
          id: 'locked',
          bounds: Rect.fromLTWH(20, 20, 50, 20),
          locked: true,
        ),
        EditorHitLayer(
          id: 'hidden',
          bounds: Rect.fromLTWH(20, 20, 50, 20),
          visible: false,
        ),
        EditorHitLayer(id: 'tiny', bounds: Rect.fromLTWH(100, 100, 2, 2)),
      ];

      expect(hitTestEditorLayers(layers, const Offset(101, 85)), 'tiny');
      expect(hitTestEditorLayers(layers, const Offset(25, 25)), isNull);
    },
  );

  test('accounts for rotation when hit testing', () {
    const layers = [
      EditorHitLayer(
        id: 'rotated',
        bounds: Rect.fromLTWH(25, 40, 50, 20),
        rotation: 90,
      ),
    ];
    expect(hitTestEditorLayers(layers, const Offset(50, 74)), 'rotated');
  });
}
