import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:file_selector/file_selector.dart';

import 'save_png_native.dart' if (dart.library.js_interop) 'save_png_web.dart';

const photoFolder = 'assets/';
const defaultPhoto = '${photoFolder}Portrait1.jpg';
const characters = r' .^!*<&%$#@';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.from(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF85EBDC),
          brightness: Brightness.dark,
        ),
      ),
      home: const PortraitScreen(),
    );
  }
}

class PortraitScreen extends StatefulWidget {
  const PortraitScreen({super.key});

  @override
  State<PortraitScreen> createState() => _PortraitScreenState();
}

class _PortraitScreenState extends State<PortraitScreen> {
  _ColorPortrait? portrait;
  bool showAscii = false;
  bool generating = false;
  bool saving = false;
  bool loadingPhotos = true;
  List<String> photoPaths = [];
  String? selectedPhoto;
  Uint8List? importedPhoto;
  bool openingPhoto = false;
  String? photoListError;

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final supported = RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false);
      final paths = manifest.listAssets().where((path) {
        return path.startsWith(photoFolder) &&
            !path.substring(photoFolder.length).contains('/') &&
            supported.hasMatch(path);
      }).toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

      if (!mounted) return;
      setState(() {
        photoPaths = paths;
        if (importedPhoto == null) {
          selectedPhoto = paths.contains(defaultPhoto)
              ? defaultPhoto
              : (paths.isEmpty ? null : paths.first);
        }
        loadingPhotos = false;
      });
    } catch (error) {
      debugPrint('Could not read the photo list: $error');
      if (!mounted) return;
      setState(() {
        photoListError = 'Could not load the photo list.';
        loadingPhotos = false;
      });
    }
  }

  void _selectPhoto(String? path) {
    if (path == null || path == selectedPhoto || generating || saving) return;

    _setPhoto(path: path);
  }

  Future<void> _openPhoto() async {
    if (openingPhoto || generating || saving) return;
    setState(() => openingPhoto = true);
    try {
      final file = await openFile(acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Images',
          extensions: ['jpg', 'jpeg', 'png', 'webp'],
          uniformTypeIdentifiers: ['public.jpeg', 'public.png', 'org.webmproject.webp'],
          mimeTypes: ['image/jpeg', 'image/png', 'image/webp'],
        ),
      ]);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (mounted) _setPhoto(bytes: bytes);
    } catch (error) {
      showMessage('Could not open the photo: $error');
    } finally {
      if (mounted) setState(() => openingPhoto = false);
    }
  }

  void _setPhoto({String? path, Uint8List? bytes}) {
    final previous = portrait;
    setState(() {
      selectedPhoto = path;
      importedPhoto = bytes;
      showAscii = false;
      portrait = null;
    });
    if (previous != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
  }

  Future<void> togglePortrait() async {
    final path = selectedPhoto;
    final imported = importedPhoto;
    if ((path == null && imported == null) || openingPhoto || generating || saving) return;

    if (portrait != null) {
      setState(() => showAscii = !showAscii);
      return;
    }

    setState(() => generating = true);
    try {
      final bytes = imported ?? await _loadAssetBytes(path!);
      final result = await _makeColorPortrait(bytes);
      if (!mounted) {
        result.dispose();
        return;
      }

      setState(() {
        portrait = result;
        showAscii = true;
      });
    } catch (error) {
      showMessage('Could not generate the portrait: $error');
    } finally {
      if (mounted) setState(() => generating = false);
    }
  }

  Future<void> savePortrait() async {
    final image = portrait;
    if (image == null || saving) return;

    setState(() => saving = true);
    try {
      // Encode the rendered ASCII artwork as a PNG.
      final png = await image.encodePng();
      if (png == null) throw StateError('Could not encode the PNG.');

      final name = 'ascii_${DateTime.now().microsecondsSinceEpoch}.png';
      final bytes = png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      final message = await savePng(bytes, name);
      showMessage(message);
    } catch (error) {
      showMessage('Could not save the PNG: $error');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    portrait?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final buttons = Wrap(
      spacing: 6, runSpacing: 2,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF85EBDC),
            foregroundColor: const Color(0xFF092C2A),
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            iconSize: 17,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: Icon(showAscii ? Icons.photo_outlined : Icons.auto_awesome),
          onPressed: (selectedPhoto == null && importedPhoto == null) ||
                  openingPhoto || generating || saving
              ? null : togglePortrait,
          label: Text(generating ? 'Generating…' :
              showAscii ? 'Original photo' : 'Generate color ASCII'),
        ),
        OutlinedButton.icon(
          onPressed: openingPhoto || generating || saving ? null : _openPhoto,
          icon: const Icon(Icons.photo_library_outlined, size: 17),
          label: Text(openingPhoto ? 'Opening…' : 'Open photo'),
        ),
        if (showAscii) OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFE1D7FF),
            backgroundColor: const Color(0xFF27223D),
            side: const BorderSide(color: Color(0xFF595077)),
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 11),
            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            iconSize: 17,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: const Icon(Icons.download),
          onPressed: openingPhoto || saving ? null : savePortrait,
          label: Text(saving ? 'Saving…' : 'Save PNG'),
        ),
      ],
    );
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (loadingPhotos)
          const Text('Loading photos…')
        else if (photoPaths.isEmpty)
          Text(photoListError ?? 'Add photos to the assets folder.')
        else ...[
          const Text(
            'Choose photo',
            style: TextStyle(color: Color(0xFFCED5DE), fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF101720),
              border: Border.all(color: const Color(0xFF3A4A58)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selectedPhoto,
                isExpanded: true,
                isDense: true,
                borderRadius: BorderRadius.circular(12),
                dropdownColor: const Color(0xFF18232D),
                onChanged: openingPhoto || generating || saving ? null : _selectPhoto,
                items: [
                  for (final path in photoPaths)
                    DropdownMenuItem(
                      value: path,
                      child: Text(
                        path.substring(photoFolder.length),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 3),
        buttons,
      ],
    );
    return Scaffold(
      backgroundColor: const Color(0xff101518),
      body: SafeArea(child: AnimatedPortrait(
        photoPath: generating ? null : selectedPhoto,
        importedPhoto: generating ? null : importedPhoto,
        image: showAscii ? portrait?.glyphs : null,
        actions: actions,
      )),
    );
  }
}

enum PortraitScene { flow, float, ripple }

class AnimatedPortrait extends StatefulWidget {
  const AnimatedPortrait({
    super.key,
    required this.image,
    required this.photoPath,
    required this.importedPhoto,
    required this.actions,
  });

  final ui.Image? image;
  final String? photoPath;
  final Uint8List? importedPhoto;
  final Widget actions;

  @override
  State<AnimatedPortrait> createState() => _AnimatedPortraitState();
}

class _AnimatedPortraitState extends State<AnimatedPortrait>
    with TickerProviderStateMixin {
  late final AnimationController clock;
  late final AnimationController reveal;
  late List<_MotionTile> tiles;

  bool fill = false;
  PortraitScene scene = PortraitScene.float;
  _SnowField? snow;
  Offset? touch;
  Offset pull = Offset.zero;
  double strength = 0;
  double seconds = 0;
  double touchStarted = 0;
  int previousMicros = 0;
  bool touching = false;
  bool reduceMotion = false;
  bool initialized = false;

  @override
  void initState() {
    super.initState();
    tiles = widget.image == null ? [] : _makeMotionTiles(widget.image!);

    if (widget.image != null) snow = _SnowField(widget.image!);
    reveal = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );

    clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    )..addListener(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion = MediaQuery.disableAnimationsOf(context);

    if (reduceMotion) {
      reveal.value = 1;
      clock.stop();
      strength = 0;
      pull = Offset.zero;
    } else if (!initialized) {
      if (widget.image != null) reveal.forward();
      if (scene == PortraitScene.float) _wakeClock();
    } else if (scene == PortraitScene.float) {
      _wakeClock();
    }

    initialized = true;
  }

  @override
  void didUpdateWidget(AnimatedPortrait oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) {
      scene = PortraitScene.float;
      touch = null;
      strength = 0;
      touching = false;
      clock.stop();
      snow = widget.image == null ? null : _SnowField(widget.image!);
      tiles = widget.image == null ? [] : _makeMotionTiles(widget.image!);
      if (widget.image != null) {
        _wakeClock();
        _replay();
      }
    }
  }

  void _wakeClock() {
    if (widget.image == null || reduceMotion || clock.isAnimating) return;
    previousMicros = 0;
    clock.repeat();
  }

  void _tick() {
    final now = clock.lastElapsedDuration?.inMicroseconds ?? 0;
    final dt = previousMicros == 0
        ? 1 / 60
        : ((now - previousMicros) / 1000000).clamp(0.0, 0.05).toDouble();
    previousMicros = now;
    seconds += dt;

    if (touching) {
      strength += (1 - strength) * (1 - math.exp(-14 * dt));
      // A single drag gradually settles if the finger stops moving.
      pull = pull * math.exp(-4 * dt);
    } else {
      strength *= math.exp(-6 * dt);
      pull = pull * math.exp(-5 * dt);
    }

    if (!touching && strength < 0.005 && scene != PortraitScene.float) {
      strength = 0;
      pull = Offset.zero;
      clock.stop();
    }
  }

  void _moveTo(Offset position, {bool fresh = false}) {
    if (reduceMotion) return;

    final previous = touch;
    if (fresh || !touching || previous == null) {
      touchStarted = seconds;
      pull = Offset.zero;
    } else {
      final delta = position - previous;
      pull = Offset(
        (pull.dx + delta.dx * 1.6).clamp(-110.0, 110.0).toDouble(),
        (pull.dy + delta.dy * 1.6).clamp(-110.0, 110.0).toDouble(),
      );
    }

    touch = position;
    touching = true;
    _wakeClock();
  }

  void _release() {
    touching = false;
  }

  void _changeScene(PortraitScene next) {
    setState(() {
      scene = next;
      touch = null;
      touching = false;
      pull = Offset.zero;
      strength = 0;
    });

    _replay();
    if (scene == PortraitScene.float) {
      _wakeClock();
    } else {
      clock.stop();
    }
  }

  void _replay() {
    if (!reduceMotion) reveal.forward(from: 0);
  }

  @override
  void dispose() {
    clock.dispose();
    reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.image;

    final fit = fill ? BoxFit.cover : BoxFit.contain;
    final path = widget.photoPath;
    final imported = widget.importedPhoto;
    Widget? preview;
    if (imported != null || path != null) {
      final ImageProvider provider =
          imported != null ? MemoryImage(imported) : AssetImage(path!);
      preview = Image(
        image: provider,
        fit: fit,
        errorBuilder: (context, error, stackTrace) => const Center(
          child: Text('Could not display this photo.'),
        ),
      );
    }
    final content = image == null
        ? SizedBox.expand(child: preview)
        : SizedBox.expand(child: FittedBox(
            fit: fit,
            child: MouseRegion(
              onHover: (e) => _moveTo(e.localPosition),
              onExit: (_) => _release(),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => _moveTo(e.localPosition, fresh: true),
                onPointerMove: (e) => _moveTo(e.localPosition),
                onPointerUp: (_) => _release(),
                onPointerCancel: (_) => _release(),
                child: CustomPaint(
                  size: Size(image.width.toDouble(), image.height.toDouble()),
                  painter: _InteractivePortraitPainter(this),
                ),
              ),
            ),
          ));
    final stage = ColoredBox(color: Colors.black, child: ClipRect(child: content));
    final controls = Container(
      margin: const EdgeInsets.all(6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1C3036), Color(0xFF1B1B2A)],
        ),
        border: Border.all(color: const Color(0xFF3A4A58)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ASCII Camera',
            style: TextStyle(
              color: Color(0xFFF1FAF9),
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          widget.actions,
          Wrap(
            spacing: 4,
            runSpacing: 0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (image != null) for (final item in PortraitScene.values)
                ChoiceChip(
                  backgroundColor: const Color(0xFF202631),
                  selectedColor: const Color(0xFF51436A),
                  showCheckmark: false,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  labelStyle: TextStyle(
                    color: scene == item ? const Color(0xFFE1D7FF) : null,
                    fontSize: 13,
                  ),
                  side: BorderSide(
                    color: scene == item
                        ? const Color(0xFFA68BCF)
                        : const Color(0xFF44505E),
                  ),
                  label: Text(switch (item) {
                    PortraitScene.flow => 'Flow',
                    PortraitScene.ripple => 'Ripple',
                    PortraitScene.float => 'Float',
                  }),
                  selected: scene == item,
                  onSelected: (_) => _changeScene(item),
                ),
              IconButton(
                tooltip: fill ? 'Fit whole photo' : 'Fill preview',
                onPressed: () => setState(() => fill = !fill),
                iconSize: 19,
                color: const Color(0xFF85EBDC),
                icon: Icon(fill ? Icons.fit_screen : Icons.fullscreen),
              ),
            ],
          ),
        ],
      ),
    );
    return LayoutBuilder(builder: (context, bounds) {
      if (bounds.maxWidth >= 720) {
        return Row(children: [
          Expanded(child: SizedBox.expand(child: stage)),
          SizedBox(width: 252, child: Center(child: SingleChildScrollView(child: controls))),
        ]);
      }
      return Column(children: [
        Expanded(child: SizedBox.expand(child: stage)),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: bounds.maxHeight * 0.45),
          child: SingleChildScrollView(child: controls),
        ),
      ]);
    });
  }
}

