import 'package:flutter/material.dart';
import '../models/observation.dart';

class ObservationPhoto extends StatelessWidget {
  const ObservationPhoto(
    this.observation, {
    super.key,
    this.fit = BoxFit.cover,
  });
  final Observation observation;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final bytes = observation.photoBytes;
    if (bytes != null && bytes.isNotEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 720.0;
          return Image.memory(
            bytes,
            fit: fit,
            gaplessPlayback: true,
            cacheWidth: (width * MediaQuery.devicePixelRatioOf(context))
                .round()
                .clamp(96, 2048),
          );
        },
      );
    }
    return Container(
      color: const Color(0xFFE7EEE9),
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_outlined,
        size: 48,
        color: Color(0xFF547764),
      ),
    );
  }
}

class ObservationPhotoGallery extends StatefulWidget {
  const ObservationPhotoGallery({
    super.key,
    required this.photos,
    this.initialIndex = 0,
  });

  final List<ObservationPhotoData> photos;
  final int initialIndex;

  @override
  State<ObservationPhotoGallery> createState() =>
      _ObservationPhotoGalleryState();
}

class _ObservationPhotoGalleryState extends State<ObservationPhotoGallery> {
  late int index = widget.initialIndex;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      leading: const CloseButton(),
      title: Text('Foto ${index + 1} di ${widget.photos.length}'),
    ),
    body: SizedBox.expand(
      child: InteractiveViewer(
        key: ValueKey(index),
        maxScale: 6,
        child: Center(
          child: Image.memory(widget.photos[index].bytes, fit: BoxFit.contain),
        ),
      ),
    ),
    bottomNavigationBar: widget.photos.length == 1
        ? null
        : SafeArea(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  color: Colors.white,
                  disabledColor: Colors.white38,
                  tooltip: 'Foto precedente',
                  onPressed: index > 0 ? () => setState(() => index--) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  color: Colors.white,
                  disabledColor: Colors.white38,
                  tooltip: 'Foto successiva',
                  onPressed: index < widget.photos.length - 1
                      ? () => setState(() => index++)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
  );
}
