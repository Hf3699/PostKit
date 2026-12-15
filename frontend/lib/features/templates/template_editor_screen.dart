import 'dart:convert';
import '../../shared/widgets/pk_modal.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../app/theme.dart';
import '../../services/api_client.dart';
import '../../shared/widgets/pk_color_picker.dart';
import 'package:gal/gal.dart';
import 'layer_hit_test.dart';

enum _ImageTool {
  crop,
  rotate,
  adjust,
  blur,
  mask,
  overlay,
  zoom,
  size,
  position,
  opacity,
}

enum _TextTool {
  style,
  size,
  font,
  color,
  effect,
  arrange,
  position,
  opacity,
}

enum _EditorAction { post, saveImage, saveTemplate, saveAsCopy }

enum _CanvasDockPanel { none, layouts, ratio, bgColor, fade, shapes }

class _EditorSnapshot {
  final List<_CanvasLayer> layers;
  final Color bgColor;
  final String ratio;
  final String layout;
  final String? selectedId;

  _EditorSnapshot({
    required this.layers,
    required this.bgColor,
    required this.ratio,
    required this.layout,
    required this.selectedId,
  });
}

class _CanvasLayer {
  final String id;
  final EditorLayerType type;
  double x;
  double y;
  double width;
  double height;
  String text;
  double fontSize;
  Color color;
  Color effectColor;
  Color? bgColor;
  String font;
  String textEffect; // none | shadow | stroke
  FontWeight fontWeight;
  bool italic;
  bool underline;
  bool locked;
  bool visible;
  String shapeKind;
  String? gradientKind;
  TextAlign textAlign;
  double letterSpacing;
  double lineSpacing;
  double opacity;
  double effectStrength;
  double shadowX;
  double shadowY;
  double blurSigma;
  double strokeWidth;
  Color strokeColor;
  double shadowBlur;
  Color shadowColor;
  double shadowOpacity;
  int rotation;
  Uint8List? imageBytes;
  String? imagePath;
  Rect cropRect;
  int cropRotation;
  bool cropFlipH;
  double imageZoom;
  double imageOffsetX;
  double imageOffsetY;

  // Text extensions
  String textCase; // none | upper | lower | title
  bool textBgEnabled;
  Color textBgColor;
  double textBgPadding;
  double textBgRadius;

  // Image adjustments & masks
  double brightness; // -0.5 .. 0.5
  double contrast; // 0.5 .. 1.8
  double saturation; // 0.0 .. 2.0
  double warmth; // -0.5 .. 0.5
  String filterPreset; // none | vivid | bw | warm | cool | dramatic
  double cornerRadius;
  bool circleMask;
  bool flipV;
  String imageFit; // cover | contain
  Color tintColor;
  double tintOpacity;

  // Shape & Gradient extensions
  Color? fillColor;
  Color gradientColor;

  String get gradientDirection => gradientKind ?? 'bottom';

  _CanvasLayer({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    this.width = 0.8,
    this.height = 0.4,
    this.text = '',
    this.fontSize = 22,
    this.color = const Color(0xFFF5F7FA),
    this.effectColor = Colors.black,
    this.bgColor,
    this.font = 'modern',
    this.textEffect = 'none',
    this.fontWeight = FontWeight.w700,
    this.italic = false,
    this.underline = false,
    this.locked = false,
    this.visible = true,
    this.shapeKind = 'underline',
    this.gradientKind = 'bottom',
    this.textAlign = TextAlign.left,
    this.letterSpacing = 0,
    this.lineSpacing = 1.2,
    this.opacity = 1,
    this.effectStrength = 4,
    this.shadowX = 2,
    this.shadowY = 3,
    this.blurSigma = 0,
    this.strokeWidth = 0,
    this.strokeColor = Colors.white,
    this.shadowBlur = 0,
    this.shadowColor = Colors.black,
    this.shadowOpacity = .7,
    this.rotation = 0,
    this.imageBytes,
    this.imagePath,
    this.cropRect = const Rect.fromLTWH(0, 0, 1, 1),
    this.cropRotation = 0,
    this.cropFlipH = false,
    this.imageZoom = 1,
    this.imageOffsetX = 0,
    this.imageOffsetY = 0,
    this.textCase = 'none',
    this.textBgEnabled = false,
    this.textBgColor = const Color(0xCC000000),
    this.textBgPadding = 8,
    this.textBgRadius = 8,
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.warmth = 0,
    this.filterPreset = 'none',
    this.cornerRadius = 14,
    this.circleMask = false,
    this.flipV = false,
    this.imageFit = 'cover',
    this.tintColor = const Color(0xFF000000),
    this.tintOpacity = 0,
    this.fillColor,
    this.gradientColor = Colors.black,
  });

  _CanvasLayer clone({String? newId, double? newX, double? newY}) => _CanvasLayer(
    id: newId ?? id,
    type: type,
    x: newX ?? x,
    y: newY ?? y,
    width: width,
    height: height,
    text: text,
    fontSize: fontSize,
    color: color,
    effectColor: effectColor,
    bgColor: bgColor,
    font: font,
    textEffect: textEffect,
    fontWeight: fontWeight,
    italic: italic,
    underline: underline,
    locked: locked,
    visible: visible,
    shapeKind: shapeKind,
    gradientKind: gradientKind,
    textAlign: textAlign,
    letterSpacing: letterSpacing,
    lineSpacing: lineSpacing,
    opacity: opacity,
    effectStrength: effectStrength,
    shadowX: shadowX,
    shadowY: shadowY,
    blurSigma: blurSigma,
    strokeWidth: strokeWidth,
    strokeColor: strokeColor,
    shadowBlur: shadowBlur,
    shadowColor: shadowColor,
    shadowOpacity: shadowOpacity,
    rotation: rotation,
    imageBytes: imageBytes,
    imagePath: imagePath,
    cropRect: cropRect,
    cropRotation: cropRotation,
    cropFlipH: cropFlipH,
    imageZoom: imageZoom,
    imageOffsetX: imageOffsetX,
    imageOffsetY: imageOffsetY,
    textCase: textCase,
    textBgEnabled: textBgEnabled,
    textBgColor: textBgColor,
    textBgPadding: textBgPadding,
    textBgRadius: textBgRadius,
    brightness: brightness,
    contrast: contrast,
    saturation: saturation,
    warmth: warmth,
    filterPreset: filterPreset,
    cornerRadius: cornerRadius,
    circleMask: circleMask,
    flipV: flipV,
    imageFit: imageFit,
    tintColor: tintColor,
    tintOpacity: tintOpacity,
    fillColor: fillColor,
    gradientColor: gradientColor,
  );
}

class TemplateEditorScreen extends StatefulWidget {
  final Map<String, dynamic>? template;
  const TemplateEditorScreen({super.key, this.template});

  @override
  State<TemplateEditorScreen> createState() => _TemplateEditorScreenState();
}

class _TemplateEditorScreenState extends State<TemplateEditorScreen> {
  final _api = ApiClient();
  final _canvasKey = GlobalKey();
  late final TextEditingController _nameController;

  String _ratio = 'square';
  String _layout = 'news';
  Color _bgColor = const Color(0xFF17171C);
  Color _accentColor = const Color(0xFF1DD1A1);

  final _editor = EditorSessionState<_CanvasLayer>();
  List<_CanvasLayer> get _layers => _editor.layers;
  String? get _selectedId => _editor.selectedLayerId;
  set _selectedId(String? id) {
    if (_editor.selectedLayerId == id) return;
    _editor.selectLayer(id);
    _imageTool = _ImageTool.crop;
    _textTool = _TextTool.style;
  }

  String? _activeGradientId;
  _ImageTool _imageTool = _ImageTool.crop;
  _TextTool _textTool = _TextTool.style;
  _CanvasDockPanel _activeDockPanel = _CanvasDockPanel.none;
  final TransformationController _canvasZoomController =
      TransformationController();
  double _canvasZoom = 1.0;
  Uint8List? _savedLogo;
  bool _saving = false;
  bool _downloading = false;
  bool _openingPost = false;

  // Gesture tracking for selected layer only
  Offset? _gestureFocal;
  String? _gestureHandle;
  Offset _gestureLayerCenter = Offset.zero;
  double _gestureStartDistance = 1;
  double _gestureStartAngle = 0;
  double _gestureStartWidth = 0;
  double _gestureStartHeight = 0;
  double _gestureStartFontSize = 0;
  int _gestureStartRotation = 0;

  // Snap guides
  bool _guideVertical = false;
  bool _guideHorizontal = false;

  // Delete toast (transient, one-shot)
  Timer? _deleteToastTimer;
  String? _deleteToastLayerId;
  static const _deleteToastDuration = Duration(seconds: 4);

  // Full Undo / Redo history stack
  final List<_EditorSnapshot> _undoStack = [];
  final List<_EditorSnapshot> _redoStack = [];
  bool _gestureRecorded = false;