class _MotionTile {
  const _MotionTile(this.rect, this.appearsAt);

  final Rect rect;
  final double appearsAt;
}

List<_MotionTile> _makeMotionTiles(ui.Image image) {
  final width = image.width.toDouble();
  final height = image.height.toDouble();
  final origin = Offset(width * 0.5, height * 0.42);
  final radius = math.sqrt(
    math.pow(width / 2, 2) + math.pow(height * 0.58, 2),
  );

  final random = math.Random(42);
  final result = <_MotionTile>[];

  // Your converter uses 6 × 10 pixels per character.
  // Move four letters in a row together to keep the interaction lightweight.
  const tileWidth = 24.0;
  const tileHeight = 10.0;

  for (double y = 0; y < height; y += tileHeight) {
    for (double x = 0; x < width; x += tileWidth) {
      final rect = Rect.fromLTWH(
        x,
        y,
        math.min(tileWidth, width - x),
        math.min(tileHeight, height - y),
      );
      final distance = (rect.center - origin).distance / radius;
      result.add(_MotionTile(rect, distance * 0.67 + random.nextDouble() * 0.18));
    }
  }

  return result;
}

// Each source rectangle is exactly one colored glyph from the 6 × 10 atlas grid.
class _SnowField {
  final int count;
  late final Float32List rects, transforms, delays, flights, phases, winds;
  final Paint ink = Paint()
    ..filterQuality = FilterQuality.low;

