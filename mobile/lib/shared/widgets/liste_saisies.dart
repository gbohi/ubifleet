// lib/shared/widgets/liste_saisies.dart
//
// Liste paginée de « mes saisies » : tirer pour rafraîchir, chargement de
// la page suivante en bas de liste, état vide accueillant, bouton « Nouveau ».

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/api/api_client.dart';
import '../../core/services/mobile_service.dart';
import '../../features/envois/envois_screen.dart';
import '../providers/donnees_provider.dart';
import '../providers/envois_provider.dart';
import '../theme/app_theme.dart';
import 'detail_saisie.dart';

class ListeSaisies extends StatefulWidget {
  final Saisie saisie;
  final String titre;
  final String? sousTitre;
  final IconData iconeVide;
  final String messageVide;
  final String libelleNouveau;
  final Future<bool?> Function(BuildContext context) nouveau;
  final Widget Function(BuildContext context, Map<String, dynamic> e) element;
  final Color couleur;

  /// Contenu du détail ouvert au toucher d'une ligne
  final ContenuDetail? detail;

  const ListeSaisies({
    super.key,
    required this.saisie,
    required this.titre,
    this.sousTitre,
    required this.iconeVide,
    required this.messageVide,
    required this.libelleNouveau,
    required this.nouveau,
    required this.element,
    this.couleur = AppColors.marine,
    this.detail,
  });

  @override
  State<ListeSaisies> createState() => _ListeSaisiesState();
}

class _ListeSaisiesState extends State<ListeSaisies> {
  final _elements = <Map<String, dynamic>>[];
  int _page = 0;
  bool _suivante = true;
  bool _chargement = false;
  String? _erreur;
  int _version = -1;

  Future<void> _charger({bool depuisDebut = false}) async {
    if (_chargement || (!depuisDebut && !_suivante)) return;
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final page = depuisDebut ? 1 : _page + 1;
      final r = await mobileService.liste(widget.saisie, page: page);
      if (!mounted) return;
      setState(() {
        if (depuisDebut) _elements.clear();
        _elements.addAll(r.elements);
        _page = page;
        _suivante = r.suivante;
      });
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurApi(e) ?? 'Chargement impossible.');
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Nouvelle saisie envoyée (ici ou depuis l'accueil) : on recharge
    final version = context.select<DonneesProvider, int>((d) => d.version(widget.saisie));
    if (version != _version) {
      _version = version;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _charger(depuisDebut: true);
      });
    }

    final enAttente = context.watch<EnvoisProvider>().pour(widget.saisie).isNotEmpty;
    final vide = _elements.isEmpty && !enAttente && !_chargement && _erreur == null && _page > 0;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: widget.saisie.name,
        backgroundColor: widget.couleur,
        foregroundColor: Colors.white,
        onPressed: () => widget.nouveau(context),
        icon: const Icon(Icons.add_rounded),
        label: Text(widget.libelleNouveau, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _charger(depuisDebut: true),
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _charger();
              return false;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
              children: [
                Text(widget.titre,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.3)),
                if (widget.sousTitre != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(widget.sousTitre!,
                        style: const TextStyle(fontSize: 14, color: AppColors.texteSecondaire)),
                  ),
                const SizedBox(height: 16),
                // Saisies faites sans réseau, pas encore reçues par le serveur
                EnvoisDeLaListe(widget.saisie),
                for (final e in _elements)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: widget.detail == null
                        ? widget.element(context, e)
                        : _Touchable(
                            onTap: () => ouvrirDetail(context, widget.saisie, e, widget.detail!),
                            child: widget.element(context, e),
                          ),
                  ),
                if (_chargement)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_erreur != null)
                  _Message(
                    icone: Icons.wifi_off_rounded,
                    texte: _erreur!,
                    action: 'Réessayer',
                    onAction: () => _charger(depuisDebut: _elements.isEmpty),
                  ),
                if (vide) _Message(icone: widget.iconeVide, texte: widget.messageVide),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte touchable : l'effet d'appui passe au-dessus de la carte.
class _Touchable extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;
  const _Touchable({required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) => Stack(children: [
        child,
        Positioned.fill(
          child: Material(
            color: Colors.transparent,
            child: InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap),
          ),
        ),
      ]);
}

class _Message extends StatelessWidget {
  final IconData icone;
  final String texte;
  final String? action;
  final VoidCallback? onAction;
  const _Message({required this.icone, required this.texte, this.action, this.onAction});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 12),
        child: Column(children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(color: AppColors.marineClair, shape: BoxShape.circle),
            child: Icon(icone, size: 34, color: AppColors.marine),
          ),
          const SizedBox(height: 14),
          Text(texte,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, color: AppColors.texteSecondaire, height: 1.4)),
          if (action != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onAction, child: Text(action!)),
          ],
        ]),
      );
}

/// Carte d'une saisie dans une liste : pastille, titre, détails, étiquette.
class CarteSaisie extends StatelessWidget {
  final IconData icone;
  final Color couleur;
  final Color fond;
  final String titre;
  final String sousTitre;
  final String? valeur;
  final Widget? etiquette;
  const CarteSaisie({
    super.key,
    required this.icone,
    required this.couleur,
    required this.fond,
    required this.titre,
    required this.sousTitre,
    this.valeur,
    this.etiquette,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.carte, borderRadius: BorderRadius.circular(18)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(13)),
            child: Icon(icone, color: couleur, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Text(titre,
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, height: 1.25)),
                ),
                if (valeur != null) ...[
                  const SizedBox(width: 8),
                  Text(valeur!, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                ],
              ]),
              const SizedBox(height: 3),
              Text(sousTitre, style: const TextStyle(fontSize: 13, color: AppColors.texteSecondaire, height: 1.35)),
              if (etiquette != null) ...[const SizedBox(height: 8), etiquette!],
            ]),
          ),
        ]),
      );
}

/// Petite étiquette colorée (statut).
class Etiquette extends StatelessWidget {
  final String texte;
  final Color couleur;
  final Color fond;
  const Etiquette(this.texte, {super.key, required this.couleur, required this.fond});

  /// Couleurs selon un ton : vert, orange, rouge, bleu ou gris
  factory Etiquette.ton(String texte, String ton) {
    switch (ton) {
      case 'vert':
        return Etiquette(texte, couleur: AppColors.vertTexte, fond: AppColors.vertClair);
      case 'orange':
        return Etiquette(texte, couleur: AppColors.orangeTexte, fond: AppColors.orangeClair);
      case 'rouge':
        return Etiquette(texte, couleur: AppColors.rouge, fond: AppColors.rougeClair);
      case 'bleu':
        return Etiquette(texte, couleur: AppColors.marine, fond: AppColors.marineClair);
      default:
        return Etiquette(texte, couleur: AppColors.texteSecondaire, fond: const Color(0xFFEDEAE3));
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(20)),
        child: Text(texte, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: couleur)),
      );
}

/// Ouvre un écran de saisie en plein écran ; vrai si une saisie a été envoyée.
Future<bool?> ouvrirSaisie(BuildContext context, Widget ecran) =>
    Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ecran, fullscreenDialog: true));