  void _recordHistory() {
    _undoStack.add(
      _EditorSnapshot(
        layers: [for (final l in _layers) l.clone()],
        bgColor: _bgColor,
        ratio: _ratio,
        layout: _layout,
        selectedId: _selectedId,
      ),
    );
    if (_undoStack.length > 30) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(
      _EditorSnapshot(
        layers: [for (final l in _layers) l.clone()],
        bgColor: _bgColor,
        ratio: _ratio,
        layout: _layout,
        selectedId: _selectedId,
      ),
    );
    final prev = _undoStack.removeLast();
    setState(() {
      _layers
        ..clear()
        ..addAll(prev.layers.map((l) => l.clone()));
      _bgColor = prev.bgColor;
      _ratio = prev.ratio;
      _layout = prev.layout;
      _selectedId = prev.selectedId;
      _deleteToastLayerId = null;
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(
      _EditorSnapshot(
        layers: [for (final l in _layers) l.clone()],
        bgColor: _bgColor,
        ratio: _ratio,
        layout: _layout,
        selectedId: _selectedId,
      ),
    );
    final next = _redoStack.removeLast();
    setState(() {
      _layers
        ..clear()
        ..addAll(next.layers.map((l) => l.clone()));
      _bgColor = next.bgColor;
      _ratio = next.ratio;
      _layout = next.layout;
      _selectedId = next.selectedId;
      _deleteToastLayerId = null;
    });
  }

  final _ratios = [
    {'id': 'square', 'label': '1:1'},
    {'id': 'portrait', 'label': '3:4'},
    {'id': 'story', 'label': 'Insta Story'},
    {'id': 'landscape', 'label': '16:9'},
  ];

  final _layouts = [
    {'id': 'news', 'label': 'News'},
    {'id': 'center', 'label': 'Spotlight'},
    {'id': 'split', 'label': 'Split'},
    {'id': 'overlay', 'label': 'Full'},
    {'id': 'offer', 'label': 'Promo'},
  ];

  final _colors = [
    const Color(0xFFF5F7FA),
    const Color(0xFF17171C),
    const Color(0xFF0F0F12),
    const Color(0xFFF7F2E9),
    const Color(0xFF1DD1A1),
    const Color(0xFF6366F1),
    const Color(0xFFFF6B6B),
    const Color(0xFFFECA57),
    const Color(0xFF38BDF8),
  ];

  final _fonts = [
    'Roboto',
    'Impact',
    'Montserrat',
    'Oswald',
    'Playfair Display',
    'Lato',
    'Poppins',
    'Anton',
    'Merriweather',
    'Bebas Neue',
    'Open Sans',
  ];
  final _effects = ['none', 'shadow', 'stroke', 'glow'];

  int _snapRotation(double degrees) {
    final normalized = degrees % 360;
    final nearest = (normalized / 90).round() * 90;
    final delta = (normalized - nearest).abs();
    return (delta < 5 ? nearest : normalized.round()) % 360;
  }

  @override
  void initState() {
    super.initState();
    _editor.startFresh(const []);
    final t = widget.template;
    _nameController = TextEditingController(text: t?['name'] ?? 'My Template');
    _layout = (t?['base_layout'] ?? 'news').toString();
    _bgColor = _parseHex((t?['background'] ?? '#17171C').toString());
    _accentColor = _parseHex((t?['accent'] ?? '#1DD1A1').toString());
    final fgColor = _parseHex((t?['foreground'] ?? '#F5F7FA').toString());
    final font = (t?['font'] ?? 'modern').toString();

    final designData = t?['design_data'];
    if (editorLayerTypesFromDesignData(designData).isNotEmpty) {
      _ratio = (designData['ratio'] ?? 'square').toString();
      _restoreLayers(
        List<Map<String, dynamic>>.from(
          (designData['layers'] as List).map(
            (e) => Map<String, dynamic>.from(e),
          ),
        ),
      );
    } else {
      _initLayers(fgColor, font);
    }
    _canvasZoomController.addListener(_onCanvasZoomChanged);
    _loadSavedLogo();
  }

  void _onCanvasZoomChanged() {
    final scale = _canvasZoomController.value.getMaxScaleOnAxis();
    if ((scale - _canvasZoom).abs() > 0.01 && mounted) {
      setState(() => _canvasZoom = scale);
    }
  }

  void _setCanvasZoom(double targetScale) {
    final clamped = targetScale.clamp(0.6, 4.0);
    final current = _canvasZoomController.value.clone();
    final currentScale = current.getMaxScaleOnAxis();
    if (currentScale == 0) return;
    final factor = clamped / currentScale;
    final tx = current.getTranslation().x * factor;
    final ty = current.getTranslation().y * factor;
    _canvasZoomController.value = Matrix4.identity()
      ..translateByDouble(tx, ty, 0, 1)
      ..scaleByDouble(clamped, clamped, 1, 1);
  }

  void _resetCanvasZoom() {
    _canvasZoomController.value = Matrix4.identity();
  }

  void _restoreLayers(List<Map<String, dynamic>> saved) {
    _editor.startFresh(const []);
    for (final item in saved) {
      final type = editorLayerTypeFromName(item['type']);
      Uint8List? imgBytes;
      if (item['image_base64'] is String &&
          (item['image_base64'] as String).isNotEmpty) {
        try {
          imgBytes = base64Decode(item['image_base64'] as String);
        } catch (_) {}
      }
      _layers.add(
        _CanvasLayer(
          id: (item['id'] ?? 'layer_${_layers.length}').toString(),
          type: type,
          x: (item['x'] as num?)?.toDouble() ?? 0.06,
          y: (item['y'] as num?)?.toDouble() ?? 0.14,
          width: (item['width'] as num?)?.toDouble() ?? 0.8,
          height: (item['height'] as num?)?.toDouble() ?? 0.4,
          text: (item['text'] ?? '').toString(),
          fontSize: (item['fontSize'] as num?)?.toDouble() ?? 20,
          color: _parseHex((item['color'] ?? '#F5F7FA').toString()).withValues(
            alpha: ((item['color_alpha'] as num?)?.toDouble() ?? 1)
                .clamp(0, 1)
                .toDouble(),
          ),
          effectColor: _parseHex((item['effectColor'] ?? '#000000').toString())
              .withValues(
                alpha: ((item['effect_color_alpha'] as num?)?.toDouble() ?? 1)
                    .clamp(0, 1)
                    .toDouble(),
              ),
          bgColor: item['bgColor'] != null
              ? _parseHex(item['bgColor'].toString()).withValues(
                  alpha: ((item['bg_color_alpha'] as num?)?.toDouble() ?? 1)
                      .clamp(0, 1)
                      .toDouble(),
                )
              : null,
          font: (item['font'] ?? 'modern').toString(),
          textEffect: (item['textEffect'] ?? 'none').toString(),
          fontWeight: (item['bold'] ?? true) == true
              ? FontWeight.w700
              : FontWeight.w400,
          italic: item['italic'] == true,
          underline: item['underline'] == true,
          locked: item['locked'] == true,
          visible: item['visible'] != false,
          shapeKind: (item['shapeKind'] ?? 'underline').toString(),
          gradientKind: item['gradientKind']?.toString() ?? 'bottom',
          textAlign: TextAlign.values.firstWhere(
            (align) => align.name == item['textAlign'],
            orElse: () => TextAlign.left,
          ),
          letterSpacing: (item['letterSpacing'] as num?)?.toDouble() ?? 0,
          lineSpacing: (item['lineSpacing'] as num?)?.toDouble() ?? 1.2,
          opacity: ((item['opacity'] as num?)?.toDouble() ?? 1)
              .clamp(0, 1)
              .toDouble(),
          effectStrength: (item['effectStrength'] as num?)?.toDouble() ?? 4,
          blurSigma: ((item['blurSigma'] as num?)?.toDouble() ?? 0)
              .clamp(0, 20)
              .toDouble(),
          strokeWidth:
              ((item['stroke'] as Map?)?['width'] as num?)?.toDouble() ?? 0,
          strokeColor: _parseHex(
            ((item['stroke'] as Map?)?['color'] ?? '#FFFFFF').toString(),
          ),
          shadowBlur:
              ((item['shadow'] as Map?)?['blur'] as num?)?.toDouble() ?? 0,
          shadowColor: _parseHex(
            ((item['shadow'] as Map?)?['color'] ?? '#000000').toString(),
          ),
          shadowOpacity:
              ((item['shadow'] as Map?)?['opacity'] as num?)?.toDouble() ?? .7,
          shadowX:
              ((item['shadow'] as Map?)?['offset_x'] as num?)?.toDouble() ??
              (item['shadowX'] as num?)?.toDouble() ??
              2,
          shadowY:
              ((item['shadow'] as Map?)?['offset_y'] as num?)?.toDouble() ??
              (item['shadowY'] as num?)?.toDouble() ??
              3,
          rotation:
              ((((item['rotation'] as num?)?.toInt() ?? 0) / 90).round() * 90) %
              360,
          cropRect: item['crop'] is Map
              ? Rect.fromLTRB(
                  ((item['crop']['left'] as num?)?.toDouble() ?? 0).clamp(0, 1),
                  ((item['crop']['top'] as num?)?.toDouble() ?? 0).clamp(0, 1),
                  ((item['crop']['right'] as num?)?.toDouble() ?? 1).clamp(
                    0,
                    1,
                  ),
                  ((item['crop']['bottom'] as num?)?.toDouble() ?? 1).clamp(
                    0,
                    1,
                  ),
                )
              : const Rect.fromLTWH(0, 0, 1, 1),
          cropRotation: (item['crop_rotation'] as num?)?.toInt() ?? 0,
          cropFlipH: item['crop_flip_h'] == true,
          imageZoom: ((item['image_zoom'] as num?)?.toDouble() ?? 1)
              .clamp(1, 5)
              .toDouble(),
          imageOffsetX: (item['image_offset_x'] as num?)?.toDouble() ?? 0,
          imageOffsetY: (item['image_offset_y'] as num?)?.toDouble() ?? 0,
          imageBytes: imgBytes,
          textCase: (item['textCase'] ?? 'none').toString(),
          textBgEnabled: item['textBgEnabled'] == true,
          textBgColor: item['textBgColor'] != null
              ? _parseHex(item['textBgColor'].toString()).withValues(
                  alpha: ((item['textBgAlpha'] as num?)?.toDouble() ?? 0.8)
                      .clamp(0, 1)
                      .toDouble(),
                )
              : const Color(0xCC000000),
          textBgPadding: (item['textBgPadding'] as num?)?.toDouble() ?? 8,
          textBgRadius: (item['textBgRadius'] as num?)?.toDouble() ?? 8,
          brightness: ((item['brightness'] as num?)?.toDouble() ?? 0)
              .clamp(-0.5, 0.5)
              .toDouble(),
          contrast: ((item['contrast'] as num?)?.toDouble() ?? 1)
              .clamp(0.5, 1.8)
              .toDouble(),
          saturation: ((item['saturation'] as num?)?.toDouble() ?? 1)
              .clamp(0.0, 2.0)
              .toDouble(),
          warmth: ((item['warmth'] as num?)?.toDouble() ?? 0)
              .clamp(-0.5, 0.5)
              .toDouble(),
          filterPreset: (item['filterPreset'] ?? 'none').toString(),
          cornerRadius: ((item['cornerRadius'] as num?)?.toDouble() ??
                  (type == EditorLayerType.photo ? 14 : 0))
              .clamp(0, 100)
              .toDouble(),
          circleMask: item['circleMask'] == true,
          flipV: item['flipV'] == true,
          imageFit: (item['imageFit'] ??
                  (type == EditorLayerType.photo ? 'cover' : 'contain'))
              .toString(),
          tintColor: item['tintColor'] != null
              ? _parseHex(item['tintColor'].toString())
              : const Color(0xFF000000),
          tintOpacity: ((item['tintOpacity'] as num?)?.toDouble() ?? 0)
              .clamp(0, 1)
              .toDouble(),
          fillColor: item['fillColor'] != null
              ? _parseHex(item['fillColor'].toString()).withValues(
                  alpha: ((item['fillColorAlpha'] as num?)?.toDouble() ?? 1)
                      .clamp(0, 1)
                      .toDouble(),
                )
              : null,
          gradientColor: item['gradientColor'] != null
              ? _parseHex(item['gradientColor'].toString())
              : Colors.black,
        ),
      );
    }
  }

  Color _parseHex(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return const Color(0xFF17171C);
    }
  }

  String _toHex(Color c) {
    final argb = c.toARGB32();
    return '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  String _apiFont(String font) => switch (font) {
    'Impact' || 'Anton' || 'Oswald' || 'Bebas Neue' => 'impact',
    'Playfair Display' || 'Merriweather' => 'times',
    'Lato' => 'clean',
    _ => 'modern',
  };

  void _initLayers(Color fg, String font) {
    _editor.startFresh([
      _CanvasLayer(
        id: 'photo',
        type: defaultEditorLayerTypes[0],
        x: 0,
        y: 0,
        width: 1,
        height: 1,
      ),
      _CanvasLayer(
        id: 'title',
        type: defaultEditorLayerTypes[1],
        x: 0.1,
        y: 0.4,
        width: 0.8,
        text: 'Your Text Here',
        fontSize: 32,
        color: fg,
        font: font,
        fontWeight: FontWeight.w800,
      ),
    ]);
  }

  void _applyStarterLayout(String layoutId) {
    setState(() {
      _layout = layoutId;
      final photo = _layers.where((l) => l.id == 'photo').firstOrNull;
      final title = _layers.where((l) => l.id == 'title').firstOrNull;

      if (layoutId == 'overlay') {
        if (photo != null) {
          photo.x = 0;
          photo.y = 0;
          photo.width = 1.0;
          photo.height = 1.0;
        }
        if (title != null) {
          title.x = 0.07;
          title.y = 0.52;
          title.width = 0.86;
          title.color = Colors.white;
        }
      } else if (layoutId == 'split') {
        if (photo != null) {
          photo.x = 0.52;
          photo.y = 0.14;
          photo.width = 0.42;
          photo.height = 0.72;
        }
        if (title != null) {
          title.x = 0.06;
          title.y = 0.24;
          title.width = 0.42;
        }
      } else if (layoutId == 'center') {
        if (photo != null) {
          photo.x = 0.08;
          photo.y = 0.12;
          photo.width = 0.84;
          photo.height = 0.40;
        }
        if (title != null) {
          title.x = 0.10;
          title.y = 0.56;
          title.width = 0.80;
        }
      } else {
        if (photo != null) {
          photo.x = 0;
          photo.y = 0;
          photo.width = 1;
          photo.height = 1;
        }
        if (title != null) {
          title.x = 0.1;
          title.y = 0.4;
          title.width = 0.8;
        }
      }
    });
  }

  Future<void> _loadSavedLogo() async {
    try {
      final logo = await _api.getLogo();
      if (logo != null && mounted) {
        _savedLogo = logo;
        final isFresh = widget.template == null ||
            editorLayerTypesFromDesignData(widget.template?['design_data'])
                .isEmpty;
        if (isFresh) {
          _addOrUpdateLogoLayer(logo);
        }
      }
    } catch (_) {}
  }

  void _addOrUpdateLogoLayer(Uint8List bytes) {
    setState(() {
      final existing = _layers
          .where((l) => l.type == EditorLayerType.logo)
          .firstOrNull;
      if (existing != null) {
        existing.imageBytes = bytes;
      } else {
        _layers.add(
          _CanvasLayer(
            id: 'logo',
            type: EditorLayerType.logo,
            x: 0.06,
            y: 0.03,
            width: 0.16,
            height: 0.10,
            imageBytes: bytes,
          ),
        );
      }
    });
  }

  Future<void> _pickLogo() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    _savedLogo = bytes;
    _addOrUpdateLogoLayer(bytes);
    setState(() => _selectedId = 'logo');
    try {
      await _api.uploadLogo(bytes);
    } catch (_) {}
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();

    setState(() {
      final existing = _layers
          .where((l) => l.type == EditorLayerType.photo)
          .firstOrNull;
      if (existing != null) {
        existing.imageBytes = bytes;
        existing.imagePath = picked.path;
        // Reset zoom, offset, and crop on new image (BoxFit.cover handles scaling)
        existing.imageZoom = 1.0;
        existing.imageOffsetX = 0;
        existing.imageOffsetY = 0;
        existing.cropRect = const Rect.fromLTWH(0, 0, 1, 1);
        existing.cropRotation = 0;
        existing.cropFlipH = false;
        _selectedId = existing.id;
      } else {
        final newPhoto = _CanvasLayer(
          id: 'photo_${DateTime.now().millisecondsSinceEpoch}',
          type: EditorLayerType.photo,
          x: 0.06,
          y: 0.14,
          width: 0.88,
          height: 0.42,
          imageBytes: bytes,
          imagePath: picked.path,
          imageZoom: 1.0,
          imageOffsetX: 0,
          imageOffsetY: 0,
        );
        _layers.insert(0, newPhoto);
        _selectedId = newPhoto.id;
      }
    });
  }

  Future<void> _addImageLayer() async {
    final source = await showPkModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final id = 'image_${DateTime.now().millisecondsSinceEpoch}';
    _recordHistory();
    setState(() {
      _layers.add(
        _CanvasLayer(
          id: id,
          type: EditorLayerType.image,
          x: .18,
          y: .24,
          width: .56,
          height: .36,
          imageBytes: bytes,
          imagePath: picked.path,
          imageFit: 'contain',
          cornerRadius: 0,
        ),
      );
      _selectedId = id;
    });
  }

  Future<Size?> _decodeImageSize(Uint8List bytes) {
    final completer = Completer<Size?>();
    ui.decodeImageFromList(bytes, (img) {
      completer.complete(Size(img.width.toDouble(), img.height.toDouble()));
      img.dispose();
    });
    return completer.future;
  }

  Rect _fittedImageRect(Size area, Size? naturalSize, int rotation) {
    if (naturalSize == null || naturalSize.width <= 0 || naturalSize.height <= 0) {
      return Rect.fromLTWH(0, 0, area.width, area.height);
    }
    final isQuarterTurn = rotation % 180 != 0;
    final imgW = isQuarterTurn ? naturalSize.height : naturalSize.width;
    final imgH = isQuarterTurn ? naturalSize.width : naturalSize.height;
    final imgAspect = imgW / imgH;
    final areaAspect = area.width / area.height;
    double w;
    double h;
    if (imgAspect > areaAspect) {
      w = area.width;
      h = w / imgAspect;
    } else {
      h = area.height;
      w = h * imgAspect;
    }
    return Rect.fromLTWH((area.width - w) / 2, (area.height - h) / 2, w, h);
  }