  _SnowField(ui.Image image)
      : count = (image.width ~/ 6) * (image.height ~/ 10) {
    rects = Float32List(count * 4);
    transforms = Float32List(count * 4);
    delays = Float32List(count);
    flights = Float32List(count);
    phases = Float32List(count);
    winds = Float32List(count);
    final random = math.Random(37);
    final cols = image.width ~/ 6;
    for (var i = 0; i < count; i++) {
      final x = (i % cols) * 6.0;
      final y = (i ~/ cols) * 10.0;
      final k = 4 * i;
      rects[k] = x;
      rects[k + 1] = y;
      rects[k + 2] = x + 6;
      rects[k + 3] = y + 10;
      // Lower rows start earlier, so the face collects from the bottom up.
      delays[i] = (1 - y / image.height) * 0.30 + random.nextDouble() * 0.19;
      flights[i] = 0.48 + 0.23 * y / image.height + random.nextDouble() * 0.04;
      if (i % 41 == 0) delays[i] = -0.035;
      phases[i] = random.nextDouble() * 2 * math.pi;
      winds[i] = 12 + random.nextDouble() * 36;
    }
  }

  void draw(Canvas canvas, ui.Image image, double progress, double seconds, bool floatScene) {
    final cols = image.width ~/ 6;
    final rows = image.height ~/ 10;
    final blend = floatScene ? 1.0 : ((1 - progress) * 5).clamp(0.0, 1.0).toDouble();
    final waveY = List<double>.generate(cols, (col) =>
        math.sin(((col ~/ 4) * 24 + 12) / image.width * 7 + seconds * 0.85) * 9 * blend);
    final waveX = List<double>.generate(rows, (row) =>
        math.sin((row * 10 + 5) / image.height * 5 + seconds * 0.6) * 3 * blend);
    for (var i = 0; i < count; i++) {
      final k = i * 4;
      final x = rects[k] + waveX[i ~/ cols];
      final y = rects[k + 1] + waveY[i % cols];
      final t = ((progress - delays[i]) / flights[i]).clamp(0.0, 1.0).toDouble();
      if (t == 0 || t == 1) {
        transforms[k] = 1;
        transforms[k + 1] = 0;
        transforms[k + 2] = x;
        transforms[k + 3] = t == 0 ? -20.0 : y;
        continue;
      }

      final remaining = 1 - t;
      final phase = phases[i];
      final sway = math.sin(phase + t * 8) * winds[i] +
          math.sin(progress * 10 + y / image.height * 3) * 16;
      final angle = math.sin(phase + t * 9) * remaining * 0.55;
      final scale = 0.65 + t * 0.35;
      transforms[k] = scale * math.cos(angle);
      transforms[k + 1] = scale * math.sin(angle);
      transforms[k + 2] = x + sway * remaining;
      transforms[k + 3] = -14 + (y + 14) * t;
    }
    canvas.drawRawAtlas(image, transforms, rects, null, null, null, ink);
  }
}

