import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'digital02_data.dart';
import 'digital02_placement.dart';
import 'partner_selection_screen.dart';

const _stickerLabels = {
  'rounded_rectangle': '둥근 사각형 스티커',
  'circle': '원형 스티커',
  'cloud': '구름 스티커',
  'star': '별 스티커',
  'speech_bubble': '말풍선 스티커',
};

class Digital02Board extends StatefulWidget {
  const Digital02Board({
    super.key,
    required this.content,
    required this.partner,
    required this.covered,
    required this.enabled,
    required this.onDrop,
  });

  final Digital02Content content;
  final MannerPartner partner;

  /// Maps covered zone IDs to the stickers fixed in those zones.
  final Map<String, String> covered;
  final bool enabled;
  final void Function(String sticker, Digital02Decision decision) onDrop;

  @override
  State<Digital02Board> createState() => _Digital02BoardState();
}

class _Digital02BoardState extends State<Digital02Board> {
  final _sceneKey = GlobalKey();
  final _prepared = <(String, String), ui.Image>{};
  late Digital02Placement _placement;
  ui.Image? _background, _composite;
  String? _active;
  bool _failed = false;

  List<Map> get _stickers =>
      (widget.content.mapping['shared_stickers'] as List).cast<Map>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final images = <(String, String), ui.Image>{};
    ui.Image? background;
    try {
      final files = await Future.wait([
        readDigital02('drop_zones.json'),
        readDigital02('sticker_placement_mapping.json'),
      ]);
      final placement = Digital02Placement(files.first, files.last);
      final rasters = <String, Digital02Raster>{};
      for (final sticker in _stickers) {
        rasters[sticker['sticker_id']] = await Digital02Raster.load(
          sticker['path'],
        );
      }
      for (final entry in placement.placements.entries) {
        images[entry.key] = await rasters[entry.key.$1]!
            .place(entry.value)
            .toImage();
      }
      final asset = widget.content.scene('application', widget.partner);
      final bytes = await rootBundle.load('$digital02Root${asset['path']}');
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      try {
        background = (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
      if (!mounted) return;
      setState(() {
        _placement = placement;
        _prepared.addAll(images);
        images.clear();
        _background = background;
        background = null;
        _compose();
      });
    } catch (error, stack) {
      debugPrint('Digital 02 images: $error\n$stack');
      if (mounted) setState(() => _failed = true);
    } finally {
      background?.dispose();
      for (final image in images.values) {
        image.dispose();
      }
    }
  }

  @override
  void didUpdateWidget(covariant Digital02Board oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_background != null && oldWidget.covered != widget.covered) _compose();
  }

  void _compose() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..filterQuality = FilterQuality.none;
    canvas.drawImage(_background!, Offset.zero, paint);
    for (final entry in widget.covered.entries) {
      final combination = (entry.value, entry.key);
      final rect = digital02Rect(
        _placement.placements[combination]!['placement_xywh'],
      );
      canvas.drawImage(_prepared[combination]!, rect.topLeft, paint);
    }
    final picture = recorder.endRecording();
    final previous = _composite;
    _composite = picture.toImageSync(976, 761);
    picture.dispose();
    previous?.dispose();
  }

  @override
  void dispose() {
    _composite?.dispose();
    _background?.dispose();
    for (final image in _prepared.values) {
      image.dispose();
    }
    super.dispose();
  }

  void _finish(String sticker, Offset globalCenter) {
    final renderBox =
        _sceneKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final local = Digital02Placement.scenePoint(
      renderBox.size,
      renderBox.globalToLocal(globalCenter),
    );
    final decision = _placement.judge(local, widget.covered.keys.toSet());
    setState(() => _active = null);
    widget.onDrop(sticker, decision);
  }

  @override
  Widget build(BuildContext context) {
    final image = _composite;
    if (_failed) {
      return TextButton(
        onPressed: () {
          setState(() => _failed = false);
          _load();
        },
        child: const Text('상황 이미지를 다시 불러오기'),
      );
    }
    if (image == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      key: const Key('digital02-board-ready'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          image: true,
          label: '친구와의 채팅 캡처입니다. 가린 정보 ${widget.covered.length}/5.',
          child: AspectRatio(
            key: _sceneKey,
            aspectRatio: Digital02Placement.size.aspectRatio,
            child: DragTarget<String>(
              onWillAcceptWithDetails: (details) =>
                  widget.enabled && details.data == _active,
              onAcceptWithDetails: (details) =>
                  _finish(details.data, details.offset),
              builder: (context, candidates, rejected) => RawImage(
                key: const Key('digital02-application-scene'),
                image: image,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final reference = digital02Rect(
              widget.content.mapping['tray_reference']['full_screen_xywh'],
            );
            final width = constraints.maxWidth * reference.width / 976;
            final height = width * reference.height / reference.width;
            return Center(
              child: Container(
                key: const Key('digital02-tray'),
                width: width,
                height: height,
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F4F4),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Stack(
                  children: [
                    for (final sticker in _stickers)
                      if (!widget.covered.containsValue(sticker['sticker_id']))
                        _sticker(sticker, Size(width, height)),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _sticker(Map spec, Size tray) {
    final id = spec['sticker_id'] as String;
    final normalized = digital02Rect(spec['tray_normalized_xywh']);
    final rect = Rect.fromLTWH(
      normalized.left * tray.width,
      normalized.top * tray.height,
      normalized.width * tray.width,
      normalized.height * tray.height,
    );
    Widget image() => Image.asset(
      '$digital02Root${spec['path']}',
      width: rect.width,
      height: rect.height,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
    return Positioned.fromRect(
      rect: rect,
      child: Semantics(
        key: ValueKey('digital02-sticker-$id'),
        label: _stickerLabels[id],
        enabled: widget.enabled,
        child: Draggable<String>(
          data: id,
          maxSimultaneousDrags: widget.enabled && _active == null ? 1 : 0,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: FractionalTranslation(
            translation: const Offset(-.5, -.5),
            child: image(),
          ),
          childWhenDragging: const SizedBox.shrink(),
          onDragStarted: () => setState(() => _active = id),
          onDragEnd: (details) {
            if (!mounted || _active != id) return;
            setState(() => _active = null);
          },
          child: image(),
        ),
      ),
    );
  }
}