  Future<void> _cropLayer(_CanvasLayer layer) async {
    if (layer.imageBytes == null) return;

    final naturalSize = await _decodeImageSize(layer.imageBytes!);
    if (!mounted) return;

    var crop = layer.cropRect;
    var rotation = layer.cropRotation;
    var flip = layer.cropFlipH;
    var selectedRatio = 'Free';

    const ratios = ['Free', '1:1', '4:5', '9:16', '16:9', 'Original'];

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => Scaffold(
          backgroundColor: const Color(0xFF0E0E0F),
          appBar: AppBar(
            backgroundColor: const Color(0xFF131314),
            leading: IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.pop(dialogContext),
            ),
            title: const Text('Crop Image'),
            actions: [
              IconButton(
                tooltip: 'Rotate 90°',
                onPressed: () => update(() {
                  rotation = (rotation + 90) % 360;
                  crop = const Rect.fromLTWH(0, 0, 1, 1);
                }),
                icon: const Icon(Icons.rotate_right_rounded),
              ),
              IconButton(
                tooltip: 'Flip Horizontal',
                onPressed: () => update(() => flip = !flip),
                icon: const Icon(Icons.flip_rounded),
              ),
              IconButton(
                tooltip: 'Reset',
                onPressed: () => update(() {
                  crop = const Rect.fromLTWH(0, 0, 1, 1);
                  rotation = 0;
                  flip = false;
                  selectedRatio = 'Free';
                }),
                icon: const Icon(Icons.restart_alt_rounded),
              ),
            ],
          ),
          body: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final area = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      final imgRect = _fittedImageRect(
                        area,
                        naturalSize,
                        rotation,
                      );

                      final cropLeft = imgRect.left + crop.left * imgRect.width;
                      final cropTop = imgRect.top + crop.top * imgRect.height;
                      final cropW = crop.width * imgRect.width;
                      final cropH = crop.height * imgRect.height;
                      final cropRight = cropLeft + cropW;
                      final cropBottom = cropTop + cropH;
                      const handleSize = 36.0;
                      const halfHandle = handleSize / 2.0;
                      const minFrac = 0.08;

                      Widget cornerHandle({
                        required double? left,
                        required double? top,
                        required double? right,
                        required double? bottom,
                        required GestureDragUpdateCallback onDrag,
                      }) {
                        return Positioned(
                          left: left,
                          top: top,
                          right: right,
                          bottom: bottom,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: onDrag,
                            child: SizedBox(
                              width: handleSize,
                              height: handleSize,
                              child: Center(
                                child: Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: const Color(0xFF6C8EEF),
                                      width: 2.5,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.45),
                                        blurRadius: 4,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      Widget edgeHandle({
                        required double? left,
                        required double? top,
                        required double? right,
                        required double? bottom,
                        required bool horizontal,
                        required GestureDragUpdateCallback onDrag,
                      }) {
                        return Positioned(
                          left: left,
                          top: top,
                          right: right,
                          bottom: bottom,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: onDrag,
                            child: SizedBox(
                              width: handleSize,
                              height: handleSize,
                              child: Center(
                                child: Container(
                                  width: horizontal ? 22 : 5,
                                  height: horizontal ? 5 : 22,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(3),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.45),
                                        blurRadius: 3,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }

                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Fitted image centered in area
                          Positioned.fromRect(
                            rect: imgRect,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: RotatedBox(
                                quarterTurns: (rotation ~/ 90) % 4,
                                child: Transform.flip(
                                  flipX: flip,
                                  child: Image.memory(layer.imageBytes!),
                                ),
                              ),
                            ),
                          ),

                          // Dark scrim outside crop box (within image rect)
                          Positioned(
                            left: imgRect.left,
                            top: imgRect.top,
                            width: imgRect.width,
                            height: (cropTop - imgRect.top).clamp(0.0, imgRect.height),
                            child: IgnorePointer(
                              child: Container(
                                color: Colors.black.withValues(alpha: 0.58),
                              ),
                            ),
                          ),
                          Positioned(
                            left: imgRect.left,
                            top: cropBottom,
                            width: imgRect.width,
                            height: (imgRect.bottom - cropBottom).clamp(0.0, imgRect.height),
                            child: IgnorePointer(
                              child: Container(
                                color: Colors.black.withValues(alpha: 0.58),
                              ),
                            ),
                          ),
                          Positioned(
                            left: imgRect.left,
                            top: cropTop,
                            width: (cropLeft - imgRect.left).clamp(0.0, imgRect.width),
                            height: cropH,
                            child: IgnorePointer(
                              child: Container(
                                color: Colors.black.withValues(alpha: 0.58),
                              ),
                            ),
                          ),
                          Positioned(
                            left: cropRight,
                            top: cropTop,
                            width: (imgRect.right - cropRight).clamp(0.0, imgRect.width),
                            height: cropH,
                            child: IgnorePointer(
                              child: Container(
                                color: Colors.black.withValues(alpha: 0.58),
                              ),
                            ),
                          ),

                          // Draggable crop box with rule-of-thirds grid
                          Positioned(
                            left: cropLeft,
                            top: cropTop,
                            width: cropW,
                            height: cropH,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanUpdate: (details) => update(() {
                                final dx = details.delta.dx / imgRect.width;
                                final dy = details.delta.dy / imgRect.height;
                                final newLeft = (crop.left + dx)
                                    .clamp(0.0, 1.0 - crop.width);
                                final newTop = (crop.top + dy)
                                    .clamp(0.0, 1.0 - crop.height);
                                crop = Rect.fromLTWH(
                                  newLeft,
                                  newTop,
                                  crop.width,
                                  crop.height,
                                );
                              }),
                              child: CustomPaint(
                                painter: _CropGridPainter(),
                              ),
                            ),
                          ),

                          // Top-left corner
                          cornerHandle(
                            left: cropLeft - halfHandle,
                            top: cropTop - halfHandle,
                            right: null,
                            bottom: null,
                            onDrag: (details) => update(() {
                              final newLeft = (crop.left +
                                      details.delta.dx / imgRect.width)
                                  .clamp(0.0, crop.right - minFrac);
                              final newTop = (crop.top +
                                      details.delta.dy / imgRect.height)
                                  .clamp(0.0, crop.bottom - minFrac);
                              crop = Rect.fromLTRB(
                                newLeft,
                                newTop,
                                crop.right,
                                crop.bottom,
                              );
                            }),
                          ),
                          // Top-right corner
                          cornerHandle(
                            left: cropRight - halfHandle,
                            top: cropTop - halfHandle,
                            right: null,
                            bottom: null,
                            onDrag: (details) => update(() {
                              final newRight = (crop.right +
                                      details.delta.dx / imgRect.width)
                                  .clamp(crop.left + minFrac, 1.0);
                              final newTop = (crop.top +
                                      details.delta.dy / imgRect.height)
                                  .clamp(0.0, crop.bottom - minFrac);
                              crop = Rect.fromLTRB(
                                crop.left,
                                newTop,
                                newRight,
                                crop.bottom,
                              );
                            }),
                          ),
                          // Bottom-left corner
                          cornerHandle(
                            left: cropLeft - halfHandle,
                            top: cropBottom - halfHandle,
                            right: null,
                            bottom: null,
                            onDrag: (details) => update(() {
                              final newLeft = (crop.left +
                                      details.delta.dx / imgRect.width)
                                  .clamp(0.0, crop.right - minFrac);
                              final newBottom = (crop.bottom +
                                      details.delta.dy / imgRect.height)
                                  .clamp(crop.top + minFrac, 1.0);
                              crop = Rect.fromLTRB(
                                newLeft,
                                crop.top,
                                crop.right,
                                newBottom,
                              );
                            }),
                          ),
                          // Bottom-right corner
                          cornerHandle(
                            left: cropRight - halfHandle,
                            top: cropBottom - halfHandle,
                            right: null,
                            bottom: null,
                            onDrag: (details) => update(() {
                              final newRight = (crop.right +
                                      details.delta.dx / imgRect.width)
                                  .clamp(crop.left + minFrac, 1.0);
                              final newBottom = (crop.bottom +
                                      details.delta.dy / imgRect.height)
                                  .clamp(crop.top + minFrac, 1.0);
                              crop = Rect.fromLTRB(
                                crop.left,
                                crop.top,
                                newRight,
                                newBottom,
                              );
                            }),
                          ),

                          // Top edge
                          edgeHandle(
                            left: cropLeft + cropW / 2 - halfHandle,
                            top: cropTop - halfHandle,
                            right: null,
                            bottom: null,
                            horizontal: true,
                            onDrag: (details) => update(() {
                              final newTop = (crop.top +
                                      details.delta.dy / imgRect.height)
                                  .clamp(0.0, crop.bottom - minFrac);
                              crop = Rect.fromLTRB(
                                crop.left,
                                newTop,
                                crop.right,
                                crop.bottom,
                              );
                            }),
                          ),
                          // Bottom edge
                          edgeHandle(
                            left: cropLeft + cropW / 2 - halfHandle,
                            top: cropBottom - halfHandle,
                            right: null,
                            bottom: null,
                            horizontal: true,
                            onDrag: (details) => update(() {
                              final newBottom = (crop.bottom +
                                      details.delta.dy / imgRect.height)
                                  .clamp(crop.top + minFrac, 1.0);
                              crop = Rect.fromLTRB(
                                crop.left,
                                crop.top,
                                crop.right,
                                newBottom,
                              );
                            }),
                          ),
                          // Left edge
                          edgeHandle(
                            left: cropLeft - halfHandle,
                            top: cropTop + cropH / 2 - halfHandle,
                            right: null,
                            bottom: null,
                            horizontal: false,
                            onDrag: (details) => update(() {
                              final newLeft = (crop.left +
                                      details.delta.dx / imgRect.width)
                                  .clamp(0.0, crop.right - minFrac);
                              crop = Rect.fromLTRB(
                                newLeft,
                                crop.top,
                                crop.right,
                                crop.bottom,
                              );
                            }),
                          ),
                          // Right edge
                          edgeHandle(
                            left: cropRight - halfHandle,
                            top: cropTop + cropH / 2 - halfHandle,
                            right: null,
                            bottom: null,
                            horizontal: false,
                            onDrag: (details) => update(() {
                              final newRight = (crop.right +
                                      details.delta.dx / imgRect.width)
                                  .clamp(crop.left + minFrac, 1.0);
                              crop = Rect.fromLTRB(
                                crop.left,
                                crop.top,
                                newRight,
                                crop.bottom,
                              );
                            }),
                          ),

                          // Aspect ratio preset strip stored in closure via Builder
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: -8,
                            child: SizedBox(
                              height: 0,
                              child: Builder(
                                builder: (_) {
                                  // no-op anchor; ratio chips are below
                                  return const SizedBox.shrink();
                                },
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Container(
                color: const Color(0xFF131314),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final ratio in ratios)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Text(ratio),
                            selected: selectedRatio == ratio,
                            onSelected: (_) => update(() {
                              selectedRatio = ratio;
                              if (ratio == 'Free' || ratio == 'Original') {
                                crop = const Rect.fromLTWH(0, 0, 1, 1);
                              } else {
                                final parts = ratio.split(':');
                                final target = double.parse(parts[0]) /
                                    double.parse(parts[1]);
                                final h = math.min(0.9, 0.9 / target);
                                final w = math.min(0.9, h * target);
                                crop = Rect.fromLTWH(
                                  (1 - w) / 2,
                                  (1 - h) / 2,
                                  w,
                                  h,
                                );
                              }
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Container(
                color: const Color(0xFF131314),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => Navigator.pop(dialogContext, {
                            'crop': crop,
                            'rotation': rotation,
                            'flip': flip,
                          }),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('Apply Crop'),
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
    );

    if (result == null || !mounted) return;
    setState(() {
      layer.cropRect = result['crop'] as Rect;
      layer.cropRotation = result['rotation'] as int;
      layer.cropFlipH = result['flip'] as bool;
    });
  }

  void _showLayers() {
    showPkModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, updateSheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * .8,
            ),
            child: ReorderableListView(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              onReorder: (oldIndex, newIndex) {
                setState(() {
                  if (newIndex > oldIndex) newIndex--;
                  final source = _layers.length - 1 - oldIndex;
                  final target = _layers.length - 1 - newIndex;
                  _layers.insert(target, _layers.removeAt(source));
                });
                updateSheet(() {});
              },
              children: [
                for (var i = _layers.length - 1; i >= 0; i--)
                  Dismissible(
                    key: ValueKey('layer_${_layers[i].id}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      color: context.pkColors.danger,
                      child: const Icon(
                        Icons.delete_outline,
                        color: Colors.white,
                      ),
                    ),
                    onDismissed: (_) {
                      _deleteLayer(_layers[i]);
                      updateSheet(() {});
                    },
                    child: ListTile(
                      title: Text(
                        _layers[i].text.isNotEmpty
                            ? _layers[i].text
                            : _layers[i].type.name,
                      ),
                      selected: _selectedId == _layers[i].id,
                      onTap: () {
                        setState(() => _selectedId = _layers[i].id);
                        Navigator.pop(ctx);
                      },
                      leading: IconButton(
                        tooltip: _layers[i].visible
                            ? 'Hide layer'
                            : 'Show layer',
                        icon: Icon(
                          _layers[i].visible
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () {
                          setState(
                            () => _layers[i].visible = !_layers[i].visible,
                          );
                          updateSheet(() {});
                        },
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: _layers[i].locked
                                ? 'Unlock layer'
                                : 'Lock layer',
                            icon: Icon(
                              _layers[i].locked ? Icons.lock : Icons.lock_open,
                            ),
                            onPressed: () {
                              setState(
                                () => _layers[i].locked = !_layers[i].locked,
                              );
                              updateSheet(() {});
                            },
                          ),
                          ReorderableDragStartListener(
                            index: _layers.length - 1 - i,
                            child: const Icon(Icons.drag_handle),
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

  void _deleteLayer(_CanvasLayer layer) {
    if (!_layers.contains(layer)) return;
    _recordHistory();
    final layerId = layer.id;
    setState(() {
      _editor.deleteLayer(layer, id: layer.id);
      _deleteToastLayerId = layerId;
    });

    // Clear any existing timer
    _deleteToastTimer?.cancel();

    // Auto-dismiss after 4 seconds
    _deleteToastTimer = Timer(_deleteToastDuration, () {
      if (mounted) {
        setState(() => _deleteToastLayerId = null);
      }
    });
  }

  void _duplicateLayer(_CanvasLayer source) {
    _recordHistory();
    final copy = source.clone(
      newId: '${source.id}_${DateTime.now().microsecondsSinceEpoch}',
      newX: (source.x + .03).clamp(-.5, 1),
      newY: (source.y + .03).clamp(-.5, 1),
    )..locked = false;
    setState(() {
      _layers.add(copy);
      _selectedId = copy.id;
    });
  }

  void _addTextLayer() {
    final id = 'text_${DateTime.now().millisecondsSinceEpoch}';
    final layer = _CanvasLayer(
      id: id,
      type: EditorLayerType.text,
      x: 0.15,
      y: 0.40,
      width: 0.70,
      text: 'Tap to edit text',
      fontSize: 20,
      color: Colors.white,
    );
    setState(() {
      _layers.add(layer);
      _selectedId = id;
    });
    _editLayerText(layer);
  }

  void _addShape(String kind) {
    _recordHistory();
    final id = 'shape_${DateTime.now().millisecondsSinceEpoch}';
    final isLine = kind == 'underline' || kind == 'line';
    setState(() {
      _layers.add(
        _CanvasLayer(
          id: id,
          type: EditorLayerType.shape,
          x: .15,
          y: .45,
          width: kind == 'circle' ? .28 : .7,
          height: isLine
              ? .03
              : kind == 'circle'
              ? .28
              : kind == 'pill'
              ? .11
              : .18,
          color: _accentColor,
          fillColor: (kind == 'rect' || kind == 'circle' || kind == 'pill')
              ? _accentColor.withValues(alpha: 0.25)
              : null,
          cornerRadius: kind == 'pill' ? 40 : 12,
          strokeWidth: 2,
          shapeKind: kind,
        ),
      );
      _selectedId = id;
    });
  }

  void _toggleGradient(String direction) {
    _recordHistory();
    setState(() {
      _selectedId = null;
      final existing = _layers
          .where(
            (l) =>
                l.type == EditorLayerType.gradient &&
                l.gradientDirection == direction,
          )
          .firstOrNull;
      if (existing != null) {
        if (_activeGradientId == existing.id) {
          _layers.remove(existing);
          _activeGradientId = null;
        } else {
          _activeGradientId = existing.id;
        }
      } else {
        final firstText = _layers.indexWhere(
          (l) =>
              l.type == EditorLayerType.text || l.type == EditorLayerType.cta,
        );
        _layers.insert(
          firstText < 0 ? _layers.length : firstText,
          _CanvasLayer(
            id: 'gradient_$direction',
            type: EditorLayerType.gradient,
            x: 0,
            y: direction == 'bottom' ? .42 : 0,
            width: 1,
            height: (direction == 'bottom' || direction == 'top') ? .58 : 1,
            gradientKind: direction,
          ),
        );
        _activeGradientId = 'gradient_$direction';
      }
    });
  }

  _CanvasLayer? get _activeGradient =>
      _layers.where((layer) => layer.id == _activeGradientId).firstOrNull;

  void _resizeGradient(_CanvasLayer gradient, double coverage) {
    setState(() {
      if (gradient.gradientDirection == 'bottom') {
        gradient.height = coverage;
        gradient.y = 1 - coverage;
      } else {
        gradient.width = coverage;
        gradient.x = gradient.gradientDirection == 'right' ? 1 - coverage : 0;
      }
    });
  }

  void _sendGradientsBehindText() {
    setState(() {
      final gradients = _layers
          .where((l) => l.type == EditorLayerType.gradient)
          .toList();
      if (gradients.isEmpty) return;
      _layers.removeWhere((l) => l.type == EditorLayerType.gradient);
      final textIndex = _layers.indexWhere(
        (layer) =>
            layer.type == EditorLayerType.text ||
            layer.type == EditorLayerType.cta,
      );
      _layers.insertAll(textIndex < 0 ? _layers.length : textIndex, gradients);
    });
  }

  void _editLayerText(_CanvasLayer layer) {
    final ctrl = TextEditingController(text: layer.text);
    showPkModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Edit text',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Enter text...'),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  setState(() => layer.text = ctrl.text);
                  Navigator.pop(ctx);
                },
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _renameTemplateSheet() {
    showPkModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Template name',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(controller: _nameController, autofocus: true),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  setState(() {});
                  Navigator.pop(ctx);
                },
                child: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  _CanvasLayer? get _selectedLayer => _selectedId == null
      ? null
      : _layers.where((l) => l.id == _selectedId).firstOrNull;

  /// Convert screen coordinates to canvas coordinates.
  /// Canvas is always at scale 1.0 and no pan; fixed view only.
  Offset _screenToCanvas(Offset point, double width, double height) => point;

  TextStyle _styleFor(_CanvasLayer layer) {
    final family =
        const {
          'modern': 'Roboto',
          'clean': 'Lato',
          'elegant': 'Playfair Display',
          'impact': 'Oswald',
          'Impact': 'Anton',
        }[layer.font] ??
        layer.font;
    return GoogleFonts.getFont(
      family,
      textStyle: TextStyle(
        fontSize: layer.fontSize,
        color: layer.color,
        fontWeight: layer.fontWeight,
        fontStyle: layer.italic ? FontStyle.italic : FontStyle.normal,
        decoration: layer.underline
            ? TextDecoration.underline
            : TextDecoration.none,
        height: layer.lineSpacing,
        letterSpacing: layer.letterSpacing,
        shadows: layer.textEffect == 'shadow'
            ? [
                Shadow(
                  color: layer.effectColor,
                  blurRadius: layer.effectStrength * 2,
                  offset: Offset(layer.shadowX, layer.shadowY),
                ),
              ]
            : layer.textEffect == 'glow'
            ? [
                Shadow(
                  color: layer.effectColor.withValues(alpha: 0.9),
                  blurRadius: layer.effectStrength * 3.5,
                ),
                Shadow(
                  color: layer.effectColor.withValues(alpha: 0.6),
                  blurRadius: layer.effectStrength * 6,
                ),
              ]
            : null,
      ),
    );
  }

  String _formattedText(_CanvasLayer layer) {
    final t = layer.text;
    return switch (layer.textCase) {
      'upper' => t.toUpperCase(),
      'lower' => t.toLowerCase(),
      'title' => t
          .split(' ')
          .map(
            (w) => w.isEmpty
                ? w
                : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}',
          )
          .join(' '),
      _ => t,
    };
  }

  List<double> _colorMatrixFor(_CanvasLayer layer) {
    double b = layer.brightness;
    double c = layer.contrast;
    double s = layer.saturation;
    double w = layer.warmth;

    switch (layer.filterPreset) {
      case 'vivid':
        c = (c * 1.15).clamp(0.5, 1.8);
        s = (s * 1.35).clamp(0.0, 2.0);
      case 'bw':
        s = 0.0;
        c = (c * 1.12).clamp(0.5, 1.8);
      case 'warm':
        w = (w + 0.16).clamp(-0.5, 0.5);
        s = (s * 1.08).clamp(0.0, 2.0);
      case 'cool':
        w = (w - 0.16).clamp(-0.5, 0.5);
      case 'dramatic':
        c = (c * 1.32).clamp(0.5, 1.8);
        s = (s * 0.85).clamp(0.0, 2.0);
        b = (b - 0.05).clamp(-0.5, 0.5);
    }

    const lumR = 0.2126;
    const lumG = 0.7152;
    const lumB = 0.0722;
    final sr = (1 - s) * lumR;
    final sg = (1 - s) * lumG;
    final sb = (1 - s) * lumB;

    final t = (1.0 - c) * 0.5 * 255.0 + b * 255.0;
    final warmShift = w * 40.0;

    return <double>[
      c * (sr + s), c * sg, c * sb, 0, t + warmShift,
      c * sr, c * (sg + s), c * sb, 0, t,
      c * sr, c * sg, c * (sb + s), 0, t - warmShift,
      0, 0, 0, 1, 0,
    ];
  }

  Rect _layerHitBounds(
    _CanvasLayer layer,
    double canvasWidth,
    double canvasHeight,
  ) {
    final left = layer.x * canvasWidth;
    final top = layer.y * canvasHeight;

    if (layer.type == EditorLayerType.text ||
        layer.type == EditorLayerType.cta) {
      // Use measured text size for accurate bounds
      final painter = TextPainter(
        text: TextSpan(text: layer.text, style: _styleFor(layer)),
        textDirection: TextDirection.ltr,
        textAlign: layer.textAlign,
      )..layout(maxWidth: layer.width * canvasWidth);

      // Height includes CTA padding
      final height = painter.height + (layer.type == EditorLayerType.cta ? 18 : 0);
      return Rect.fromLTWH(left, top, painter.width, height);
    }

    // For photo/image layers, account for zoom level
    if (layer.type == EditorLayerType.photo ||
        layer.type == EditorLayerType.image) {
      final width = layer.width * canvasWidth;
      final height = layer.height * canvasHeight;

      // When zoomed, the visible area is smaller
      if (layer.imageZoom > 1.0) {
        // Visible portion is 1/zoom of the full layer
        final visibleWidth = width / layer.imageZoom;
        final visibleHeight = height / layer.imageZoom;

        // Pan offset shifts the visible area within the layer
        final panOffsetX = layer.imageOffsetX * width;
        final panOffsetY = layer.imageOffsetY * height;

        // Calculate visible bounds centered on pan offset
        final centerX = left + width / 2 + panOffsetX;
        final centerY = top + height / 2 + panOffsetY;

        return Rect.fromCenter(
          center: Offset(centerX, centerY),
          width: visibleWidth,
          height: visibleHeight,
        );
      }

      // No zoom: use full layer bounds
      return Rect.fromLTWH(left, top, width, height);
    }

    // For other layer types, use full layer dimensions
    final width = layer.width * canvasWidth;
    final height = layer.height * canvasHeight;
    return Rect.fromLTWH(left, top, width, height);
  }

  Widget _buildStyledText(_CanvasLayer layer) {
    final style = _styleFor(layer);
    final displayText = _formattedText(layer);
    Widget child;
    if (layer.textEffect == 'stroke') {
      child = Stack(
        children: [
          Text(
            displayText,
            textAlign: layer.textAlign,
            style: style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = layer.effectStrength.clamp(1, 10)
                ..color = layer.effectColor,
            ),
          ),
          Text(displayText, style: style, textAlign: layer.textAlign),
        ],
      );
    } else {
      child = Text(displayText, style: style, textAlign: layer.textAlign);
    }
    if (layer.textBgEnabled && layer.type == EditorLayerType.text) {
      child = Container(
        padding: EdgeInsets.symmetric(
          horizontal: layer.textBgPadding,
          vertical: layer.textBgPadding * 0.55,
        ),
        decoration: BoxDecoration(
          color: layer.textBgColor,
          borderRadius: BorderRadius.circular(layer.textBgRadius),
        ),
        child: child,
      );
    }
    return child;
  }

  Future<Uint8List> _captureCanvas() async {
    await Future.delayed(const Duration(milliseconds: 50));
    final boundary =
        _canvasKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('Canvas is not ready yet.');
    final image = await boundary.toImage(pixelRatio: 3);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw StateError('Could not export this image.');
      return byteData.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _downloadImage() async {
    setState(() {
      _selectedId = null;
      _downloading = true;
    });
    try {
      final bytes = await _captureCanvas();
      await Gal.putImageBytes(
        bytes,
        name: 'postkit_${DateTime.now().millisecondsSinceEpoch}',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white),
                SizedBox(width: 10),
                Text('Image saved to your gallery'),
              ],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Could not save image: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _createPost() async {
    setState(() {
      _selectedId = null;
      _openingPost = true;
    });
    try {
      final imageBytes = await _captureCanvas();
      if (!mounted) return;
      await context.push(
        '/draft-preview',
        extra: {
          'case_type': 'B',
          'template': _layout,
          'copy': {'title': '', 'caption': ''},
          'user_image_bytes': imageBytes,
          'show_caption_prompt': true,
          'upload_image_on_post': true,
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open post editor: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingPost = false);
    }
  }

  void _handleEditorAction(_EditorAction action) {
    switch (action) {
      case _EditorAction.post:
        _createPost();
      case _EditorAction.saveImage:
        _downloadImage();
      case _EditorAction.saveTemplate:
        _save();
      case _EditorAction.saveAsCopy:
        _save(asCopy: true);
    }
  }

  Future<void> _save({bool asCopy = false}) async {
    setState(() {
      _selectedId = null;
      _saving = true;
    });
    await Future.delayed(const Duration(milliseconds: 50));
    try {
      String? previewB64;
      final boundary =
          _canvasKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 0.8);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          previewB64 = base64Encode(byteData.buffer.asUint8List());
        }
      }

      final serializedLayers = _layers
          .map(
            (l) => {
              'id': l.id,
              'type': l.type.name,
              'x': l.x,
              'y': l.y,
              'width': l.width,
              'height': l.height,
              'text': l.text,
              'fontSize': l.fontSize,
              'color': _toHex(l.color),
              'color_alpha': l.color.a,
              'effectColor': _toHex(l.effectColor),
              'effect_color_alpha': l.effectColor.a,
              if (l.bgColor case final color?) 'bgColor': _toHex(color),
              if (l.bgColor case final color?) 'bg_color_alpha': color.a,
              'font': l.font,
              'textEffect': l.textEffect,
              'bold':
                  l.fontWeight == FontWeight.w700 ||
                  l.fontWeight == FontWeight.w800,
              'italic': l.italic,
              'underline': l.underline,
              'locked': l.locked,
              'visible': l.visible,
              'textAlign': l.textAlign.name,
              'letterSpacing': l.letterSpacing,
              'lineSpacing': l.lineSpacing,
              'opacity': l.opacity,
              'effectStrength': l.effectStrength,
              'shadowX': l.shadowX,
              'shadowY': l.shadowY,
              'blurSigma': l.blurSigma,
              if (l.type == EditorLayerType.image)
                'stroke': {
                  'color': _toHex(l.strokeColor),
                  'width': l.strokeWidth,
                  'opacity': l.strokeColor.a,
                },
              if (l.type == EditorLayerType.image)
                'shadow': {
                  'color': _toHex(l.shadowColor),
                  'blur': l.shadowBlur,
                  'offset_x': l.shadowX,
                  'offset_y': l.shadowY,
                  'opacity': l.shadowOpacity * l.shadowColor.a,
                },
              'rotation': l.rotation,
              'crop': {
                'left': l.cropRect.left,
                'top': l.cropRect.top,
                'right': l.cropRect.right,
                'bottom': l.cropRect.bottom,
              },
              'crop_rotation': l.cropRotation,
              'crop_flip_h': l.cropFlipH,
              'image_zoom': l.imageZoom,
              'image_offset_x': l.imageOffsetX,
              'image_offset_y': l.imageOffsetY,
              'textCase': l.textCase,
              'textBgEnabled': l.textBgEnabled,
              'textBgColor': _toHex(l.textBgColor),
              'textBgAlpha': l.textBgColor.a,
              'textBgPadding': l.textBgPadding,
              'textBgRadius': l.textBgRadius,
              'brightness': l.brightness,
              'contrast': l.contrast,
              'saturation': l.saturation,
              'warmth': l.warmth,
              'filterPreset': l.filterPreset,
              'cornerRadius': l.cornerRadius,
              'circleMask': l.circleMask,
              'flipV': l.flipV,
              'imageFit': l.imageFit,
              'tintColor': _toHex(l.tintColor),
              'tintOpacity': l.tintOpacity,
              if (l.fillColor case final fc?) 'fillColor': _toHex(fc),
              if (l.fillColor case final fc?) 'fillColorAlpha': fc.a,
              'gradientColor': _toHex(l.gradientColor),
              if (l.type == EditorLayerType.shape) 'shapeKind': l.shapeKind,
              if (l.type == EditorLayerType.gradient)
                'gradientKind': l.gradientDirection,
              if ((l.type == EditorLayerType.photo ||
                      l.type == EditorLayerType.image) &&
                  l.imageBytes != null)
                'image_base64': base64Encode(l.imageBytes!),
            },
          )
          .toList();

      final titleLayer = _layers.where((l) => l.id == 'title').firstOrNull;
      final ctaLayer = _layers
          .where((l) => l.type == EditorLayerType.cta)
          .firstOrNull;
      final payload = <String, dynamic>{
        'name': _nameController.text.trim().isEmpty
            ? 'My Template'
            : _nameController.text.trim(),
        'base_layout': _layout,
        'background': _toHex(_bgColor),
        'foreground': _toHex(titleLayer?.color ?? const Color(0xFFF5F7FA)),
        'accent': _toHex(ctaLayer?.bgColor ?? _accentColor),
        'font': _apiFont(titleLayer?.font ?? 'modern'),
        'design_data': {
          'schema_version': 1,
          'ratio': _ratio,
          'layers': serializedLayers,
        },
      };
      if (previewB64 != null) payload['preview_image'] = previewB64;

      if (!asCopy && widget.template != null && widget.template!['id'] != null) {
        await _api.updateTemplate(widget.template!['id'] as int, payload);
      } else {
        if (asCopy &&
            widget.template != null &&
            payload['name'] == widget.template!['name']) {
          payload['name'] = '${payload['name']} (Copy)';
        }
        await _api.createTemplate(payload);
      }
      if (mounted) context.pop();
    } on DioException catch (e) {
      final detail = e.response?.data is Map
          ? (e.response?.data['detail'] ?? e.message)
          : e.message;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Save failed (${e.response?.statusCode}): $detail'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Save failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _deleteToastTimer?.cancel();
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    _nameController.dispose();
    _canvasZoomController.removeListener(_onCanvasZoomChanged);
    _canvasZoomController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedLayer;
    final c = context.pkColors;
    final ratioLabel = _ratios
        .firstWhere(
          (r) => r['id'] == _ratio,
          orElse: () => {'id': 'square', 'label': '1:1'},
        )['label']!;

    return Scaffold(
      backgroundColor: const Color(0xFF0E0E0F),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // ─── Compact Single-Row Top Bar ─────────────────────
            Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: c.background,
                border: Border(bottom: BorderSide(color: c.borderSubtle)),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => context.pop(),
                    icon: const Icon(Icons.arrow_back_rounded, size: 22),
                  ),
                  Expanded(
                    child: Center(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: _renameTemplateSheet,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: c.borderSubtle),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  _nameController.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Icon(
                                Icons.edit_outlined,
                                size: 13,
                                color: c.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Undo',
                    onPressed: _undoStack.isNotEmpty ? _undo : null,
                    icon: const Icon(Icons.undo_rounded, size: 20),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Redo',
                    onPressed: _redoStack.isNotEmpty ? _redo : null,
                    icon: const Icon(Icons.redo_rounded, size: 20),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Layers (${_layers.length})',
                    onPressed: _showLayers,
                    icon: Badge(
                      label: Text('${_layers.length}'),
                      backgroundColor: c.surfaceRaised,
                      textColor: c.textPrimary,
                      child: const Icon(Icons.layers_outlined, size: 20),
                    ),
                  ),
                  const SizedBox(width: 4),
                  PopupMenuButton<_EditorAction>(
                    tooltip: 'Post or save',
                    enabled: !_saving && !_downloading && !_openingPost,
                    onSelected: _handleEditorAction,
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: _EditorAction.post,
                        child: ListTile(
                          leading: Icon(Icons.send_rounded),
                          title: Text('Create post'),
                          dense: true,
                        ),
                      ),
                      const PopupMenuItem(
                        value: _EditorAction.saveImage,
                        child: ListTile(
                          leading: Icon(Icons.download_rounded),
                          title: Text('Save image'),
                          dense: true,
                        ),
                      ),
                      const PopupMenuItem(
                        value: _EditorAction.saveTemplate,
                        child: ListTile(
                          leading: Icon(Icons.bookmark_border_rounded),
                          title: Text('Save template'),
                          dense: true,
                        ),
                      ),
                      if (widget.template != null &&
                          widget.template!['id'] != null)
                        const PopupMenuItem(
                          value: _EditorAction.saveAsCopy,
                          child: ListTile(
                            leading: Icon(Icons.copy_all_rounded),
                            title: Text('Save as copy'),
                            dense: true,
                          ),
                        ),
                    ],
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _openingPost || _saving || _downloading
                              ? SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: c.onAccent,
                                  ),
                                )
                              : Icon(
                                  Icons.check_rounded,
                                  size: 16,
                                  color: c.onAccent,
                                ),
                          const SizedBox(width: 5),
                          Text(
                            _openingPost
                                ? 'Opening…'
                                : _saving
                                ? 'Saving…'
                                : 'Save / Post',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: c.onAccent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Icon(
                            Icons.expand_more_rounded,
                            size: 16,
                            color: c.onAccent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ─── Zoomable Studio Canvas Workspace ───────────────
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _StudioDotGridPainter()),
                  ),
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () {
                        if (_selectedId != null ||
                            _activeDockPanel != _CanvasDockPanel.none) {
                          setState(() {
                            _selectedId = null;
                            _activeDockPanel = _CanvasDockPanel.none;
                          });
                        }
                      },
                      child: InteractiveViewer(
                        transformationController: _canvasZoomController,
                        minScale: 0.6,
                        maxScale: 4.0,
                        boundaryMargin: const EdgeInsets.all(140),
                        panEnabled: selected == null,
                        scaleEnabled: selected == null,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 46, 18, 18),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final double aspect = switch (_ratio) {
                                  'portrait' => 3 / 4,
                                  'story' => 9 / 16,
                                  'landscape' => 16 / 9,
                                  _ => 1.0,
                                };
                                double w = constraints.maxWidth;
                                double h = w / aspect;
                                if (h > constraints.maxHeight) {
                                  h = constraints.maxHeight;
                                  w = h * aspect;
                                }

                                return RepaintBoundary(
                                  key: _canvasKey,
                                  child: Container(
                                    width: w,
                                    height: h,
                                    decoration: BoxDecoration(
                                      color: _bgColor,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: c.borderStrong,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black
                                              .withValues(alpha: 0.45),
                                          blurRadius: 24,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                          onTapUp: (event) {
                            final local = _screenToCanvas(
                              event.localPosition,
                              w,
                              h,
                            );
                            final hit = hitTestEditorLayers([
                              for (final candidate in _layers)
                                if (candidate.visible &&
                                    isCanvasSelectable(candidate.type))
                                  EditorHitLayer(
                                    id: candidate.id,
                                    bounds: _layerHitBounds(candidate, w, h),
                                    selectable: isCanvasSelectable(
                                      candidate.type,
                                    ),
                                    rotation: candidate.rotation.toDouble(),
                                    locked: candidate.locked,
                                  ),
                            ], local);
                            final wasSelected =
                                hit != null && hit == _selectedId;
                            if (wasSelected) {
                              final layer = _layers
                                  .where((item) => item.id == hit)
                                  .firstOrNull;
                              if (layer != null &&
                                  (layer.type == EditorLayerType.text ||
                                      layer.type == EditorLayerType.cta)) {
                                _editLayerText(layer);
                              }
                            } else {
                              setState(() => _selectedId = hit);
                            }
                          },
                          onDoubleTap: () {
                            final layer = _selectedLayer;
                            if (layer == null) return;
                            if (layer.type == EditorLayerType.text ||
                                layer.type == EditorLayerType.cta) {
                              _editLayerText(layer);
                            } else if (layer.type == EditorLayerType.photo ||
                                layer.type == EditorLayerType.image) {
                              setState(() {
                                layer.imageZoom = 1;
                                layer.imageOffsetX = 0;
                                layer.imageOffsetY = 0;
                                layer.cropRect = const Rect.fromLTWH(
                                  0,
                                  0,
                                  1,
                                  1,
                                );
                                layer.cropRotation = 0;
                                layer.cropFlipH = false;
                                layer.rotation = 0;
                              });
                            }
                          },
                          onScaleStart: (details) {
                            // Only initialize if a layer is selected
                            if (_selectedId == null) return;

                            _gestureFocal = details.focalPoint;
                            _gestureHandle = null;
                            _gestureRecorded = false;

                            final layer = _selectedLayer;
                            final box = _canvasKey.currentContext?.findRenderObject()
                                as RenderBox?;

                            if (layer != null && box != null) {
                              final point = _screenToCanvas(
                                box.globalToLocal(details.focalPoint),
                                w,
                                h,
                              );
                              final bounds = _layerHitBounds(layer, w, h);
                              _gestureLayerCenter = bounds.center;
                              _gestureStartDistance = (point - bounds.center)
                                  .distance
                                  .clamp(1, double.infinity);
                              _gestureStartAngle = math.atan2(
                                point.dy - bounds.center.dy,
                                point.dx - bounds.center.dx,
                              );
                              _gestureStartWidth = layer.width;
                              _gestureStartHeight = layer.height;
                              _gestureStartFontSize = layer.fontSize;
                              _gestureStartRotation = layer.rotation;

                              // Only match handles if not touching inner center body
                              final innerRadius = math.min(
                                    bounds.width,
                                    bounds.height,
                                  ) *
                                  0.26;
                              final insideCenter =
                                  (point - bounds.center).distance < innerRadius;

                              if (!insideCenter && bounds.inflate(24).contains(point)) {
                                if ((point -
                                            Offset(
                                              bounds.center.dx,
                                              bounds.top - 30,
                                            ))
                                        .distance <
                                    22) {
                                  _gestureHandle = 'rotate';
                                } else if ((layer.type == EditorLayerType.text ||
                                        layer.type == EditorLayerType.cta ||
                                        layer.type == EditorLayerType.shape) &&
                                    (point - bounds.centerLeft).distance < 16) {
                                  _gestureHandle = 'width_left';
                                } else if ((layer.type == EditorLayerType.text ||
                                        layer.type == EditorLayerType.cta ||
                                        layer.type == EditorLayerType.shape) &&
                                    (point - bounds.centerRight).distance < 16) {
                                  _gestureHandle = 'width_right';
                                } else if ((point - bounds.topLeft).distance < 16 ||
                                    (point - bounds.topRight).distance < 16 ||
                                    (point - bounds.bottomLeft).distance < 16 ||
                                    (point - bounds.bottomRight).distance < 16) {
                                  _gestureHandle = 'resize';
                                }
                              }
                            }
                          },
                          onScaleUpdate: (details) {
                            if (_selectedId == null) return;

                            final previous = _gestureFocal;
                            _gestureFocal = details.focalPoint;
                            if (previous == null) return;

                            final layer = _selectedLayer;
                            final box = _canvasKey.currentContext?.findRenderObject()
                                as RenderBox?;

                            if (layer == null || box == null) return;

                            if (layer.locked) return;
                            if (!_gestureRecorded) {
                              _recordHistory();
                              _gestureRecorded = true;
                            }

                            final point = _screenToCanvas(
                              box.globalToLocal(details.focalPoint),
                              w,
                              h,
                            );
                            final previousPoint = _screenToCanvas(
                              box.globalToLocal(previous),
                              w,
                              h,
                            );
                            final delta = point - previousPoint;

                            setState(() {
                              // Single-finger drag only (no resize/rotate handle, 1 pointer)
                              if (details.pointerCount == 1 &&
                                  _gestureHandle == null) {
                                // Single-finger drag: move layer or pan photo
                                if (layer.type == EditorLayerType.photo) {
                                  final maxPan = (layer.imageZoom - 1) / 2;
                                  layer.imageOffsetX =
                                      (layer.imageOffsetX + delta.dx / w).clamp(
                                        -maxPan,
                                        maxPan,
                                      );
                                  layer.imageOffsetY =
                                      (layer.imageOffsetY + delta.dy / h).clamp(
                                        -maxPan,
                                        maxPan,
                                      );
                                } else {
                                  // Free movement with minimal edge constraint
                                  // Require at least ~32dp (0.03 normalized) inside canvas
                                  layer.x = (layer.x + delta.dx / w).clamp(
                                    -0.97,
                                    1.0,
                                  );
                                  layer.y = (layer.y + delta.dy / h).clamp(
                                    -0.97,
                                    1.0,
                                  );

                                  // Snap guides (center and edges)
                                  _guideVertical =
                                      (layer.x + layer.width / 2 - .5).abs() <
                                      .025;
                                  _guideHorizontal =
                                      (layer.y + layer.height / 2 - .5).abs() <
                                      .025;
                                  if (_guideVertical) {
                                    layer.x = .5 - layer.width / 2;
                                  }
                                  if (_guideHorizontal) {
                                    layer.y = .5 - layer.height / 2;
                                  }
                                }
                                return;
                              }

                              // Side-handle width wrapping
                              if (details.pointerCount == 1 &&
                                  _gestureHandle == 'width_right') {
                                layer.width =
                                    (layer.width + delta.dx / w).clamp(0.15, 1.2);
                                return;
                              }
                              if (details.pointerCount == 1 &&
                                  _gestureHandle == 'width_left') {
                                final nextW =
                                    (layer.width - delta.dx / w).clamp(0.15, 1.2);
                                final diff = nextW - layer.width;
                                layer.x = (layer.x - diff).clamp(-0.97, 1.0);
                                layer.width = nextW;
                                return;
                              }

                              // Handle corner resize
                              if (details.pointerCount == 1 &&
                                  _gestureHandle == 'resize') {
                                final ratio =
                                    (point - _gestureLayerCenter).distance /
                                    _gestureStartDistance;
                                if (layer.type == EditorLayerType.text ||
                                    layer.type == EditorLayerType.cta) {
                                  layer.fontSize =
                                      (_gestureStartFontSize * ratio).clamp(
                                        10,
                                        96,
                                      );
                                } else {
                                  layer.width = (_gestureStartWidth * ratio)
                                      .clamp(.06, 1.5);
                                  layer.height = (_gestureStartHeight * ratio)
                                      .clamp(.06, 1.5);
                                }
                                return;
                              }

                              // Handle rotation
                              if (details.pointerCount == 1 &&
                                  _gestureHandle == 'rotate') {
                                final angle = math.atan2(
                                  point.dy - _gestureLayerCenter.dy,
                                  point.dx - _gestureLayerCenter.dx,
                                );
                                layer.rotation = _snapRotation(
                                  _gestureStartRotation +
                                      (angle - _gestureStartAngle) *
                                          180 /
                                          math.pi,
                                );
                                return;
                              }

                              // Multi-finger scale/rotate
                              // Multi-finger pinch DISABLED - use +/- buttons instead
                              if (details.pointerCount > 1) {
                                return; // Ignore all pinch gestures
                              }
                            });
                          },
                          onScaleEnd: (_) => setState(() {
                            _guideVertical = false;
                            _guideHorizontal = false;
                            _gestureFocal = null;
                          }),
                          child: Stack(
                                children: [
                                  ..._layers.map((layer) {
                                    if (!layer.visible) {
                                      return const SizedBox.shrink();
                                    }
                                    final isSelected = layer.id == _selectedId;
                                    final lx = layer.x * w;
                                    final ly = layer.y * h;
                                    final lw = layer.width * w;
                                    final lh = layer.height * h;

                                    Widget content;
                                    if (layer.type ==
                                        EditorLayerType.gradient) {
                                      final (
                                        begin,
                                        end,
                                      ) = switch (layer.gradientDirection) {
                                        'left' => (
                                          Alignment.centerLeft,
                                          Alignment.centerRight,
                                        ),
                                        'right' => (
                                          Alignment.centerRight,
                                          Alignment.centerLeft,
                                        ),
                                        'top' => (
                                          Alignment.topCenter,
                                          Alignment.bottomCenter,
                                        ),
                                        _ => (
                                          Alignment.bottomCenter,
                                          Alignment.topCenter,
                                        ),
                                      };
                                      content = Container(
                                        width: lw,
                                        height: lh,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: begin,
                                            end: end,
                                            colors: [
                                              layer.gradientColor
                                                  .withValues(alpha: 0.90),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                      );
                                    } else if (layer.type ==
                                        EditorLayerType.shape) {
                                      final shadowList =
                                          layer.textEffect == 'shadow'
                                          ? [
                                              BoxShadow(
                                                color: layer.color
                                                    .withValues(alpha: .45),
                                                blurRadius: 10,
                                              ),
                                            ]
                                          : null;
                                      content = SizedBox(
                                        width: lw,
                                        height: lh,
                                        child: (layer.shapeKind == 'underline' ||
                                                layer.shapeKind == 'line')
                                            ? Align(
                                                alignment: layer.shapeKind ==
                                                        'underline'
                                                    ? Alignment.bottomCenter
                                                    : Alignment.center,
                                                child: Container(
                                                  height: layer.strokeWidth
                                                      .clamp(2, 16),
                                                  decoration: BoxDecoration(
                                                    color: layer.color,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                    boxShadow: shadowList,
                                                  ),
                                                ),
                                              )
                                            : Container(
                                                decoration: BoxDecoration(
                                                  color: layer.fillColor ??
                                                      (layer.shapeKind ==
                                                              'arrow_box'
                                                          ? layer.color
                                                              .withValues(
                                                                alpha: .16,
                                                              )
                                                          : Colors.transparent),
                                                  shape:
                                                      layer.shapeKind == 'circle'
                                                      ? BoxShape.circle
                                                      : BoxShape.rectangle,
                                                  border: Border.all(
                                                    color: layer.color,
                                                    width:
                                                        layer.textEffect ==
                                                            'stroke'
                                                        ? 4
                                                        : layer.strokeWidth
                                                              .clamp(0, 12),
                                                  ),
                                                  borderRadius:
                                                      layer.shapeKind == 'circle'
                                                      ? null
                                                      : BorderRadius.circular(
                                                          layer.shapeKind ==
                                                                  'pill'
                                                              ? 999
                                                              : layer.cornerRadius,
                                                        ),
                                                  boxShadow: shadowList,
                                                ),
                                                child:
                                                    layer.shapeKind ==
                                                        'arrow_box'
                                                    ? Icon(
                                                        Icons.arrow_forward,
                                                        color: layer.color,
                                                      )
                                                    : null,
                                              ),
                                      );
                                    } else if (layer.type ==
                                            EditorLayerType.photo ||
                                        layer.type == EditorLayerType.image) {
                                      Widget image = layer.imageBytes == null
                                          ? const SizedBox.shrink()
                                          : SizedBox(
                                              width: lw,
                                              height: lh,
                                              child: ClipRect(
                                                child: Transform.translate(
                                                  offset: Offset(
                                                    -layer.imageOffsetX *
                                                        lw *
                                                        2,
                                                    -layer.imageOffsetY *
                                                        lh *
                                                        2,
                                                  ),
                                                  child: Transform.scale(
                                                    scale:
                                                        layer.type ==
                                                            EditorLayerType
                                                                .photo
                                                        ? layer.imageZoom
                                                        : 1,
                                                    child: SizedBox(
                                                      width: lw,
                                                      height: lh,
                                                      child: ClipRect(
                                                        child: OverflowBox(
                                                          alignment:
                                                              Alignment.topLeft,
                                                          minWidth: 0,
                                                          maxWidth:
                                                              double.infinity,
                                                          minHeight: 0,
                                                          maxHeight:
                                                              double.infinity,
                                                          child:
                                                              Transform.translate(
                                                            offset: Offset(
                                                              -layer.cropRect
                                                                      .left *
                                                                  (lw /
                                                                      layer
                                                                          .cropRect
                                                                          .width),
                                                              -layer.cropRect
                                                                      .top *
                                                                  (lh /
                                                                      layer
                                                                          .cropRect
                                                                          .height),
                                                            ),
                                                            child: SizedBox(
                                                              width: lw /
                                                                  layer.cropRect
                                                                      .width,
                                                              height: lh /
                                                                  layer.cropRect
                                                                      .height,
                                                              child: RotatedBox(
                                                                quarterTurns:
                                                                    (layer.cropRotation ~/
                                                                        90) %
                                                                    4,
                                                                child: Transform
                                                                    .flip(
                                                                  flipX: layer
                                                                      .cropFlipH,
                                                                  flipY: layer
                                                                      .flipV,
                                                                  child: ColorFiltered(
                                                                    colorFilter: ColorFilter.matrix(
                                                                      _colorMatrixFor(
                                                                        layer,
                                                                      ),
                                                                    ),
                                                                    child: Image
                                                                        .memory(
                                                                      layer
                                                                          .imageBytes!,
                                                                      fit: layer.imageFit ==
                                                                              'contain'
                                                                          ? BoxFit
                                                                              .contain
                                                                          : BoxFit
                                                                              .cover,
                                                                      errorBuilder: (
                                                                        _,
                                                                        _,
                                                                        _,
                                                                      ) =>
                                                                          const Center(
                                                                        child:
                                                                            Icon(
                                                                          Icons
                                                                              .photo_outlined,
                                                                          size:
                                                                              36,
                                                                          color: Colors
                                                                              .white54,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                      if (layer.rotation != 0) {
                                        image = Transform.rotate(
                                          angle: layer.rotation * math.pi / 180,
                                          child: image,
                                        );
                                      }
                                      if (layer.blurSigma > 0) {
                                        image = ImageFiltered(
                                          imageFilter: ui.ImageFilter.blur(
                                            sigmaX: layer.blurSigma,
                                            sigmaY: layer.blurSigma,
                                          ),
                                          child: image,
                                        );
                                      }
                                      if (layer.tintOpacity > 0) {
                                        image = Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            image,
                                            IgnorePointer(
                                              child: Container(
                                                color: layer.tintColor
                                                    .withValues(
                                                      alpha: layer.tintOpacity,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        );
                                      }
                                      content = Container(
                                        width: lw,
                                        height: lh,
                                        decoration: BoxDecoration(
                                          // Only show background for photo layers (bg images)
                                          // Image layers show just the image, no background
                                          color: layer.type == EditorLayerType.photo
                                              ? const Color(0xFF334155)
                                              : Colors.transparent,
                                          shape: layer.circleMask
                                              ? BoxShape.circle
                                              : BoxShape.rectangle,
                                          borderRadius: layer.circleMask
                                              ? null
                                              : BorderRadius.circular(
                                                  layer.cornerRadius,
                                                ),
                                          border:
                                              layer.type ==
                                                      EditorLayerType.image &&
                                                  layer.strokeWidth > 0
                                              ? Border.all(
                                                  color: layer.strokeColor,
                                                  width: layer.strokeWidth,
                                                )
                                              : null,
                                          boxShadow:
                                              layer.type ==
                                                      EditorLayerType.image &&
                                                  layer.shadowBlur > 0
                                              ? [
                                                  BoxShadow(
                                                    color: layer.shadowColor
                                                        .withValues(
                                                          alpha:
                                                              layer
                                                                  .shadowOpacity *
                                                              layer
                                                                  .shadowColor
                                                                  .a,
                                                        ),
                                                    blurRadius:
                                                        layer.shadowBlur,
                                                    offset: Offset(
                                                      layer.shadowX,
                                                      layer.shadowY,
                                                    ),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: layer.imageBytes != null
                                            ? image
                                            : const Center(
                                                child: Icon(
                                                  Icons.photo_outlined,
                                                  size: 36,
                                                  color: Colors.white54,
                                                ),
                                              ),
                                      );
                                    } else if (layer.type ==
                                        EditorLayerType.logo) {
                                      content = SizedBox(
                                        width: lw,
                                        height: lh,
                                        child: layer.imageBytes != null
                                            ? Image.memory(
                                                layer.imageBytes!,
                                                fit: BoxFit.contain,
                                              )
                                            : const SizedBox.shrink(),
                                      );
                                    } else if (layer.type ==
                                        EditorLayerType.cta) {
                                      content = Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 18,
                                          vertical: 9,
                                        ),
                                        decoration: BoxDecoration(
                                          color: layer.bgColor ?? _accentColor,
                                          borderRadius: BorderRadius.circular(
                                            24,
                                          ),
                                        ),
                                        child: _buildStyledText(layer),
                                      );
                                    } else {
                                      content = SizedBox(
                                        width: lw,
                                        child: _buildStyledText(layer),
                                      );
                                    }

                                    if (layer.type ==
                                        EditorLayerType.gradient) {
                                      return Positioned(
                                        left: lx,
                                        top: ly,
                                        child: IgnorePointer(child: content),
                                      );
                                    }

                                    content = Opacity(
                                      opacity: layer.opacity.clamp(0, 1),
                                      child:
                                          (layer.rotation != 0 &&
                                              layer.type !=
                                                  EditorLayerType.photo &&
                                              layer.type !=
                                                  EditorLayerType.image)
                                          ? Transform.rotate(
                                              angle:
                                                  layer.rotation *
                                                  math.pi /
                                                  180,
                                              child: content,
                                            )
                                          : content,
                                    );

                                    return Positioned(
                                      left: lx,
                                      top: ly,
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Container(
                                            decoration: isSelected
                                                ? BoxDecoration(
                                                    border: Border.all(
                                                      color: context
                                                          .pkColors
                                                          .accent,
                                                      width: 1.5,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  )
                                                : null,
                                            child: content,
                                          ),
                                          if (isSelected) ...[
                                            for (final alignment in const [
                                              Alignment.topLeft,
                                              Alignment.topRight,
                                              Alignment.bottomLeft,
                                              Alignment.bottomRight,
                                            ])
                                              Align(
                                                alignment: alignment,
                                                child: IgnorePointer(
                                                  child: Transform.translate(
                                                    offset: Offset(
                                                      alignment.x * 6,
                                                      alignment.y * 6,
                                                    ),
                                                    child: Container(
                                                      width: 12,
                                                      height: 12,
                                                      decoration: BoxDecoration(
                                                        color: context
                                                            .pkColors
                                                            .accent,
                                                        shape: BoxShape.circle,
                                                        border: Border.all(
                                                          color: Colors.white,
                                                          width: 1,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              if (layer.type ==
                                                      EditorLayerType.text ||
                                                  layer.type ==
                                                      EditorLayerType.cta ||
                                                  layer.type ==
                                                      EditorLayerType.shape)
                                                for (final side in const [
                                                  Alignment.centerLeft,
                                                  Alignment.centerRight,
                                                ])
                                                  Align(
                                                    alignment: side,
                                                    child: IgnorePointer(
                                                      child: Transform.translate(
                                                        offset: Offset(
                                                          side.x * 4,
                                                          0,
                                                        ),
                                                        child: Container(
                                                          width: 5,
                                                          height: 20,
                                                          decoration: BoxDecoration(
                                                            color: Colors.white,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  4,
                                                                ),
                                                            border: Border.all(
                                                              color: context
                                                                  .pkColors
                                                                  .accent,
                                                              width: 1.2,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                            const Positioned(
                                              left: 0,
                                              right: 0,
                                              top: -34,
                                              child: IgnorePointer(
                                                child: Icon(
                                                  Icons.rotate_90_degrees_ccw,
                                                  size: 20,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  }),
                                  if (_guideVertical || _guideHorizontal)
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: CustomPaint(
                                          painter: _AlignmentGuidePainter(
                                            vertical: _guideVertical,
                                            horizontal: _guideHorizontal,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
                    ),
                  ),
                  // Top-left floating Ratio badge
                  Positioned(
                    left: 12,
                    top: 10,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => setState(() {
                        _selectedId = null;
                        _activeDockPanel =
                            _activeDockPanel == _CanvasDockPanel.ratio
                            ? _CanvasDockPanel.none
                            : _CanvasDockPanel.ratio;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: c.surface.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: c.borderSubtle),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.aspect_ratio_rounded,
                              size: 14,
                              color: c.accent,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              ratioLabel,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: c.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Top-right floating Canvas Zoom pill (- 100% + | Fit)
                  Positioned(
                    right: 12,
                    top: 10,
                    child: Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: c.surface.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: c.borderSubtle),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _setCanvasZoom(_canvasZoom / 1.25),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Icon(
                                Icons.remove_rounded,
                                size: 15,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                          Text(
                            '${(_canvasZoom * 100).round()}%',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _setCanvasZoom(_canvasZoom * 1.25),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Icon(
                                Icons.add_rounded,
                                size: 15,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 14,
                            color: c.borderSubtle,
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: _resetCanvasZoom,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 4,
                              ),
                              child: Text(
                                'Fit',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: (_canvasZoom - 1.0).abs() > 0.03
                                      ? c.accent
                                      : c.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Floating Undo Delete Pill
                  if (_deleteToastLayerId != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 12,
                      child: Center(
                        child: Material(
                          color: c.surfaceRaised,
                          borderRadius: BorderRadius.circular(24),
                          elevation: 4,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Layer deleted',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: c.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                GestureDetector(
                                  onTap: () => setState(() {
                                    _editor.undoDelete();
                                    _deleteToastLayerId = null;
                                  }),
                                  child: Text(
                                    'Undo',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: c.accent,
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
            ),

            // ─── PicsArt + Canva Bottom Dock & Contextual Panel ─
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: c.surface,
                  border: Border(top: BorderSide(color: c.borderSubtle)),
                ),
                child: selected != null
                    ? _buildLayerToolbar(selected)
                    : _buildCanvasToolbar(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvasToolbar() {
    final c = context.pkColors;
    final activeGradient = _activeGradient;
    final hasBgPhoto = _layers.any((l) => l.type == EditorLayerType.photo);

    void togglePanel(_CanvasDockPanel panel) {
      setState(() {
        _activeDockPanel =
            _activeDockPanel == panel ? _CanvasDockPanel.none : panel;
      });
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_activeDockPanel != _CanvasDockPanel.none)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: c.background.withValues(alpha: 0.65),
              border: Border(bottom: BorderSide(color: c.borderSubtle)),
            ),
            child: switch (_activeDockPanel) {
              _CanvasDockPanel.layouts => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _layouts.map((l) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(l['label']!),
                        selected: _layout == l['id'],
                        onSelected: (_) => _applyStarterLayout(l['id']!),
                      ),
                    );
                  }).toList(),
                ),
              ),
              _CanvasDockPanel.ratio => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _ratios.map((r) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(r['label']!),
                        selected: _ratio == r['id'],
                        onSelected: (_) => setState(() => _ratio = r['id']!),
                      ),
                    );
                  }).toList(),
                ),
              ),
              _CanvasDockPanel.bgColor => _colorOptions(
                _bgColor,
                (color) => setState(() => _bgColor = color),
              ),
              _CanvasDockPanel.fade => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (direction, label) in [
                          ('bottom', 'Bottom'),
                          ('top', 'Top'),
                          ('left', 'Left'),
                          ('right', 'Right'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              visualDensity: VisualDensity.compact,
                              avatar: const Icon(Icons.gradient_rounded, size: 16),
                              label: Text(label),
                              selected: _layers.any(
                                (l) =>
                                    l.type == EditorLayerType.gradient &&
                                    l.gradientDirection == direction,
                              ),
                              onSelected: (_) => _toggleGradient(direction),
                            ),
                          ),
                        if (_layers.any((l) => l.type == EditorLayerType.gradient))
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(
                              Icons.flip_to_back_rounded,
                              size: 16,
                            ),
                            label: const Text('Behind text'),
                            onPressed: _sendGradientsBehindText,
                          ),
                      ],
                    ),
                  ),
                  if (activeGradient != null) ...[
                    const SizedBox(height: 6),
                    _LabeledRow(
                      label: 'Color',
                      child: _colorOptions(
                        activeGradient.gradientColor,
                        (color) => setState(
                          () => activeGradient.gradientColor = color,
                        ),
                      ),
                    ),
                    _sliderRow(
                      label: 'Fade size',
                      value:
                          ((activeGradient.gradientDirection == 'bottom' ||
                                      activeGradient.gradientDirection == 'top')
                                  ? activeGradient.height
                                  : activeGradient.width)
                              .clamp(.18, 1),
                      min: .18,
                      max: 1,
                      valueText:
                          '${(((activeGradient.gradientDirection == 'bottom' || activeGradient.gradientDirection == 'top') ? activeGradient.height : activeGradient.width) * 100).round()}%',
                      onChanged: (value) =>
                          _resizeGradient(activeGradient, value),
                    ),
                  ],
                ],
              ),
              _CanvasDockPanel.shapes => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (kind, icon, label) in [
                      ('rect', Icons.crop_square_rounded, 'Rectangle'),
                      ('circle', Icons.circle_outlined, 'Circle'),
                      ('pill', Icons.rounded_corner_rounded, 'Pill'),
                      ('line', Icons.remove_rounded, 'Line'),
                      ('underline', Icons.horizontal_rule_rounded, 'Underline'),
                      ('arrow_box', Icons.arrow_forward_rounded, 'Arrow box'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(icon, size: 16),
                          label: Text(label),
                          onPressed: () => _addShape(kind),
                        ),
                      ),
                  ],
                ),
              ),
              _CanvasDockPanel.none => const SizedBox.shrink(),
            },
          ),
        SizedBox(
          height: 70,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            children: [
              _DockToolButton(
                icon: Icons.wallpaper_rounded,
                label: hasBgPhoto ? 'Change BG' : 'Add BG',
                highlighted: true,
                onTap: _pickPhoto,
              ),
              _DockToolButton(
                icon: Icons.text_fields_rounded,
                label: '+ Text',
                onTap: _addTextLayer,
              ),
              _DockToolButton(
                icon: Icons.add_photo_alternate_outlined,
                label: '+ Image',
                onTap: _addImageLayer,
              ),
              _DockToolButton(
                icon: Icons.dashboard_customize_outlined,
                label: 'Layouts',
                selected: _activeDockPanel == _CanvasDockPanel.layouts,
                onTap: () => togglePanel(_CanvasDockPanel.layouts),
              ),
              _DockToolButton(
                icon: Icons.aspect_ratio_rounded,
                label: 'Ratio',
                selected: _activeDockPanel == _CanvasDockPanel.ratio,
                onTap: () => togglePanel(_CanvasDockPanel.ratio),
              ),
              _DockToolButton(
                icon: Icons.palette_outlined,
                label: 'BG Color',
                selected: _activeDockPanel == _CanvasDockPanel.bgColor,
                onTap: () => togglePanel(_CanvasDockPanel.bgColor),
              ),
              _DockToolButton(
                icon: Icons.gradient_rounded,
                label: 'Fade',
                selected: _activeDockPanel == _CanvasDockPanel.fade,
                onTap: () => togglePanel(_CanvasDockPanel.fade),
              ),
              _DockToolButton(
                icon: Icons.category_outlined,
                label: 'Shapes',
                selected: _activeDockPanel == _CanvasDockPanel.shapes,
                onTap: () => togglePanel(_CanvasDockPanel.shapes),
              ),
              _DockToolButton(
                icon: Icons.verified_outlined,
                label: _savedLogo == null ? '+ Logo' : 'Logo',
                onTap: _pickLogo,
              ),
              _DockToolButton(
                icon: Icons.layers_outlined,
                label: 'Layers',
                onTap: _showLayers,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _colorOptions(Color selected, ValueChanged<Color> onSelect) =>
      PkColorSwatchRow(
        selected: selected,
        onSelected: onSelect,
        colors: _colors,
      );

  Widget _sliderRow({
    required String label,
    required double value,
    required double min,
    required double max,
    required ValueChanged<double> onChanged,
    String? valueText,
  }) => Row(
    children: [
      SizedBox(
        width: 78,
        child: Text(
          label,
          style: TextStyle(fontSize: 12, color: context.pkColors.textSecondary),
        ),
      ),
      Expanded(
        child: Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ),
      SizedBox(
        width: 34,
        child: Text(
          valueText ?? value.toStringAsFixed(1),
          textAlign: TextAlign.end,
          style: TextStyle(fontSize: 12, color: context.pkColors.textSecondary),
        ),
      ),
    ],
  );

  Widget _buildLayerToolbar(_CanvasLayer layer) {
    final c = context.pkColors;
    final toolbarKind = editorToolbarKind(layer.type);
    final isText = toolbarKind == EditorToolbarKind.text;
    final isPhotoOrImage =
        layer.type == EditorLayerType.photo ||
        layer.type == EditorLayerType.image;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ─── Layer Action Header ─────────────────────────────
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.borderSubtle)),
          ),
          child: Row(
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: () => setState(() => _selectedId = null),
                icon: const Icon(Icons.arrow_back_rounded, size: 17),
                label: const Text('Tools', style: TextStyle(fontSize: 12.5)),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  switch (layer.type) {
                    EditorLayerType.photo => 'BG Photo',
                    EditorLayerType.image => 'Image',
                    EditorLayerType.cta => 'CTA Button',
                    EditorLayerType.text => 'Text',
                    EditorLayerType.logo => 'Logo',
                    EditorLayerType.shape => 'Shape',
                    EditorLayerType.gradient => 'Fade',
                  },
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Duplicate',
                onPressed: () => _duplicateLayer(layer),
                icon: const Icon(Icons.copy_outlined, size: 19),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: layer.locked ? 'Unlock' : 'Lock',
                onPressed: () => setState(() => layer.locked = !layer.locked),
                icon: Icon(
                  layer.locked ? Icons.lock : Icons.lock_open,
                  size: 19,
                  color: layer.locked ? c.accent : null,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Send backward',
                onPressed: () => setState(() {
                  final index = _layers.indexOf(layer);
                  if (index > 0) {
                    _layers.removeAt(index);
                    _layers.insert(index - 1, layer);
                  }
                }),
                icon: const Icon(Icons.flip_to_back_outlined, size: 19),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Bring forward',
                onPressed: () => setState(() {
                  final index = _layers.indexOf(layer);
                  if (index >= 0 && index < _layers.length - 1) {
                    _layers.removeAt(index);
                    _layers.insert(index + 1, layer);
                  }
                }),
                icon: const Icon(Icons.flip_to_front_outlined, size: 19),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Delete',
                onPressed: () => _deleteLayer(layer),
                icon: Icon(Icons.delete_outline, size: 19, color: c.danger),
              ),
            ],
          ),
        ),

        // ─── Active Sub-Tool Controls (Compact) ──────────────
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .20,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((isText && _textTool == _TextTool.opacity) ||
                    layer.type == EditorLayerType.shape ||
                    layer.type == EditorLayerType.logo ||
                    (isPhotoOrImage && _imageTool == _ImageTool.opacity))
                  _sliderRow(
                    label: 'Opacity',
                    value: layer.opacity,
                    min: 0,
                    max: 1,
                    valueText: '${(layer.opacity * 100).round()}%',
                    onChanged: (value) => setState(() => layer.opacity = value),
                  ),

                if (layer.type == EditorLayerType.logo)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: ActionChip(
                      visualDensity: VisualDensity.compact,
                      avatar: const Icon(Icons.verified_outlined, size: 16),
                      label: const Text('Change logo'),
                      onPressed: _pickLogo,
                    ),
                  ),

                if (isText) ...[
                  if (_textTool == _TextTool.style) ...[
                    _LabeledRow(
                      label: 'Style',
                      child: Wrap(
                        spacing: 6,
                        children: [
                          FilterChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Bold'),
                            selected: layer.fontWeight != FontWeight.w400,
                            onSelected: (v) => setState(
                              () => layer.fontWeight = v
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          FilterChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Italic'),
                            selected: layer.italic,
                            onSelected: (v) => setState(() => layer.italic = v),
                          ),
                          FilterChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Underline'),
                            selected: layer.underline,
                            onSelected: (v) =>
                                setState(() => layer.underline = v),
                          ),
                        ],
                      ),
                    ),
                    _LabeledRow(
                      label: 'Case',
                      child: Row(
                        children: [
                          for (final (mode, label) in [
                            ('none', 'Aa'),
                            ('upper', 'AA'),
                            ('lower', 'ab'),
                            ('title', 'Title'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(label),
                                selected: layer.textCase == mode,
                                onSelected: (_) =>
                                    setState(() => layer.textCase = mode),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (layer.type == EditorLayerType.text) ...[
                      _LabeledRow(
                        label: 'Highlight',
                        child: Switch(
                          value: layer.textBgEnabled,
                          onChanged: (v) =>
                              setState(() => layer.textBgEnabled = v),
                        ),
                      ),
                      if (layer.textBgEnabled) ...[
                        _LabeledRow(
                          label: 'Box Color',
                          child: _colorOptions(
                            layer.textBgColor,
                            (col) => setState(
                              () => layer.textBgColor =
                                  col.withValues(alpha: 0.82),
                            ),
                          ),
                        ),
                        _sliderRow(
                          label: 'Radius',
                          value: layer.textBgRadius,
                          min: 0,
                          max: 24,
                          valueText: '${layer.textBgRadius.round()}',
                          onChanged: (v) =>
                              setState(() => layer.textBgRadius = v),
                        ),
                      ],
                    ],
                  ],
                  if (_textTool == _TextTool.arrange) ...[
                    _LabeledRow(
                      label: 'Align',
                      child: Wrap(
                        spacing: 6,
                        children: [
                          for (final (align, label) in [
                            (TextAlign.left, 'Left'),
                            (TextAlign.center, 'Center'),
                            (TextAlign.right, 'Right'),
                          ])
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(label),
                              selected: layer.textAlign == align,
                              onSelected: (_) =>
                                  setState(() => layer.textAlign = align),
                            ),
                        ],
                      ),
                    ),
                    _sliderRow(
                      label: 'Letter',
                      value: layer.letterSpacing,
                      min: -2.0,
                      max: 10.0,
                      valueText: layer.letterSpacing.toStringAsFixed(0),
                      onChanged: (v) => setState(() => layer.letterSpacing = v),
                    ),
                    _sliderRow(
                      label: 'Line',
                      value: layer.lineSpacing,
                      min: 0.8,
                      max: 2.2,
                      valueText: layer.lineSpacing.toStringAsFixed(1),
                      onChanged: (v) => setState(() => layer.lineSpacing = v),
                    ),
                  ],
                  if (_textTool == _TextTool.size)
                    _sliderRow(
                      label: 'Size',
                      value: layer.fontSize.clamp(10, 56),
                      min: 10,
                      max: 56,
                      valueText: '${layer.fontSize.round()}',
                      onChanged: (v) => setState(() => layer.fontSize = v),
                    ),
                  if (_textTool == _TextTool.font)
                    _LabeledRow(
                      label: 'Font',
                      child: Row(
                        children: _fonts.map((f) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(f),
                              selected: layer.font == f,
                              onSelected: (_) => setState(() => layer.font = f),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  if (_textTool == _TextTool.effect) ...[
                    _LabeledRow(
                      label: 'Effect',
                      child: Row(
                        children: _effects.map((fx) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                fx[0].toUpperCase() + fx.substring(1),
                              ),
                              selected: layer.textEffect == fx,
                              onSelected: (_) =>
                                  setState(() => layer.textEffect = fx),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    if (layer.textEffect != 'none') ...[
                      _LabeledRow(
                        label: 'Color',
                        child: _colorOptions(
                          layer.effectColor,
                          (color) => setState(() => layer.effectColor = color),
                        ),
                      ),
                      _sliderRow(
                        label: 'Strength',
                        value: layer.effectStrength,
                        min: 1,
                        max: 10,
                        onChanged: (value) =>
                            setState(() => layer.effectStrength = value),
                      ),
                      if (layer.textEffect == 'shadow') ...[
                        _sliderRow(
                          label: 'Shadow X',
                          value: layer.shadowX,
                          min: -12,
                          max: 12,
                          onChanged: (value) =>
                              setState(() => layer.shadowX = value),
                        ),
                        _sliderRow(
                          label: 'Shadow Y',
                          value: layer.shadowY,
                          min: -12,
                          max: 12,
                          onChanged: (value) =>
                              setState(() => layer.shadowY = value),
                        ),
                      ],
                    ],
                  ],
                  if (_textTool == _TextTool.color) ...[
                    _LabeledRow(
                      label: 'Text',
                      child: _colorOptions(
                        layer.color,
                        (color) => setState(() => layer.color = color),
                      ),
                    ),
                    if (layer.type == EditorLayerType.cta) ...[
                      const SizedBox(height: 6),
                      _LabeledRow(
                        label: 'Box',
                        child: _colorOptions(
                          layer.bgColor ?? _accentColor,
                          (color) => setState(() => layer.bgColor = color),
                        ),
                      ),
                    ],
                  ],
                  if (_textTool == _TextTool.position)
                    _buildPositionControls(layer),
                ] else if (isPhotoOrImage) ...[
                  if (_imageTool == _ImageTool.adjust) ...[
                    _LabeledRow(
                      label: 'Filter',
                      child: Row(
                        children: [
                          for (final (preset, label) in [
                            ('none', 'Original'),
                            ('vivid', 'Vivid'),
                            ('bw', 'B&W'),
                            ('warm', 'Warm'),
                            ('cool', 'Cool'),
                            ('dramatic', 'Dramatic'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(label),
                                selected: layer.filterPreset == preset,
                                onSelected: (_) => setState(
                                  () => layer.filterPreset = preset,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _sliderRow(
                      label: 'Bright',
                      value: layer.brightness,
                      min: -0.5,
                      max: 0.5,
                      valueText: '${(layer.brightness * 100).round()}',
                      onChanged: (v) => setState(() => layer.brightness = v),
                    ),
                    _sliderRow(
                      label: 'Contrast',
                      value: layer.contrast,
                      min: 0.5,
                      max: 1.8,
                      valueText: layer.contrast.toStringAsFixed(2),
                      onChanged: (v) => setState(() => layer.contrast = v),
                    ),
                    _sliderRow(
                      label: 'Saturate',
                      value: layer.saturation,
                      min: 0.0,
                      max: 2.0,
                      valueText: layer.saturation.toStringAsFixed(2),
                      onChanged: (v) => setState(() => layer.saturation = v),
                    ),
                    _sliderRow(
                      label: 'Warmth',
                      value: layer.warmth,
                      min: -0.5,
                      max: 0.5,
                      valueText: '${(layer.warmth * 100).round()}',
                      onChanged: (v) => setState(() => layer.warmth = v),
                    ),
                  ],
                  if (_imageTool == _ImageTool.mask) ...[
                    _LabeledRow(
                      label: 'Quick',
                      child: Row(
                        children: [
                          FilterChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Circle'),
                            selected: layer.circleMask,
                            onSelected: (v) =>
                                setState(() => layer.circleMask = v),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Cover'),
                            selected: layer.imageFit == 'cover',
                            onSelected: (_) =>
                                setState(() => layer.imageFit = 'cover'),
                          ),
                          const SizedBox(width: 6),
                          ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: const Text('Contain'),
                            selected: layer.imageFit == 'contain',
                            onSelected: (_) =>
                                setState(() => layer.imageFit = 'contain'),
                          ),
                          const SizedBox(width: 6),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(Icons.flip_rounded, size: 15),
                            label: const Text('Flip H'),
                            onPressed: () => setState(
                              () => layer.cropFlipH = !layer.cropFlipH,
                            ),
                          ),
                          const SizedBox(width: 6),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(
                              Icons.flip_camera_android_rounded,
                              size: 15,
                            ),
                            label: const Text('Flip V'),
                            onPressed: () =>
                                setState(() => layer.flipV = !layer.flipV),
                          ),
                        ],
                      ),
                    ),
                    if (!layer.circleMask)
                      _sliderRow(
                        label: 'Corners',
                        value: layer.cornerRadius,
                        min: 0,
                        max: 80,
                        valueText: '${layer.cornerRadius.round()}',
                        onChanged: (v) =>
                            setState(() => layer.cornerRadius = v),
                      ),
                    _LabeledRow(
                      label: 'Tint',
                      child: _colorOptions(
                        layer.tintColor,
                        (col) => setState(() {
                          layer.tintColor = col;
                          if (layer.tintOpacity == 0) layer.tintOpacity = 0.25;
                        }),
                      ),
                    ),
                    _sliderRow(
                      label: 'Tint Amt',
                      value: layer.tintOpacity,
                      min: 0,
                      max: 0.85,
                      valueText: '${(layer.tintOpacity * 100).round()}%',
                      onChanged: (v) => setState(() => layer.tintOpacity = v),
                    ),
                  ],
                  if (_imageTool == _ImageTool.position)
                    _buildPositionControls(layer),
                  if (_imageTool == _ImageTool.crop)
                    Row(
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => _cropLayer(layer),
                          icon: const Icon(Icons.crop_rounded, size: 17),
                          label: const Text('Crop & Rotate'),
                        ),
                        const SizedBox(width: 8),
                        if (layer.cropRect != const Rect.fromLTWH(0, 0, 1, 1) ||
                            layer.cropRotation != 0 ||
                            layer.cropFlipH)
                          TextButton(
                            onPressed: () => setState(() {
                              layer.cropRect = const Rect.fromLTWH(0, 0, 1, 1);
                              layer.cropRotation = 0;
                              layer.cropFlipH = false;
                            }),
                            child: const Text('Reset crop'),
                          ),
                      ],
                    ),
                  if (_imageTool == _ImageTool.rotate)
                    _LabeledRow(
                      label: 'Angle',
                      child: SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 0, label: Text('0°')),
                          ButtonSegment(value: 90, label: Text('90°')),
                          ButtonSegment(value: 180, label: Text('180°')),
                          ButtonSegment(value: 270, label: Text('270°')),
                        ],
                        selected: {layer.rotation},
                        onSelectionChanged: (angle) =>
                            setState(() => layer.rotation = angle.first),
                      ),
                    ),
                  if (_imageTool == _ImageTool.blur)
                    _sliderRow(
                      label: 'Blur',
                      value: layer.blurSigma,
                      min: 0,
                      max: 20,
                      onChanged: (value) =>
                          setState(() => layer.blurSigma = value),
                    ),
                  if (_imageTool == _ImageTool.overlay) ...[
                    _LabeledRow(
                      label: 'Border',
                      child: Switch(
                        value: layer.strokeWidth > 0,
                        onChanged: (enabled) => setState(
                          () => layer.strokeWidth = enabled ? 2 : 0,
                        ),
                      ),
                    ),
                    if (layer.strokeWidth > 0) ...[
                      _sliderRow(
                        label: 'Width',
                        value: layer.strokeWidth,
                        min: 0,
                        max: 20,
                        onChanged: (value) =>
                            setState(() => layer.strokeWidth = value),
                      ),
                      _LabeledRow(
                        label: 'Color',
                        child: _colorOptions(
                          layer.strokeColor,
                          (value) =>
                              setState(() => layer.strokeColor = value),
                        ),
                      ),
                    ],
                    _LabeledRow(
                      label: 'Shadow',
                      child: Switch(
                        value: layer.shadowBlur > 0,
                        onChanged: (enabled) => setState(
                          () => layer.shadowBlur = enabled ? 8 : 0,
                        ),
                      ),
                    ),
                    if (layer.shadowBlur > 0) ...[
                      _sliderRow(
                        label: 'Blur',
                        value: layer.shadowBlur,
                        min: 0,
                        max: 30,
                        onChanged: (value) =>
                            setState(() => layer.shadowBlur = value),
                      ),
                      _LabeledRow(
                        label: 'Color',
                        child: _colorOptions(
                          layer.shadowColor,
                          (value) =>
                              setState(() => layer.shadowColor = value),
                        ),
                      ),
                      _sliderRow(
                        label: 'Opacity',
                        value: layer.shadowOpacity,
                        min: 0,
                        max: 1,
                        onChanged: (value) =>
                            setState(() => layer.shadowOpacity = value),
                      ),
                    ],
                  ],
                  if (_imageTool == _ImageTool.size) ...[
                    _sliderRow(
                      label: 'Width',
                      value: layer.width.clamp(0.08, 1.0),
                      min: 0.08,
                      max: 1.0,
                      valueText: '${(layer.width * 100).round()}%',
                      onChanged: (v) => setState(() => layer.width = v),
                    ),
                    _sliderRow(
                      label: 'Height',
                      value: layer.height.clamp(0.06, 1.0),
                      min: 0.06,
                      max: 1.0,
                      valueText: '${(layer.height * 100).round()}%',
                      onChanged: (v) => setState(() => layer.height = v),
                    ),
                  ],
                  if (_imageTool == _ImageTool.zoom) ...[
                    _sliderRow(
                      label: 'Photo zoom',
                      value: layer.imageZoom,
                      min: 1.0,
                      max: 5.0,
                      valueText: '${(layer.imageZoom * 100).round()}%',
                      onChanged: (value) {
                        setState(() {
                          layer.imageZoom = value;
                          final maxPan = (value - 1) / 2;
                          layer.imageOffsetX =
                              layer.imageOffsetX.clamp(-maxPan, maxPan);
                          layer.imageOffsetY =
                              layer.imageOffsetY.clamp(-maxPan, maxPan);
                        });
                      },
                    ),
                    Row(
                      children: [
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('Reset photo zoom'),
                          onPressed: () => setState(() {
                            layer.imageZoom = 1.0;
                            layer.imageOffsetX = 0;
                            layer.imageOffsetY = 0;
                          }),
                        ),
                      ],
                    ),
                  ],
                ] else if (layer.type == EditorLayerType.shape) ...[
                  _LabeledRow(
                    label: 'Border',
                    child: _colorOptions(
                      layer.color,
                      (c) => setState(() => layer.color = c),
                    ),
                  ),
                  if (layer.shapeKind != 'underline' &&
                      layer.shapeKind != 'line') ...[
                    _LabeledRow(
                      label: 'Fill',
                      child: _colorOptions(
                        layer.fillColor ?? Colors.transparent,
                        (c) => setState(
                          () => layer.fillColor = c.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                    if (layer.shapeKind != 'circle' &&
                        layer.shapeKind != 'pill')
                      _sliderRow(
                        label: 'Radius',
                        value: layer.cornerRadius,
                        min: 0,
                        max: 48,
                        valueText: '${layer.cornerRadius.round()}',
                        onChanged: (v) =>
                            setState(() => layer.cornerRadius = v),
                      ),
                  ],
                  _sliderRow(
                    label: 'Thickness',
                    value: layer.strokeWidth,
                    min: 0,
                    max: 12,
                    valueText: '${layer.strokeWidth.round()}',
                    onChanged: (v) => setState(() => layer.strokeWidth = v),
                  ),
                  _LabeledRow(
                    label: 'Finish',
                    child: Wrap(
                      spacing: 6,
                      children: _effects
                          .where((fx) => fx != 'glow')
                          .map(
                            (fx) => ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(fx),
                              selected: layer.textEffect == fx,
                              onSelected: (_) =>
                                  setState(() => layer.textEffect = fx),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  _buildPositionControls(layer),
                ],
              ],
            ),
          ),
        ),

        // ─── Horizontal Sub-Tool Icon Dock ───────────────────
        if (isText)
          Container(
            height: 68,
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.borderSubtle)),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              children: [
                _DockToolButton(
                  icon: Icons.edit_outlined,
                  label: 'Edit',
                  highlighted: true,
                  onTap: () => _editLayerText(layer),
                ),
                _DockToolButton(
                  icon: Icons.format_bold_rounded,
                  label: 'Style',
                  selected: _textTool == _TextTool.style,
                  onTap: () => setState(() => _textTool = _TextTool.style),
                ),
                _DockToolButton(
                  icon: Icons.format_size_rounded,
                  label: 'Size',
                  selected: _textTool == _TextTool.size,
                  onTap: () => setState(() => _textTool = _TextTool.size),
                ),
                _DockToolButton(
                  icon: Icons.font_download_outlined,
                  label: 'Font',
                  selected: _textTool == _TextTool.font,
                  onTap: () => setState(() => _textTool = _TextTool.font),
                ),
                _DockToolButton(
                  icon: Icons.palette_outlined,
                  label: 'Color',
                  selected: _textTool == _TextTool.color,
                  onTap: () => setState(() => _textTool = _TextTool.color),
                ),
                _DockToolButton(
                  icon: Icons.auto_awesome_outlined,
                  label: 'Effects',
                  selected: _textTool == _TextTool.effect,
                  onTap: () => setState(() => _textTool = _TextTool.effect),
                ),
                _DockToolButton(
                  icon: Icons.format_align_center_rounded,
                  label: 'Spacing',
                  selected: _textTool == _TextTool.arrange,
                  onTap: () => setState(() => _textTool = _TextTool.arrange),
                ),
                _DockToolButton(
                  icon: Icons.open_with_rounded,
                  label: 'Align',
                  selected: _textTool == _TextTool.position,
                  onTap: () => setState(() => _textTool = _TextTool.position),
                ),
                _DockToolButton(
                  icon: Icons.opacity_rounded,
                  label: 'Opacity',
                  selected: _textTool == _TextTool.opacity,
                  onTap: () => setState(() => _textTool = _TextTool.opacity),
                ),
              ],
            ),
          )
        else if (isPhotoOrImage)
          Container(
            height: 68,
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.borderSubtle)),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              children: [
                if (layer.type == EditorLayerType.photo)
                  _DockToolButton(
                    icon: Icons.wallpaper_rounded,
                    label: 'Replace BG',
                    highlighted: true,
                    onTap: _pickPhoto,
                  ),
                _DockToolButton(
                  icon: Icons.crop_rounded,
                  label: 'Crop',
                  selected: _imageTool == _ImageTool.crop,
                  onTap: () {
                    setState(() => _imageTool = _ImageTool.crop);
                    _cropLayer(layer);
                  },
                ),
                _DockToolButton(
                  icon: Icons.tune_rounded,
                  label: 'Adjust',
                  selected: _imageTool == _ImageTool.adjust,
                  onTap: () => setState(() => _imageTool = _ImageTool.adjust),
                ),
                _DockToolButton(
                  icon: Icons.rounded_corner_rounded,
                  label: 'Mask/Fit',
                  selected: _imageTool == _ImageTool.mask,
                  onTap: () => setState(() => _imageTool = _ImageTool.mask),
                ),
                _DockToolButton(
                  icon: Icons.rotate_right_rounded,
                  label: 'Rotate',
                  selected: _imageTool == _ImageTool.rotate,
                  onTap: () => setState(() => _imageTool = _ImageTool.rotate),
                ),
                _DockToolButton(
                  icon: Icons.blur_on_rounded,
                  label: 'Blur',
                  selected: _imageTool == _ImageTool.blur,
                  onTap: () => setState(() => _imageTool = _ImageTool.blur),
                ),
                if (layer.type == EditorLayerType.image)
                  _DockToolButton(
                    icon: Icons.border_style_rounded,
                    label: 'Border',
                    selected: _imageTool == _ImageTool.overlay,
                    onTap: () =>
                        setState(() => _imageTool = _ImageTool.overlay),
                  ),
                _DockToolButton(
                  icon: Icons.zoom_in_rounded,
                  label: 'Photo Zoom',
                  selected: _imageTool == _ImageTool.zoom,
                  onTap: () => setState(() => _imageTool = _ImageTool.zoom),
                ),
                _DockToolButton(
                  icon: Icons.photo_size_select_large_rounded,
                  label: 'Size',
                  selected: _imageTool == _ImageTool.size,
                  onTap: () => setState(() => _imageTool = _ImageTool.size),
                ),
                _DockToolButton(
                  icon: Icons.open_with_rounded,
                  label: 'Align',
                  selected: _imageTool == _ImageTool.position,
                  onTap: () => setState(() => _imageTool = _ImageTool.position),
                ),
                _DockToolButton(
                  icon: Icons.opacity_rounded,
                  label: 'Opacity',
                  selected: _imageTool == _ImageTool.opacity,
                  onTap: () => setState(() => _imageTool = _ImageTool.opacity),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPositionControls(_CanvasLayer layer) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.align_horizontal_center_rounded, size: 16),
              label: const Text('Center H'),
              onPressed: () {
                _recordHistory();
                setState(() => layer.x = 0.5 - layer.width / 2);
              },
            ),
            const SizedBox(width: 6),
            ActionChip(
              visualDensity: VisualDensity.compact,
              avatar: const Icon(Icons.align_vertical_center_rounded, size: 16),
              label: const Text('Center V'),
              onPressed: () {
                _recordHistory();
                setState(() => layer.y = 0.5 - layer.height / 2);
              },
            ),
            const SizedBox(width: 8),
            for (final (icon, dx, dy, tip) in [
              (Icons.arrow_back_rounded, -0.015, 0.0, 'Nudge Left'),
              (Icons.arrow_forward_rounded, 0.015, 0.0, 'Nudge Right'),
              (Icons.arrow_upward_rounded, 0.0, -0.015, 'Nudge Up'),
              (Icons.arrow_downward_rounded, 0.0, 0.015, 'Nudge Down'),
            ])
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tip,
                onPressed: () {
                  _recordHistory();
                  setState(() {
                    layer.x = (layer.x + dx).clamp(-0.97, 1.0);
                    layer.y = (layer.y + dy).clamp(-0.97, 1.0);
                  });
                },
                icon: Icon(icon, size: 18),
              ),
          ],
        ),
      ),
    );
  }
}

class _LabeledRow extends StatelessWidget {
  final String label;
  final Widget child;
  const _LabeledRow({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.pkColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: child,
          ),
        ),
      ],
    );
  }
}

class _AlignmentGuidePainter extends CustomPainter {
  const _AlignmentGuidePainter({
    required this.vertical,
    required this.horizontal,
  });

  final bool vertical;
  final bool horizontal;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1DD1A1)
      ..strokeWidth = 1;
    if (vertical) {
      canvas.drawLine(
        Offset(size.width / 2, 0),
        Offset(size.width / 2, size.height),
        paint,
      );
    }
    if (horizontal) {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_AlignmentGuidePainter oldDelegate) =>
      vertical != oldDelegate.vertical || horizontal != oldDelegate.horizontal;
}

class _DockToolButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool highlighted;
  final VoidCallback onTap;

  const _DockToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.pkColors;
    final bg = highlighted
        ? c.accentMuted
        : selected
        ? c.surfaceRaised
        : Colors.transparent;
    final fg = highlighted || selected ? c.accent : c.textPrimary;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 60),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: highlighted || selected
                ? Border.all(color: c.accent.withValues(alpha: 0.45))
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: highlighted || selected
                      ? FontWeight.w600
                      : FontWeight.w500,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CropGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(Offset.zero & size, borderPaint);

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.38)
      ..strokeWidth = 1;
    for (final frac in [1 / 3, 2 / 3]) {
      canvas.drawLine(
        Offset(size.width * frac, 0),
        Offset(size.width * frac, size.height),
        gridPaint,
      );
      canvas.drawLine(
        Offset(0, size.height * frac),
        Offset(size.width, size.height * frac),
        gridPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StudioDotGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x14FFFFFF);
    const step = 22.0;
    for (double y = step / 2; y < size.height; y += step) {
      for (double x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.0, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