class _InteractivePortraitPainter extends CustomPainter {
  _InteractivePortraitPainter(this.state)
      : super(repaint: Listenable.merge([state.clock, state.reveal]));

  final _AnimatedPortraitState state;

  @override
  void paint(Canvas canvas, Size size) {
    final image = state.widget.image;
    if (image == null) return;
    final progress = state.reveal.value;
    final paint = Paint()..filterQuality = FilterQuality.low;

    canvas.drawColor(const Color(0xFF060608), BlendMode.src);
    if (progress < 1 && !state.reduceMotion) {
      final floatScene = state.scene == PortraitScene.float;
      final elapsed = progress * state.reveal.duration!.inMilliseconds / 1000;

      canvas.save();
      _applyRevealMotion(canvas, size, progress, elapsed);
      state.snow?.draw(
        canvas, image, progress, floatScene ? state.seconds : elapsed, floatScene,
      );
      canvas.restore();
      return;
    }

    // A resting portrait only needs one draw.
    if (progress >= 1 &&
        (state.reduceMotion ||
            (state.strength == 0 && state.scene != PortraitScene.float))) {
      canvas.drawImage(image, Offset.zero, paint);
      return;
    }

    final positions = <ui.RSTransform>[];
    final sources = <Rect>[];
    final touch = state.touch;
    final radius = size.width * 0.23;
    final seconds = state.seconds;

    for (final tile in state.tiles) {
      final age = progress - tile.appearsAt;
      if (age < 0) continue;

      final rect = tile.rect;
      final center = rect.center;
      final arrival = (age / 0.15).clamp(0.0, 1.0).toDouble();
      final scale = 0.18 + 0.82 * arrival;

      double dx = 0;
      double dy = (1 - arrival) * 12;

      if (state.scene == PortraitScene.float && !state.reduceMotion) {
        // Different parts of the face rise and fall at different times.
        dy += math.sin(center.dx / size.width * 7 + seconds * 0.85) * 9;
        dx += math.sin(center.dy / size.height * 5 + seconds * 0.6) * 3;
      }

      if (touch != null && state.strength > 0) {
        final offset = center - touch;
        final distance = offset.distance;

        if (distance < radius) {
          final falloff = 1 - distance / radius;
          final influence = falloff * falloff * state.strength;

          if (state.scene == PortraitScene.ripple) {
            final wave = math.sin(
              distance / radius * 14 - (seconds - state.touchStarted) * 8,
            );
            if (distance > 0.1) {
              final push = 18 * wave * influence / distance;
              dx += offset.dx * push;
              dy += offset.dy * push;
            }
          } else {
            dx += state.pull.dx * influence;
            dy += state.pull.dy * influence;
            // A subtle lift gives feedback even when you hold one spot.
            dy -= 8 * influence;
          }
        }
      }

      sources.add(rect);
      positions.add(ui.RSTransform(
        scale,
        0,
        rect.left + dx + rect.width * (1 - scale) / 2,
        rect.top + dy + rect.height * (1 - scale) / 2,
      ));
    }

    canvas.drawAtlas(image, positions, sources, null, null, null, paint);
  }

