// lib/shared/widgets/detail_saisie.dart
//
// Détail d'une saisie, ouvert depuis une liste : on affiche tout de suite la
// ligne de la liste, puis le détail complet reçu du serveur (copie gardée
// pour le relire sans réseau).

import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/services/mobile_service.dart';
import '../models/utilisateur.dart';
import '../theme/app_theme.dart';

typedef ContenuDetail = List<Widget> Function(BuildContext context, Map<String, dynamic> e);

/// Ouvre le détail d'une ligne de liste.
Future<void> ouvrirDetail(BuildContext context, Saisie saisie, Map<String, dynamic> apercu, ContenuDetail contenu) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailSaisieScreen(saisie: saisie, apercu: apercu, contenu: contenu),
      ),
    );

class DetailSaisieScreen extends StatefulWidget {
  final Saisie saisie;
  final Map<String, dynamic> apercu;
  final ContenuDetail contenu;
  const DetailSaisieScreen({super.key, required this.saisie, required this.apercu, required this.contenu});

  @override
  State<DetailSaisieScreen> createState() => _DetailSaisieScreenState();
}

class _DetailSaisieScreenState extends State<DetailSaisieScreen> {
  late Map<String, dynamic> _e = widget.apercu;
  bool _chargement = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    final id = '${widget.apercu['id'] ?? ''}';
    if (id.isEmpty) {
      setState(() => _chargement = false);
      return;
    }
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final d = await mobileService.detail(widget.saisie, id);
      if (mounted) setState(() => _e = d);
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurApi(e) ?? 'Détail complet indisponible.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      bottom: _chargement
          ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2))
          : null,
    ),
    body: SafeArea(
      child: RefreshIndicator(
        onRefresh: _charger,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            if (_erreur != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.orangeClair, borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    const Icon(Icons.wifi_off_rounded, color: AppColors.orangeTexte, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_erreur!, style: const TextStyle(color: AppColors.orangeTexte, fontSize: 13.5)),
                    ),
                    TextButton(onPressed: _charger, child: const Text('Réessayer')),
                  ],
                ),
              ),
            ...widget.contenu(context, _e),
          ],
        ),
      ),
    ),
  );
}

/// En-tête du détail : pastille, titre, sous-titre, valeur et étiquettes.
class EnteteDetail extends StatelessWidget {
  final IconData icone;
  final Color couleur;
  final Color fond;
  final String titre;
  final String? sousTitre;
  final String? valeur;
  final List<Widget> etiquettes;
  const EnteteDetail({
    super.key,
    required this.icone,
    required this.couleur,
    required this.fond,
    required this.titre,
    this.sousTitre,
    this.valeur,
    this.etiquettes = const [],
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(16)),
              child: Icon(icone, color: couleur, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titre, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                  if (sousTitre != null && sousTitre!.isNotEmpty)
                    Text(sousTitre!, style: const TextStyle(fontSize: 14, color: AppColors.texteSecondaire)),
                ],
              ),
            ),
          ],
        ),
        if (valeur != null) ...[
          const SizedBox(height: 12),
          Text(valeur!, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
        ],
        if (etiquettes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: etiquettes),
        ],
      ],
    ),
  );
}

/// Valeur affichable : null, vide ou « — » → absente.
String? texteOuRien(dynamic v) {
  if (v == null) return null;
  final t = '$v'.trim();
  return t.isEmpty || t == '—' || t == 'null' ? null : t;
}

/// Saisie hors délai : même texte que l'infobulle du web
String? texteHorsDelai(Map<String, dynamic> e) {
  if (e['saisie_hors_delai'] != true) return null;
  final par = texteOuRien(e['hors_delai_par_nom']);
  final le = lireDate(e['hors_delai_le']);
  return [
    'Saisi ou corrigé hors délai',
    if (par != null) 'par $par',
    if (le != null) 'le ${dateCourte(le)} à ${heure(le)}',
  ].join(' ');
}

