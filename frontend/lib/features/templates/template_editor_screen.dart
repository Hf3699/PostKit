import 'dart:convert';
import '../../shared/widgets/pk_modal.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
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

enum _ImageTool { crop, rotate, blur, overlay, size, opacity }

enum _TextTool { style, size, font, color, effect, arrange, opacity }

enum _EditorAction { post, saveImage, saveTemplate }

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
  });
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
  Uint8List? _savedLogo;
  bool _saving = false;
  bool _downloading = false;
  bool _openingPost = false;
  Offset? _gestureFocal;
  String? _gestureLayerId;
  double _gestureScale = 1;
  double _gestureRotation = 0;
  String? _gestureHandle;
  Offset _gestureLayerCenter = Offset.zero;
  double _gestureStartDistance = 1;
  double _gestureStartAngle = 0;
  double _gestureStartWidth = 0;
  double _gestureStartHeight = 0;
  double _gestureStartFontSize = 0;
  int _gestureStartRotation = 0;
  Offset _canvasPan = Offset.zero;
  double _canvasZoom = 1;
  bool _guideVertical = false;
  bool _guideHorizontal = false;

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
  final _effects = ['none', 'shadow', 'stroke'];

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
    _loadSavedLogo();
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
        x: 0.06,
        y: 0.14,
        width: 0.88,
        height: 0.42,
      ),
      _CanvasLayer(
        id: 'title',
        type: defaultEditorLayerTypes[1],
        x: 0.06,
        y: 0.60,
        width: 0.88,
        text: 'Weekend Shoe Sale',
        fontSize: 24,
        color: fg,
        font: font,
        fontWeight: FontWeight.w800,
      ),
      _CanvasLayer(
        id: 'desc',
        type: defaultEditorLayerTypes[2],
        x: 0.06,
        y: 0.71,
        width: 0.88,
        text: 'Up to 30% off all new arrivals.',
        fontSize: 14,
        color: fg.withValues(alpha: 0.8),
        font: font,
        fontWeight: FontWeight.w400,
      ),
      _CanvasLayer(
        id: 'cta',
        type: defaultEditorLayerTypes[3],
        x: 0.06,
        y: 0.83,
        width: 0.44,
        text: 'Shop now',
        fontSize: 14,
        color: const Color(0xFF061A14),
        bgColor: _accentColor,
        font: font,
        fontWeight: FontWeight.w700,
      ),
    ]);
  }

  void _applyStarterLayout(String layoutId) {
    setState(() {
      _layout = layoutId;
      final photo = _layers.where((l) => l.id == 'photo').firstOrNull;
      final title = _layers.where((l) => l.id == 'title').firstOrNull;
      final desc = _layers.where((l) => l.id == 'desc').firstOrNull;
      final cta = _layers.where((l) => l.id == 'cta').firstOrNull;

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
        if (desc != null) {
          desc.x = 0.07;
          desc.y = 0.64;
          desc.width = 0.86;
          desc.color = Colors.white70;
        }
        if (cta != null) {
          cta.x = 0.07;
          cta.y = 0.78;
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
        if (desc != null) {
          desc.x = 0.06;
          desc.y = 0.46;
          desc.width = 0.42;
        }
        if (cta != null) {
          cta.x = 0.06;
          cta.y = 0.68;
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
        if (desc != null) {
          desc.x = 0.12;
          desc.y = 0.67;
          desc.width = 0.76;
        }
        if (cta != null) {
          cta.x = 0.28;
          cta.y = 0.80;
        }
      } else {
        if (photo != null) {
          photo.x = 0.06;
          photo.y = 0.14;
          photo.width = 0.88;
          photo.height = 0.42;
        }
        if (title != null) {
          title.x = 0.06;
          title.y = 0.60;
          title.width = 0.88;
        }
        if (desc != null) {
          desc.x = 0.06;
          desc.y = 0.71;
          desc.width = 0.88;
        }
        if (cta != null) {
          cta.x = 0.06;
          cta.y = 0.83;
        }
      }
    });
  }

  Future<void> _loadSavedLogo() async {
    try {
      final logo = await _api.getLogo();
      if (logo != null && mounted) {
        _savedLogo = logo;
        _addOrUpdateLogoLayer(logo);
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
        ),
      );
      _selectedId = id;
    });
  }

  Future<void> _cropLayer(_CanvasLayer layer) async {
    if (layer.imageBytes == null) return;
    var crop = layer.cropRect;
    var rotation = layer.cropRotation;
    var flip = layer.cropFlipH;
    const ratios = ['Free', '1:1', '4:5', '9:16', '16:9', 'Original'];
    final result = await showPkDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => Dialog(
          child: SizedBox(
            width: 420,
            height: MediaQuery.sizeOf(dialogContext).height * .86,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(Icons.close),
                      ),
                      const Expanded(
                        child: Text('Crop image', textAlign: TextAlign.center),
                      ),
                      IconButton(
                        tooltip: 'Rotate 90°',
                        onPressed: () =>
                            update(() => rotation = (rotation + 90) % 360),
                        icon: const Icon(Icons.rotate_right),
                      ),
                      IconButton(
                        tooltip: 'Flip',
                        onPressed: () => update(() => flip = !flip),
                        icon: const Icon(Icons.flip),
                      ),
                      IconButton(
                        tooltip: 'Reset',
                        onPressed: () => update(() {
                          crop = const Rect.fromLTWH(0, 0, 1, 1);
                          rotation = 0;
                          flip = false;
                        }),
                        icon: const Icon(Icons.restart_alt),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final ratio in ratios)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ChoiceChip(
                            label: Text(ratio),
                            selected: false,
                            onSelected: (_) => update(() {
                              if (ratio == 'Free' || ratio == 'Original') {
                                crop = const Rect.fromLTWH(0, 0, 1, 1);
                              } else {
                                final parts = ratio.split(':');
                                final target =
                                    double.parse(parts[0]) /
                                    double.parse(parts[1]);
                                final h = math.min(.9, .9 / target);
                                final w = math.min(.9, h * target);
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
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final area = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      return GestureDetector(
                        onPanUpdate: (details) => update(() {
                          final left =
                              (crop.left + details.delta.dx / area.width)
                                  .clamp(0, 1 - crop.width)
                                  .toDouble();
                          final top =
                              (crop.top + details.delta.dy / area.height)
                                  .clamp(0, 1 - crop.height)
                                  .toDouble();
                          crop = Rect.fromLTWH(
                            left,
                            top,
                            crop.width,
                            crop.height,
                          );
                        }),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Transform.rotate(
                              angle: rotation * math.pi / 180,
                              child: Transform.flip(
                                flipX: flip,
                                child: Image.memory(
                                  layer.imageBytes!,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                            Positioned.fromRect(
                              rect: Rect.fromLTWH(
                                crop.left * area.width,
                                crop.top * area.height,
                                crop.width * area.width,
                                crop.height * area.height,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                  color: Colors.black.withValues(alpha: .08),
                                ),
                                child: const Center(
                                  child: Text(
                                    'Drag crop area',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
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
                        child: FilledButton(
                          onPressed: () => Navigator.pop(dialogContext, {
                            'crop': crop,
                            'rotation': rotation,
                            'flip': flip,
                          }),
                          child: const Text('Done'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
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
                    onDismissed: (_) =>
                        _deleteLayer(_layers[_layers.length - 1 - i]),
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
    setState(() => _editor.deleteLayer(layer, id: layer.id));
    final messenger = ScaffoldMessenger.of(context)..clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: const Text('Layer deleted'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => setState(_editor.undoDelete),
        ),
      ),
    );
  }

  void _duplicateLayer(_CanvasLayer source) {
    final copy = _CanvasLayer(
      id: '${source.id}_${DateTime.now().microsecondsSinceEpoch}',
      type: source.type,
      x: (source.x + .03).clamp(-.5, 1),
      y: (source.y + .03).clamp(-.5, 1),
      width: source.width,
      height: source.height,
      text: source.text,
      fontSize: source.fontSize,
      color: source.color,
      effectColor: source.effectColor,
      bgColor: source.bgColor,
      font: source.font,
      textEffect: source.textEffect,
      fontWeight: source.fontWeight,
      italic: source.italic,
      underline: source.underline,
      locked: false,
      visible: source.visible,
      shapeKind: source.shapeKind,
      gradientKind: source.gradientKind,
      textAlign: source.textAlign,
      letterSpacing: source.letterSpacing,
      lineSpacing: source.lineSpacing,
      opacity: source.opacity,
      effectStrength: source.effectStrength,
      shadowX: source.shadowX,
      shadowY: source.shadowY,
      blurSigma: source.blurSigma,
      strokeWidth: source.strokeWidth,
      strokeColor: source.strokeColor,
      shadowBlur: source.shadowBlur,
      shadowColor: source.shadowColor,
      shadowOpacity: source.shadowOpacity,
      rotation: source.rotation,
      imageBytes: source.imageBytes,
      imagePath: source.imagePath,
      cropRect: source.cropRect,
      cropRotation: source.cropRotation,
      cropFlipH: source.cropFlipH,
      imageZoom: source.imageZoom,
      imageOffsetX: source.imageOffsetX,
      imageOffsetY: source.imageOffsetY,
    );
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
    final id = 'shape_${DateTime.now().millisecondsSinceEpoch}';
    setState(() {
      _layers.add(
        _CanvasLayer(
          id: id,
          type: EditorLayerType.shape,
          x: .12,
          y: .48,
          width: .76,
          height: kind == 'underline' ? .025 : .14,
          color: _accentColor,
          shapeKind: kind,
        ),
      );
      _selectedId = id;
    });
  }

  void _toggleGradient(String direction) {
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
            height: direction == 'bottom' ? .58 : 1,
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

  Offset _screenToCanvas(Offset point, double width, double height) =>
      editorCanvasPointFromViewport(
        point,
        Size(width, height),
        _canvasPan,
        _canvasZoom,
      );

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
            : null,
      ),
    );
  }

  Rect _layerHitBounds(
    _CanvasLayer layer,
    double canvasWidth,
    double canvasHeight,
  ) {
    final left = layer.x * canvasWidth;
    final top = layer.y * canvasHeight;
    final width = layer.width * canvasWidth;
    var height = layer.height * canvasHeight;
    if (layer.type == EditorLayerType.text ||
        layer.type == EditorLayerType.cta) {
      final painter = TextPainter(
        text: TextSpan(text: layer.text, style: _styleFor(layer)),
        textDirection: TextDirection.ltr,
        textAlign: layer.textAlign,
      )..layout(maxWidth: width);
      height = painter.height + (layer.type == EditorLayerType.cta ? 18 : 0);
    }
    return Rect.fromLTWH(left, top, width, height);
  }

  Widget _buildStyledText(_CanvasLayer layer) {
    final style = _styleFor(layer);
    if (layer.textEffect == 'stroke') {
      return Stack(
        children: [
          Text(
            layer.text,
            textAlign: layer.textAlign,
            style: style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = layer.effectStrength.clamp(1, 10)
                ..color = layer.effectColor,
            ),
          ),
          Text(layer.text, style: style, textAlign: layer.textAlign),
        ],
      );
    }
    return Text(layer.text, style: style, textAlign: layer.textAlign);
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
    }
  }

  Future<void> _save() async {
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

      if (widget.template != null && widget.template!['id'] != null) {
        await _api.updateTemplate(widget.template!['id'] as int, payload);
      } else {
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
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedLayer;

    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: _renameTemplateSheet,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _nameController.text,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.edit_outlined,
                size: 16,
                color: context.pkColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: PopupMenuButton<_EditorAction>(
                tooltip: 'Post or save',
                enabled: !_saving && !_downloading && !_openingPost,
                onSelected: _handleEditorAction,
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _EditorAction.post,
                    child: ListTile(
                      leading: Icon(Icons.send_rounded),
                      title: Text('Create post'),
                      dense: true,
                    ),
                  ),
                  PopupMenuItem(
                    value: _EditorAction.saveImage,
                    child: ListTile(
                      leading: Icon(Icons.download_rounded),
                      title: Text('Save image'),
                      dense: true,
                    ),
                  ),
                  PopupMenuItem(
                    value: _EditorAction.saveTemplate,
                    child: ListTile(
                      leading: Icon(Icons.bookmark_border_rounded),
                      title: Text('Save template'),
                      dense: true,
                    ),
                  ),
                ],
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: context.pkColors.surface,
                    border: Border.all(color: context.pkColors.borderSubtle),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _openingPost
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              Icons.send_rounded,
                              size: 16,
                              color: context.pkColors.accent,
                            ),
                      const SizedBox(width: 6),
                      Text(
                        _openingPost ? 'Opening…' : 'Post',
                        style: TextStyle(
                          color: context.pkColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Icon(Icons.expand_more_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // ─── Interactive Canva-Style Canvas ─────────────
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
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
                            color: context.pkColors.borderSubtle,
                          ),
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
                            _gestureFocal = details.focalPoint;
                            _gestureLayerId = _selectedId;
                            _gestureScale = 1;
                            _gestureRotation = 0;
                            _gestureHandle = null;
                            final layer = _selectedLayer;
                            final box =
                                _canvasKey.currentContext?.findRenderObject()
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
                              if (bounds.inflate(28).contains(point)) {
                                if ((point -
                                            Offset(
                                              bounds.center.dx,
                                              bounds.top - 30,
                                            ))
                                        .distance <
                                    26) {
                                  _gestureHandle = 'rotate';
                                } else if ((point - bounds.topLeft).distance <
                                        28 ||
                                    (point - bounds.topRight).distance < 28 ||
                                    (point - bounds.bottomLeft).distance < 28 ||
                                    (point - bounds.bottomRight).distance <
                                        28) {
                                  _gestureHandle = 'resize';
                                }
                              }
                            }
                          },
                          onScaleUpdate: (details) {
                            final previous = _gestureFocal;
                            _gestureFocal = details.focalPoint;
                            if (previous == null) return;
                            final id = _gestureLayerId;
                            final layer = id == null
                                ? null
                                : _layers
                                      .where((item) => item.id == id)
                                      .firstOrNull;
                            final box =
                                _canvasKey.currentContext?.findRenderObject()
                                    as RenderBox?;
                            if (layer != null && box == null) return;
                            final point = layer == null || box == null
                                ? Offset.zero
                                : _screenToCanvas(
                                    box.globalToLocal(details.focalPoint),
                                    w,
                                    h,
                                  );
                            final previousPoint = layer == null || box == null
                                ? Offset.zero
                                : _screenToCanvas(
                                    box.globalToLocal(previous),
                                    w,
                                    h,
                                  );
                            final delta = layer == null
                                ? details.focalPoint - previous
                                : point - previousPoint;
                            setState(() {
                              if (layer == null) {
                                if (details.pointerCount > 1) {
                                  _canvasZoom =
                                      (_canvasZoom *
                                              details.scale /
                                              _gestureScale)
                                          .clamp(1, 5);
                                  _gestureScale = details.scale;
                                } else {
                                  _canvasPan += delta;
                                }
                                return;
                              }
                              if (layer.locked) return;
                              if (details.pointerCount == 1 &&
                                  _gestureHandle != null) {
                                if (_gestureHandle == 'resize') {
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
                                } else {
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
                                }
                                return;
                              }
                              if (details.pointerCount > 1) {
                                final ratio = details.scale / _gestureScale;
                                if (layer.type == EditorLayerType.text ||
                                    layer.type == EditorLayerType.cta) {
                                  layer.fontSize = (layer.fontSize * ratio)
                                      .clamp(10, 96);
                                } else if (layer.type ==
                                    EditorLayerType.photo) {
                                  layer.imageZoom = (layer.imageZoom * ratio)
                                      .clamp(1, 5);
                                  final maxPan = (layer.imageZoom - 1) / 2;
                                  layer.imageOffsetX = layer.imageOffsetX.clamp(
                                    -maxPan,
                                    maxPan,
                                  );
                                  layer.imageOffsetY = layer.imageOffsetY.clamp(
                                    -maxPan,
                                    maxPan,
                                  );
                                } else {
                                  layer.width = (layer.width * ratio).clamp(
                                    .06,
                                    1.5,
                                  );
                                  layer.height = (layer.height * ratio).clamp(
                                    .06,
                                    1.5,
                                  );
                                }
                                layer.rotation = _snapRotation(
                                  layer.rotation +
                                      (details.rotation - _gestureRotation) *
                                          180 /
                                          math.pi,
                                );
                                _gestureScale = details.scale;
                                _gestureRotation = details.rotation;
                              } else {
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
                                  layer.x = (layer.x + delta.dx / w).clamp(
                                    -.5,
                                    1.0,
                                  );
                                  layer.y = (layer.y + delta.dy / h).clamp(
                                    -.5,
                                    1.0,
                                  );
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
                              }
                            });
                          },
                          onScaleEnd: (_) => setState(() {
                            _guideVertical = false;
                            _guideHorizontal = false;
                            _gestureFocal = null;
                          }),
                          child: Transform.translate(
                            offset: _canvasPan,
                            child: Transform.scale(
                              scale: _canvasZoom,
                              alignment: Alignment.center,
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
                                        _ => (
                                          Alignment.topCenter,
                                          Alignment.bottomCenter,
                                        ),
                                      };
                                      content = Container(
                                        width: lw,
                                        height: lh,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: begin,
                                            end: end,
                                            colors:
                                                layer.gradientDirection ==
                                                    'bottom'
                                                ? const [
                                                    Colors.transparent,
                                                    Color(0xE6000000),
                                                  ]
                                                : const [
                                                    Color(0xE6000000),
                                                    Colors.transparent,
                                                  ],
                                          ),
                                        ),
                                      );
                                    } else if (layer.type ==
                                        EditorLayerType.shape) {
                                      content = SizedBox(
                                        width: lw,
                                        height: lh,
                                        child: layer.shapeKind == 'underline'
                                            ? Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: Container(
                                                  height: 4,
                                                  decoration: BoxDecoration(
                                                    color: layer.color,
                                                    boxShadow:
                                                        layer.textEffect ==
                                                            'shadow'
                                                        ? [
                                                            BoxShadow(
                                                              color: layer.color
                                                                  .withValues(
                                                                    alpha: .65,
                                                                  ),
                                                              blurRadius: 8,
                                                            ),
                                                          ]
                                                        : null,
                                                  ),
                                                ),
                                              )
                                            : Container(
                                                decoration: BoxDecoration(
                                                  color:
                                                      layer.shapeKind ==
                                                          'arrow_box'
                                                      ? layer.color.withValues(
                                                          alpha: .16,
                                                        )
                                                      : Colors.transparent,
                                                  border: Border.all(
                                                    color: layer.color,
                                                    width:
                                                        layer.textEffect ==
                                                            'stroke'
                                                        ? 4
                                                        : 2,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        layer.shapeKind ==
                                                                'arrow_box'
                                                            ? 8
                                                            : 2,
                                                      ),
                                                  boxShadow:
                                                      layer.textEffect ==
                                                          'shadow'
                                                      ? [
                                                          BoxShadow(
                                                            color: layer.color
                                                                .withValues(
                                                                  alpha: .35,
                                                                ),
                                                            blurRadius: 8,
                                                          ),
                                                        ]
                                                      : null,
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
                                                    child: Align(
                                                      alignment: Alignment(
                                                        layer.cropRect.width ==
                                                                1
                                                            ? 0
                                                            : (2 *
                                                                      layer
                                                                          .cropRect
                                                                          .left /
                                                                      (1 -
                                                                          layer
                                                                              .cropRect
                                                                              .width)) -
                                                                  1,
                                                        layer.cropRect.height ==
                                                                1
                                                            ? 0
                                                            : (2 *
                                                                      layer
                                                                          .cropRect
                                                                          .top /
                                                                      (1 -
                                                                          layer
                                                                              .cropRect
                                                                              .height)) -
                                                                  1,
                                                      ),
                                                      child: Image.memory(
                                                        layer.imageBytes!,
                                                        width:
                                                            lw /
                                                            layer
                                                                .cropRect
                                                                .width,
                                                        height:
                                                            lh /
                                                            layer
                                                                .cropRect
                                                                .height,
                                                        fit: BoxFit.fill,
                                                        errorBuilder:
                                                            (
                                                              _,
                                                              _,
                                                              _,
                                                            ) => const Center(
                                                              child: Icon(
                                                                Icons
                                                                    .photo_outlined,
                                                                size: 36,
                                                                color: Colors
                                                                    .white54,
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
                                      if (layer.cropRotation != 0) {
                                        image = Transform.rotate(
                                          angle:
                                              layer.cropRotation *
                                              math.pi /
                                              180,
                                          child: image,
                                        );
                                      }
                                      if (layer.cropFlipH) {
                                        image = Transform.flip(
                                          flipX: true,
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
                                      content = Container(
                                        width: lw,
                                        height: lh,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF334155),
                                          borderRadius: BorderRadius.circular(
                                            14,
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
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

          // ─── Clean Multi-Row Bottom Toolbar ─────────────
          Flexible(
            fit: FlexFit.loose,
            child: SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(16, 10, 16, 16),
                decoration: BoxDecoration(
                  color: context.pkColors.surface,
                  border: Border(
                    top: BorderSide(color: context.pkColors.borderSubtle),
                  ),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .35,
                  ),
                  child: selected != null
                      ? _buildLayerToolbar(selected)
                      : SingleChildScrollView(child: _buildCanvasToolbar()),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCanvasToolbar() {
    final activeGradient = _activeGradient;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _LabeledRow(
          label: 'Ratio',
          child: Row(
            children: _ratios.map((r) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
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
        const SizedBox(height: 8),
        _LabeledRow(
          label: 'Background',
          child: _colorOptions(
            _bgColor,
            (color) => setState(() => _bgColor = color),
          ),
        ),
        const SizedBox(height: 8),
        _LabeledRow(
          label: 'Layout',
          child: Row(
            children: _layouts.map((l) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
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
        const SizedBox(height: 8),
        _LabeledRow(
          label: 'Add',
          child: Row(
            children: [
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.text_fields_rounded, size: 16),
                label: const Text('+ Text'),
                onPressed: _addTextLayer,
              ),
              const SizedBox(width: 8),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.photo_outlined, size: 16),
                label: const Text('Photo'),
                onPressed: _pickPhoto,
              ),
              const SizedBox(width: 8),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 16,
                ),
                label: const Text('Add image'),
                onPressed: _addImageLayer,
              ),
              const SizedBox(width: 8),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.layers_outlined, size: 16),
                label: const Text('Layers'),
                onPressed: _showLayers,
              ),
              const SizedBox(width: 8),
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.verified_outlined, size: 16),
                label: Text(_savedLogo == null ? '+ Logo' : 'Logo'),
                onPressed: _pickLogo,
              ),
              const SizedBox(width: 8),
              ActionChip(
                avatar: const Icon(Icons.category_outlined, size: 16),
                label: const Text('Underline'),
                onPressed: () => _addShape('underline'),
              ),
              const SizedBox(width: 8),
              ActionChip(
                avatar: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: const Text('Arrow box'),
                onPressed: () => _addShape('arrow_box'),
              ),
              for (final (direction, label) in [
                ('bottom', 'Bottom fade'),
                ('left', 'Left fade'),
                ('right', 'Right fade'),
              ]) ...[
                const SizedBox(width: 8),
                FilterChip(
                  avatar: const Icon(Icons.gradient_rounded, size: 16),
                  label: Text(label),
                  selected: _layers.any(
                    (l) =>
                        l.type == EditorLayerType.gradient &&
                        l.gradientDirection == direction,
                  ),
                  onSelected: (_) => _toggleGradient(direction),
                ),
              ],
              if (_layers.any((l) => l.type == EditorLayerType.gradient)) ...[
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.flip_to_back_rounded, size: 16),
                  label: const Text('Behind text'),
                  onPressed: _sendGradientsBehindText,
                ),
              ],
            ],
          ),
        ),
        if (activeGradient != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 78,
                child: Text(
                  'Fade size',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.pkColors.textSecondary,
                  ),
                ),
              ),
              Expanded(
                child: Slider(
                  value:
                      (activeGradient.gradientDirection == 'bottom'
                              ? activeGradient.height
                              : activeGradient.width)
                          .clamp(.18, 1),
                  min: .18,
                  max: 1,
                  onChanged: (value) => _resizeGradient(activeGradient, value),
                ),
              ),
              Text(
                '${((activeGradient.gradientDirection == 'bottom' ? activeGradient.height : activeGradient.width) * 100).round()}%',
                style: TextStyle(
                  fontSize: 12,
                  color: context.pkColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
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
    final toolbarKind = editorToolbarKind(layer.type);
    final isText = toolbarKind == EditorToolbarKind.text;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _selectedId = null),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Design options'),
            ),
            const Spacer(),
            Text(
              switch (toolbarKind) {
                EditorToolbarKind.text => 'Text',
                EditorToolbarKind.image => 'Image',
                EditorToolbarKind.logo => 'Logo',
                EditorToolbarKind.shape => 'Shape',
                null => 'Background',
              },
              style: TextStyle(
                color: context.pkColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        Row(
          children: [
            if (isText)
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit text'),
                onPressed: () => _editLayerText(layer),
              ),
            if (layer.type == EditorLayerType.photo)
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.photo_outlined, size: 16),
                label: const Text('Replace photo'),
                onPressed: _pickPhoto,
              ),
            if (layer.type == EditorLayerType.logo)
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: const Icon(Icons.verified_outlined, size: 16),
                label: const Text('Change logo'),
                onPressed: _pickLogo,
              ),
            const Spacer(),
            IconButton(
              tooltip: 'Duplicate',
              onPressed: () => _duplicateLayer(layer),
              icon: const Icon(Icons.copy_outlined),
            ),
            IconButton(
              tooltip: layer.locked ? 'Unlock' : 'Lock',
              onPressed: () => setState(() => layer.locked = !layer.locked),
              icon: Icon(layer.locked ? Icons.lock_open : Icons.lock_outline),
            ),
            IconButton(
              tooltip: 'Send backward',
              onPressed: () => setState(() {
                final index = _layers.indexOf(layer);
                if (index > 0) {
                  _layers.removeAt(index);
                  _layers.insert(index - 1, layer);
                }
              }),
              icon: const Icon(Icons.flip_to_back_outlined),
            ),
            IconButton(
              tooltip: 'Bring forward',
              onPressed: () => setState(() {
                final index = _layers.indexOf(layer);
                if (index >= 0 && index < _layers.length - 1) {
                  _layers.removeAt(index);
                  _layers.insert(index + 1, layer);
                }
              }),
              icon: const Icon(Icons.flip_to_front_outlined),
            ),
            IconButton(
              tooltip: 'Delete',
              onPressed: () => _deleteLayer(layer),
              icon: Icon(Icons.delete_outline, color: context.pkColors.danger),
            ),
          ],
        ),
        if (isText)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (tool, label) in [
                  (_TextTool.style, 'Style'),
                  (_TextTool.size, 'Size'),
                  (_TextTool.font, 'Font'),
                  (_TextTool.color, 'Color'),
                  (_TextTool.effect, 'Effects'),
                  (_TextTool.arrange, 'Spacing'),
                  (_TextTool.opacity, 'Opacity'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(label),
                      selected: _textTool == tool,
                      onSelected: (_) => setState(() => _textTool = tool),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((isText && _textTool == _TextTool.opacity) ||
                    layer.type == EditorLayerType.shape) ...[
                  _sliderRow(
                    label: 'Opacity',
                    value: layer.opacity,
                    min: 0,
                    max: 1,
                    valueText: '${(layer.opacity * 100).round()}%',
                    onChanged: (value) => setState(() => layer.opacity = value),
                  ),
                ],
                if (isText) ...[
                  if (_textTool == _TextTool.style)
                    _LabeledRow(
                      label: 'Style',
                      child: Wrap(
                        spacing: 6,
                        children: [
                          FilterChip(
                            label: const Text('Bold'),
                            selected: layer.fontWeight != FontWeight.w400,
                            onSelected: (v) => setState(
                              () => layer.fontWeight = v
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          FilterChip(
                            label: const Text('Italic'),
                            selected: layer.italic,
                            onSelected: (v) => setState(() => layer.italic = v),
                          ),
                          FilterChip(
                            label: const Text('Underline'),
                            selected: layer.underline,
                            onSelected: (v) =>
                                setState(() => layer.underline = v),
                          ),
                        ],
                      ),
                    ),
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
                    for (final (label, value, min, max, update) in [
                      (
                        'Text spacing',
                        layer.letterSpacing,
                        -2.0,
                        10.0,
                        (double v) => layer.letterSpacing = v,
                      ),
                      (
                        'Line spacing',
                        layer.lineSpacing,
                        .8,
                        2.2,
                        (double v) => layer.lineSpacing = v,
                      ),
                    ])
                      Row(
                        children: [
                          SizedBox(
                            width: 86,
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 12,
                                color: context.pkColors.textSecondary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Slider(
                              value: value.clamp(min, max),
                              min: min,
                              max: max,
                              onChanged: (v) => setState(() => update(v)),
                            ),
                          ),
                          Text(
                            label == 'Line spacing'
                                ? value.toStringAsFixed(1)
                                : value.toStringAsFixed(0),
                            style: TextStyle(
                              fontSize: 12,
                              color: context.pkColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                  ],
                  if (_textTool == _TextTool.size)
                    Row(
                      children: [
                        SizedBox(
                          width: 68,
                          child: Text(
                            'Size',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.pkColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: layer.fontSize.clamp(10, 56),
                            min: 10,
                            max: 56,
                            onChanged: (v) =>
                                setState(() => layer.fontSize = v),
                          ),
                        ),
                        Text(
                          '${layer.fontSize.round()}',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.pkColors.textSecondary,
                          ),
                        ),
                      ],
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
                        label: 'Effect color',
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
                      label: 'Text color',
                      child: _colorOptions(
                        layer.color,
                        (color) => setState(() => layer.color = color),
                      ),
                    ),
                    if (layer.type == EditorLayerType.cta) ...[
                      const SizedBox(height: 8),
                      _LabeledRow(
                        label: 'Box color',
                        child: _colorOptions(
                          layer.bgColor ?? _accentColor,
                          (color) => setState(() => layer.bgColor = color),
                        ),
                      ),
                    ],
                  ],
                ] else if (layer.type == EditorLayerType.photo ||
                    layer.type == EditorLayerType.image ||
                    layer.type == EditorLayerType.logo) ...[
                  if (layer.type == EditorLayerType.logo ||
                      _imageTool == _ImageTool.opacity)
                    _sliderRow(
                      label: 'Opacity',
                      value: layer.opacity,
                      min: 0,
                      max: 1,
                      onChanged: (value) =>
                          setState(() => layer.opacity = value),
                    ),
                  if (layer.type == EditorLayerType.photo ||
                      layer.type == EditorLayerType.image) ...[
                    _LabeledRow(
                      label: 'Image',
                      child: Wrap(
                        spacing: 6,
                        children: [
                          for (final (tool, label) in [
                            (_ImageTool.crop, 'Crop'),
                            (_ImageTool.rotate, 'Rotate'),
                            (_ImageTool.blur, 'Blur'),
                            (_ImageTool.overlay, 'Overlay'),
                            (_ImageTool.size, 'Size'),
                            (_ImageTool.opacity, 'Opacity'),
                          ])
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(label),
                              selected: _imageTool == tool,
                              onSelected: (_) =>
                                  setState(() => _imageTool = tool),
                            ),
                        ],
                      ),
                    ),
                    if (_imageTool == _ImageTool.crop)
                      ActionChip(
                        avatar: const Icon(Icons.crop, size: 16),
                        label: const Text('Open crop tool'),
                        onPressed: () => _cropLayer(layer),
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
                        label: 'Stroke',
                        child: Switch(
                          value: layer.strokeWidth > 0,
                          onChanged: (enabled) => setState(
                            () => layer.strokeWidth = enabled ? 2 : 0,
                          ),
                        ),
                      ),
                      if (layer.strokeWidth > 0) ...[
                        _sliderRow(
                          label: 'Stroke width',
                          value: layer.strokeWidth,
                          min: 0,
                          max: 20,
                          onChanged: (value) =>
                              setState(() => layer.strokeWidth = value),
                        ),
                        _LabeledRow(
                          label: 'Stroke color',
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
                          label: 'Shadow blur',
                          value: layer.shadowBlur,
                          min: 0,
                          max: 30,
                          onChanged: (value) =>
                              setState(() => layer.shadowBlur = value),
                        ),
                        _LabeledRow(
                          label: 'Shadow color',
                          child: _colorOptions(
                            layer.shadowColor,
                            (value) =>
                                setState(() => layer.shadowColor = value),
                          ),
                        ),
                        _sliderRow(
                          label: 'Shadow opacity',
                          value: layer.shadowOpacity,
                          min: 0,
                          max: 1,
                          onChanged: (value) =>
                              setState(() => layer.shadowOpacity = value),
                        ),
                        _sliderRow(
                          label: 'Shadow X',
                          value: layer.shadowX,
                          min: -30,
                          max: 30,
                          onChanged: (value) =>
                              setState(() => layer.shadowX = value),
                        ),
                        _sliderRow(
                          label: 'Shadow Y',
                          value: layer.shadowY,
                          min: -30,
                          max: 30,
                          onChanged: (value) =>
                              setState(() => layer.shadowY = value),
                        ),
                      ],
                    ],
                  ],
                  if (_imageTool == _ImageTool.size)
                    Row(
                      children: [
                        SizedBox(
                          width: 68,
                          child: Text(
                            'Width',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.pkColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: layer.width.clamp(0.08, 1.0),
                            min: 0.08,
                            max: 1.0,
                            onChanged: (v) => setState(() => layer.width = v),
                          ),
                        ),
                      ],
                    ),
                  if (_imageTool == _ImageTool.size)
                    Row(
                      children: [
                        SizedBox(
                          width: 68,
                          child: Text(
                            'Height',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.pkColors.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Slider(
                            value: layer.height.clamp(.06, 1.0),
                            min: .06,
                            max: 1,
                            onChanged: (v) => setState(() => layer.height = v),
                          ),
                        ),
                      ],
                    ),
                ] else if (layer.type == EditorLayerType.shape) ...[
                  _LabeledRow(
                    label: 'Color',
                    child: _colorOptions(
                      layer.color,
                      (c) => setState(() => layer.color = c),
                    ),
                  ),
                  _LabeledRow(
                    label: 'Finish',
                    child: Wrap(
                      spacing: 6,
                      children: _effects
                          .map(
                            (fx) => ChoiceChip(
                              label: Text(fx),
                              selected: layer.textEffect == fx,
                              onSelected: (_) =>
                                  setState(() => layer.textEffect = fx),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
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