  void _applyRevealMotion(
    Canvas canvas, Size size, double progress, double elapsed,
  ) {
    // Bring the photo and falling letters through the same camera motion.
    // The pose returns to identity before handing over to the interactive scene.
    final envelope = 1 - Curves.easeInOut.transform(progress);
    final drift = math.sin(elapsed * 1.9) * envelope;
    final lift = math.sin(elapsed * 1.3) * envelope;
    final zoom = 1 + 0.07 * math.sin(math.pi * progress) * envelope;
    final center = size.center(Offset.zero);

    canvas.translate(
      center.dx + size.width * 0.027 * drift,
      center.dy - size.height * 0.022 * lift,
    );
    canvas.rotate(0.017 * drift);
    canvas.scale(zoom);
    canvas.translate(-center.dx, -center.dy);
  }

  @override
  bool shouldRepaint(_InteractivePortraitPainter oldDelegate) => true;
}

class _ColorPortrait {
  const _ColorPortrait(this.width, this.height, this.glyphs);

  final int width;
  final int height;
  final ui.Image glyphs;

  Future<ByteData?> encodePng() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final bounds = ui.Rect.fromLTWH(
      0, 0, width.toDouble(), height.toDouble(),
    );
    canvas.drawColor(const ui.Color(0xFF060608), ui.BlendMode.src);
    canvas.drawImageRect(
      glyphs, _imageBounds(glyphs), bounds,
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );

