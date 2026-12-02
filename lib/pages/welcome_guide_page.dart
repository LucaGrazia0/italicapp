import 'package:flutter/material.dart';
import '../services/photo_atlas.dart';
import '../theme/app_theme.dart';
import 'photo_atlas_page.dart';

class WelcomeGuidePage extends StatefulWidget {
  const WelcomeGuidePage({super.key, required this.onFinish, this.atlas});

  final VoidCallback onFinish;
  final PhotoAtlas? atlas;

  @override
  State<WelcomeGuidePage> createState() => _WelcomeGuidePageState();
}

class _WelcomeGuidePageState extends State<WelcomeGuidePage> {
  int index = 0;
  static const cards = [
    (
      title: 'Porta le foto sul campo',
      subtitle:
          'Scarica l’atlante una volta per vedere le immagini nelle schede delle specie anche senza connessione.',
      icon: Icons.photo_library_outlined,
      rows: [
        (
          Icons.download_rounded,
          'Scarica l’atlante',
          'Meglio con il Wi-Fi. Puoi farlo anche più tardi.',
        ),
        (
          Icons.zoom_in,
          'Confronta i dettagli',
          'Apri una scheda e tocca la foto per ingrandirla.',
        ),
      ],
    ),
    (
      title: 'Identifica con le chiavi',
      subtitle:
          'Tocca ITALIC nella barra in basso e scegli il percorso adatto al tuo campione.',
      icon: Icons.account_tree_outlined,
      rows: [
        (
          Icons.tune,
          'Chiavi di determinazione',
          'Parti da ciò che osservi. I filtri iniziali restringono il gruppo prima dei bivi.',
        ),
        (
          Icons.menu_book_outlined,
          'Chiavi per genere',
          'Usale se conosci già il genere.',
        ),
        (
          Icons.landscape_outlined,
          'Flore locali',
          'Scegli una flora per l’area di studio.',
        ),
        (
          Icons.public_outlined,
          'Chiavi dei licheni d’Italia',
          'Consulta la serie originale ITALIC.',
        ),
      ],
    ),
    (
      title: 'Dal diario al plot',
      subtitle:
          'Tocca la fotocamera per registrare il primo ritrovamento. Ritrovi le osservazioni nel Diario.',
      icon: Icons.auto_stories_outlined,
      rows: [
        (
          Icons.add_a_photo_outlined,
          'Osservazione',
          'Aggiungi foto, posizione e note. Scegli una specie o avvia una chiave.',
        ),
        (
          Icons.grid_on,
          'Plot',
          'Raggruppa più specie e foto in un’unica area di rilevamento.',
        ),
      ],
    ),
    (
      title: 'Ritrova i campioni sulla mappa',
      subtitle:
          'Tocca l’icona della mappa per vedere dove hai registrato le osservazioni con coordinate.',
      icon: Icons.map_outlined,
      rows: [
        (
          Icons.search,
          'Cerca una località',
          'Sposta la mappa in un luogo con la ricerca online.',
        ),
        (
          Icons.location_on_outlined,
          'Apri un segnalino',
          'Riapri il ritrovamento oppure usa i filtri per restringere l’elenco.',
        ),
      ],
    ),
    (
      title: 'Condividi con iNaturalist',
      subtitle:
          'Da Impostazioni apri «Condividi risultati», poi scegli iNaturalist.',
      icon: Icons.ios_share,
      rows: [
        (
          Icons.photo_outlined,
          'Scegli il ritrovamento',
          'Prepara le foto e i dati che vuoi condividere.',
        ),
        (
          Icons.fact_check_outlined,
          'Controlla prima di pubblicare',
          'Verifica nome, data e posizione in iNaturalist.',
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final card = cards[index];
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Guida rapida'),
        actions: [
          TextButton(onPressed: widget.onFinish, child: const Text('Salta')),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    key: ValueKey(index),
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: AppTheme.forest,
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              card.icon,
                              size: 32,
                              color: const Color(0xFFD8E9BB),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              card.title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              card.subtitle,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (final (icon, label, detail) in card.rows)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 3,
                            ),
                            leading: Icon(icon, color: AppTheme.forest),
                            title: Text(
                              label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(detail),
                          ),
                        ),
                      if (index == 0)
                        OutlinedButton.icon(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  PhotoAtlasPage(atlas: widget.atlas),
                            ),
                          ),
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('Apri l’atlante fotografico'),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < cards.length; i++)
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: i == index ? 20 : 6,
                              height: 6,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                color: i == index
                                    ? AppTheme.forest
                                    : AppTheme.sage,
                              ),
                            ),
                          const SizedBox(width: 8),
                          Text(
                            '${index + 1} di ${cards.length}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (index > 0) ...[
                            IconButton.outlined(
                              tooltip: 'Indietro',
                              onPressed: () => setState(() => index--),
                              icon: const Icon(Icons.arrow_back),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: FilledButton(
                              onPressed: index == cards.length - 1
                                  ? widget.onFinish
                                  : () => setState(() => index++),
                              child: Text(
                                index == cards.length - 1
                                    ? 'Apri il diario'
                                    : 'Continua',
                              ),
                            ),
                          ),
                        ],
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
  }
}

class FirstRunGuide extends StatefulWidget {
  const FirstRunGuide({super.key, required this.child, this.atlas});
  final Widget child;
  final PhotoAtlas? atlas;

  @override
  State<FirstRunGuide> createState() => _FirstRunGuideState();
}

class _FirstRunGuideState extends State<FirstRunGuide> {
  late final atlas = widget.atlas ?? PhotoAtlas.shared;
  late final seen = atlas.guideSeen();
  bool finished = false;

  Future<void> finish() async {
    try {
      await atlas.markGuideSeen();
    } catch (_) {
      // A storage failure should not keep the guide open.
    } finally {
      if (mounted) setState(() => finished = true);
    }
  }

  @override
  Widget build(BuildContext context) => finished
      ? widget.child
      : FutureBuilder<bool>(
          future: seen,
          builder: (_, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError || snapshot.data == true) return widget.child;
            return WelcomeGuidePage(atlas: atlas, onFinish: finish);
          },
        );
}