/// Bloc blanc titré, avec des lignes « libellé : valeur » (les vides sont omises).
class BlocDetail extends StatelessWidget {
  final String? titre;
  final List<(String, dynamic)> lignes;
  final List<Widget> enPlus;
  const BlocDetail({super.key, this.titre, this.lignes = const [], this.enPlus = const []});

  @override
  Widget build(BuildContext context) {
    final presentes = [
      for (final (libelle, valeur) in lignes)
        if (texteOuRien(valeur) != null) (libelle, texteOuRien(valeur)!),
    ];
    if (presentes.isEmpty && enPlus.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (titre != null)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Text(
                titre!.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: AppColors.texteSecondaire,
                ),
              ),
            ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(color: AppColors.carte, borderRadius: BorderRadius.circular(18)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < presentes.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: AppColors.bordure),
                  _Ligne(presentes[i].$1, presentes[i].$2),
                ],
                if (enPlus.isNotEmpty) ...[
                  if (presentes.isNotEmpty) const Divider(height: 1, color: AppColors.bordure),
                  ...enPlus,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  final String libelle;
  final String valeur;
  const _Ligne(this.libelle, this.valeur);

  @override
  Widget build(BuildContext context) {
    // Texte long (description, remarque) : sous le libellé ; sinon à droite
    final long = valeur.length > 28 || valeur.contains('\n');
    const styleLibelle = TextStyle(fontSize: 14, color: AppColors.texteSecondaire);
    const styleValeur = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.35);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: long
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(libelle, style: styleLibelle),
                const SizedBox(height: 3),
                Text(valeur, style: styleValeur),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: Text(libelle, style: styleLibelle)),
                const SizedBox(width: 12),
                Text(valeur, style: styleValeur, textAlign: TextAlign.right),
              ],
            ),
    );
  }
}

/// Photo du serveur, avec sa légende.
class PhotoDetail {
  final String url;
  final String? legende;
  const PhotoDetail(this.url, [this.legende]);

  static PhotoDetail? depuis(dynamic url, [String? legende]) {
    final u = urlAbsolue(texteOuRien(url));
    return u == null ? null : PhotoDetail(u, legende);
  }
}

/// Vignettes ; un appui ouvre la photo en plein écran (zoom possible).
class PhotosDetail extends StatelessWidget {
  final String titre;
  final List<PhotoDetail?> photos;
  const PhotosDetail({super.key, this.titre = 'Photos', required this.photos});

  @override
  Widget build(BuildContext context) {
    final liste = photos.whereType<PhotoDetail>().toList();
    if (liste.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text(
              titre.toUpperCase(),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: AppColors.texteSecondaire,
              ),
            ),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            children: [
              for (var i = 0; i < liste.length; i++)
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      fullscreenDialog: true,
                      builder: (_) => _Visionneuse(photos: liste, depart: i),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Image(liste[i].url, fit: BoxFit.cover),
                        if (liste[i].legende != null)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            child: Container(
                              color: Colors.black54,
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              child: Text(
                                liste[i].legende!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 11.5),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Image extends StatelessWidget {
  final String url;
  final BoxFit fit;
  const _Image(this.url, {required this.fit});

  @override
  Widget build(BuildContext context) => Image.network(
    url,
    fit: fit,
    loadingBuilder: (_, enfant, progression) => progression == null
        ? enfant
        : Container(
            color: AppColors.marineClair,
            child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
    errorBuilder: (_, _, _) => Container(
      color: AppColors.marineClair,
      child: const Icon(Icons.image_not_supported_outlined, color: AppColors.texteSecondaire),
    ),
  );
}

class _Visionneuse extends StatelessWidget {
  final List<PhotoDetail> photos;
  final int depart;
  const _Visionneuse({required this.photos, required this.depart});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
    body: PageView(
      controller: PageController(initialPage: depart),
      children: [
        for (final p in photos)
          Column(
            children: [
              Expanded(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(child: _Image(p.url, fit: BoxFit.contain)),
                ),
              ),
              if (p.legende != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(p.legende!, style: const TextStyle(color: Colors.white, fontSize: 15)),
                ),
            ],
          ),
      ],
    ),
  );
}