    final picture = recorder.endRecording();
    try {
      final output = await picture.toImage(width, height);
      try {
        return await output.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        output.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  void dispose() {
    glyphs.dispose();
  }
}

ui.Rect _imageBounds(ui.Image image) => ui.Rect.fromLTWH(
  0, 0, image.width.toDouble(), image.height.toDouble(),
);

Future<Uint8List> _loadAssetBytes(String path) async {
  final asset = await rootBundle.load(path);
  return asset.buffer.asUint8List(
    asset.offsetInBytes,
    asset.lengthInBytes,
  );
}

Future<_ColorPortrait> _makeColorPortrait(Uint8List bytes) async {
  final photoCodec = await ui.instantiateImageCodec(bytes);
  try {
    final photo = (await photoCodec.getNextFrame()).image;
    final width = photo.width;
    final height = photo.height;
    photo.dispose();

    final glyphs = await _makeGlyphLayer(bytes, width, height);
    return _ColorPortrait(width, height, glyphs);
  } finally {
    photoCodec.dispose();
  }
}

Future<ui.Image> _makeGlyphLayer(
  Uint8List bytes,
  int photoWidth,
  int photoHeight,
) async {
  const cellWidth = 6;
  const cellHeight = 10;
  const maxColumns = 200;
  final targetColumns = math.min(maxColumns, photoWidth);
  final targetRows = math.max(
    1,
    (photoHeight / photoWidth * targetColumns * cellWidth / cellHeight).round(),
  );

  // Sample directly at the character grid size, with one pixel per glyph.
  final codec = await ui.instantiateImageCodec(
    bytes,
    targetWidth: targetColumns,
    targetHeight: targetRows,
    allowUpscaling: false,
  );

  try {
    final frame = await codec.getNextFrame();
    final source = frame.image;

    try {
      final pixels = await source.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (pixels == null) throw StateError('Could not read the photo.');

      final columns = source.width;
      final rows = source.height;
      final atlas = await makeCharacterStrip(cellWidth, cellHeight);

      try {
        final transforms = <ui.RSTransform>[];
        final rectangles = <ui.Rect>[];
        final colors = <ui.Color>[];
        // Lift shadow colors for legibility against the final dark canvas.
        final brightPeaks = List<int>.generate(256, (value) {
          return (22 + 233 * math.pow(value / 255, 0.58)).round();
        });

        for (var row = 0; row < rows; row++) {
          for (var col = 0; col < columns; col++) {
            final i = (row * columns + col) * 4;
            final r = pixels.getUint8(i);
            final g = pixels.getUint8(i + 1);
            final b = pixels.getUint8(i + 2);

            final light = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255;
            final peak = math.max(r, math.max(g, b));
            if (peak == 0) continue;
            final gain = brightPeaks[peak] / peak;
            final index = 3 +
                (math.sqrt(light) * (characters.length - 4)).round();

            final left = (col * cellWidth).toDouble();
            final top = (row * cellHeight).toDouble();
            transforms.add(ui.RSTransform(1, 0, left, top));
            rectangles.add(ui.Rect.fromLTWH(
              (index * cellWidth).toDouble(), 0,
              cellWidth.toDouble(), cellHeight.toDouble(),
            ));
            colors.add(ui.Color.fromARGB(
              255, (r * gain).round(), (g * gain).round(), (b * gain).round(),
            ));
          }
        }

        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawAtlas(
          atlas, transforms, rectangles, colors,
          ui.BlendMode.modulate, null, ui.Paint(),
        );

        final picture = recorder.endRecording();
        try {
          return await picture.toImage(columns * cellWidth, rows * cellHeight);
        } finally {
          picture.dispose();
        }
      } finally {
        atlas.dispose();
      }
    } finally {
      source.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<ui.Image> makeCharacterStrip(int cellWidth, int cellHeight) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);

  for (var i = 3; i < characters.length; i++) {
    final painter = TextPainter(
      text: TextSpan(
        text: characters[i],
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          height: 1,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final scale = math.min(
      1.0,
      math.min(cellWidth / painter.width, cellHeight / painter.height),
    );
    final x = i * cellWidth + (cellWidth - painter.width * scale) / 2;
    final y = (cellHeight - painter.height * scale) / 2;
    canvas.save();
    canvas.clipRect(ui.Rect.fromLTWH(
      (i * cellWidth).toDouble(), 0, cellWidth.toDouble(), cellHeight.toDouble(),
    ));
    canvas.translate(x, y);
    canvas.scale(scale);
    painter.paint(canvas, Offset.zero);
    canvas.restore();
    painter.dispose();
  }

  final picture = recorder.endRecording();
  try {
    return await picture.toImage(characters.length * cellWidth, cellHeight);
  } finally {
    picture.dispose();
  }
}
