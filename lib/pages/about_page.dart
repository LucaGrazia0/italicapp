import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../brand.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  Widget _textAsset(String title, String path) => ExpansionTile(
    title: Text(title),
    children: [
      FutureBuilder<String>(
        future: rootBundle.loadString(path),
        builder: (_, snapshot) => Padding(
          padding: const EdgeInsets.all(20),
          child: SelectableText(
            snapshot.hasError
                ? 'Testo non disponibile.'
                : snapshot.data ?? 'Caricamento…',
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Informazioni e licenze')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(AppBrand.name, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        const Text('Progetto e sviluppo: ${AppBrand.author}'),
        const Text(AppBrand.copyright),
        const Text('Versione ${AppBrand.version}'),
        const SizedBox(height: 20),
        const Text(
          'Il codice originale di Italic Go è distribuito con licenza MIT. '
          'Le chiavi, i dati scientifici e le fotografie conservano le proprie '
          'licenze e attribuzioni.',
        ),
        _textAsset('Licenza MIT · codice di Italic Go', 'assets/legal/mit.txt'),
        _textAsset(
          'Fonti e diritti dei contenuti',
          'assets/legal/third_party.txt',
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text(
            'Le chiavi ITALIC riportano titolo, autori, fonte e data di '
            'acquisizione nella pagina della chiave. Le fotografie mantengono '
            'i crediti individuali; la licenza MIT non si applica a questi contenuti.',
          ),
        ),
        OutlinedButton.icon(
          onPressed: () => showLicensePage(
            context: context,
            applicationName: AppBrand.name,
            applicationVersion: AppBrand.version,
            applicationLegalese: AppBrand.copyright,
          ),
          icon: const Icon(Icons.description_outlined),
          label: const Text('Licenze dei componenti software'),
        ),
      ],
    ),
  );
}
