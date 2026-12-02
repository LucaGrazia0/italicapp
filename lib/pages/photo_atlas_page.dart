import 'package:flutter/material.dart';
import '../services/photo_atlas.dart';

class PhotoAtlasPage extends StatefulWidget {
  const PhotoAtlasPage({super.key, this.atlas});

  final PhotoAtlas? atlas;

  @override
  State<PhotoAtlasPage> createState() => _PhotoAtlasPageState();
}

class _PhotoAtlasPageState extends State<PhotoAtlasPage> {
  late final atlas = widget.atlas ?? PhotoAtlas.shared;
  String? loadError;

  static String mb(int bytes) =>
      (bytes / 1000000).toStringAsFixed(1).replaceAll('.', ',');

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      await atlas.initialize();
    } catch (_) {
      if (mounted) {
        setState(() => loadError = 'Archivio fotografico non disponibile.');
      }
    }
  }

  Future<void> remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rimuovere l’atlante?'),
        content: const Text(
          'Verranno rimosse solo le immagini di riferimento scaricate. Le foto del diario resteranno disponibili.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Rimuovi'),
          ),
        ],
      ),
    );
    if (confirmed == true) await atlas.remove();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Atlante fotografico')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListenableBuilder(
          listenable: atlas,
          builder: (context, _) {
            final data = atlas.manifest;
            final stored = atlas.storedBytes;
            final received = stored + atlas.transferred;
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(Icons.photo_library_outlined, size: 52),
                const SizedBox(height: 20),
                Text(
                  'Foto nelle schede delle specie',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 10),
                const Text(
                  'Scarica le immagini di riferimento per confrontarle con il tuo campione anche senza rete. Puoi usare l’app mentre il download è in corso.',
                ),
                const SizedBox(height: 18),
                if (loadError != null) ...[
                  Text(
                    loadError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => loadError = null);
                      load();
                    },
                    child: const Text('Riprova'),
                  ),
                ] else if (data == null)
                  const LinearProgressIndicator(),
                if (data != null) ...[
                  Text(
                    '${data.locations.length} immagini · ${mb(data.bytes)} MB',
                  ),
                  const SizedBox(height: 12),
                  if (atlas.ready)
                    const ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.offline_pin_outlined),
                      title: Text('Atlante pronto per l’uso offline'),
                    )
                  else if (received > 0 || atlas.downloading) ...[
                    LinearProgressIndicator(value: received / data.bytes),
                    const SizedBox(height: 6),
                    Text('${mb(received)} di ${mb(data.bytes)} MB'),
                  ],
                  if (atlas.error case final message?)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        message,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (atlas.downloading)
                    OutlinedButton.icon(
                      onPressed: atlas.pause,
                      icon: const Icon(Icons.pause),
                      label: const Text('Metti in pausa'),
                    )
                  else if (!atlas.ready)
                    FilledButton.icon(
                      onPressed: atlas.removing ? null : atlas.download,
                      icon: const Icon(Icons.download),
                      label: Text(
                        stored > 0
                            ? 'Riprendi download'
                            : 'Scarica per l’uso offline',
                      ),
                    ),
                  if (stored > 0 && !atlas.downloading)
                    TextButton(
                      onPressed: atlas.removing ? null : remove,
                      child: Text(
                        atlas.removing
                            ? 'Rimozione in corso…'
                            : 'Rimuovi immagini scaricate',
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    ),
  );
}
