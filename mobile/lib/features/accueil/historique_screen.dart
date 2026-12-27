// lib/features/accueil/historique_screen.dart
//
// Historique du chauffeur : toutes ses saisies, tous types confondus, les
// saisies pas encore envoyées en tête. Utilisé par l'accueil (4 dernières),
// l'écran « Voir tout » et la cloche (réponses du gestionnaire).

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/services/mobile_service.dart';
import '../../shared/providers/donnees_provider.dart';
import '../../shared/providers/envois_provider.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/detail_saisie.dart';
import '../../shared/widgets/liste_saisies.dart';
import '../carburant/carburant_screen.dart';
import '../controle/controle_screen.dart';
import '../entretien/entretien_screen.dart';
import '../envois/envois_screen.dart';
import '../releves/releves_screen.dart';
import '../sinistres/sinistres_screen.dart';

/// Icône, couleur et fond de chaque type de saisie
const _apparence = {
  Saisie.releves: (Icons.speed_rounded, AppColors.marine, AppColors.marineClair),
  Saisie.prises: (Icons.local_gas_station_rounded, AppColors.vert, AppColors.vertClair),
  Saisie.sinistres: (Icons.car_crash_rounded, AppColors.rouge, AppColors.rougeClair),
  Saisie.signalements: (Icons.build_rounded, AppColors.orangeTexte, AppColors.orangeClair),
  Saisie.controles: (Icons.fact_check_rounded, AppColors.vert, AppColors.vertClair),
};

const _libelles = {
  Saisie.releves: 'Relevé de kilométrage',
  Saisie.prises: 'Prise de carburant',
  Saisie.sinistres: 'Sinistre',
  Saisie.signalements: 'Problème signalé',
  Saisie.controles: 'Contrôle véhicule',
};

const _contenus = <Saisie, ContenuDetail>{
  Saisie.releves: detailReleve,
  Saisie.prises: detailPrise,
  Saisie.sinistres: detailSinistre,
  Saisie.signalements: detailSignalement,
  Saisie.controles: detailControle,
};

Saisie? _saisie(dynamic type) {
  for (final s in Saisie.values) {
    if (s.name == '$type') return s;
  }
  return null;
}

/// Ombre douce des cartes blanches de l'accueil
const ombreCarte = [BoxShadow(color: Color(0x1213294B), blurRadius: 16, offset: Offset(0, 4))];

/// Ouvre le détail d'une ligne d'historique.
void ouvrirLigne(BuildContext context, Map<String, dynamic> l) {
  final s = _saisie(l['type']);
  if (s == null) return;
  ouvrirDetail(context, s, {'id': l['id']}, _contenus[s]!);
}

/// Une ligne d'historique reçue du serveur.
class LigneHistorique extends StatelessWidget {
  final Map<String, dynamic> ligne;
  final VoidCallback? onTap;
  const LigneHistorique(this.ligne, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final l = ligne;
    final quand = lireDate(l['quand']);
    final statut = '${l['statut_display'] ?? ''}';
    return _Ligne(
      saisie: _saisie(l['type']),
      titre: '${l['titre'] ?? ''}',
      resume: [if (quand != null) jour(quand), '${l['resume'] ?? ''}'].where((t) => t.isNotEmpty).join(' · '),
      heure: quand == null ? '' : heure(quand),
      etiquette: statut.isEmpty ? null : Etiquette.ton(statut, '${l['ton'] ?? 'gris'}'),
      onTap: onTap ?? () => ouvrirLigne(context, l),
    );
  }
}

/// Une saisie gardée sur le téléphone, pas encore envoyée (ou refusée).
class LigneEnvoi extends StatelessWidget {
  final EnvoiEnAttente envoi;
  const LigneEnvoi(this.envoi, {super.key});

  @override
  Widget build(BuildContext context) {
    final refuse = envoi.etat == EtatEnvoi.refuse;
    return _Ligne(
      saisie: envoi.saisie,
      icone: refuse ? Icons.error_outline_rounded : Icons.cloud_upload_rounded,
      titre: _libelles[envoi.saisie] ?? '',
      resume: [jour(envoi.creeLe), envoi.titre].where((t) => t.isNotEmpty).join(' · '),
      heure: heure(envoi.creeLe),
      etiquette: refuse ? Etiquette.ton('Refusée : à voir', 'rouge') : Etiquette.ton("En attente d'envoi", 'orange'),
      onTap: () => ouvrirEnvois(context),
    );
  }
}

class _Ligne extends StatelessWidget {
  final Saisie? saisie;
  final IconData? icone;
  final String titre;
  final String resume;
  final String heure;
  final Widget? etiquette;
  final VoidCallback onTap;
  const _Ligne({
    required this.saisie,
    this.icone,
    required this.titre,
    required this.resume,
    required this.heure,
    this.etiquette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (ic, couleur, fond) =
        _apparence[saisie] ?? (Icons.description_rounded, AppColors.marine, AppColors.marineClair);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: fond, shape: BoxShape.circle),
              child: Icon(icone ?? ic, color: couleur, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titre, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 1),
                  Text(
                    resume,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: AppColors.texteSecondaire),
                  ),
                  if (etiquette != null) ...[const SizedBox(height: 5), etiquette!],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(heure, style: const TextStyle(fontSize: 13, color: AppColors.texteSecondaire)),
          ],
        ),
      ),
    );
  }
}

/// Carte blanche qui regroupe des lignes, séparées d'un trait.
class CarteLignes extends StatelessWidget {
  final List<Widget> lignes;
  const CarteLignes(this.lignes, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: AppColors.carte, borderRadius: BorderRadius.circular(18), boxShadow: ombreCarte),
    child: Material(
      color: Colors.transparent,
      child: Column(
        children: [
          for (var i = 0; i < lignes.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, color: Color(0xFFEDF0F5)),
            lignes[i],
          ],
        ],
      ),
    ),
  );
}

/// Écran « Voir tout » : toutes mes saisies récentes.
class HistoriqueScreen extends StatefulWidget {
  const HistoriqueScreen({super.key});
  @override
  State<HistoriqueScreen> createState() => _HistoriqueScreenState();
}

class _HistoriqueScreenState extends State<HistoriqueScreen> {
  List<Map<String, dynamic>>? _lignes;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    setState(() => _erreur = null);
    try {
      final l = await mobileService.historique();
      if (mounted) setState(() => _lignes = l);
    } catch (e) {
      if (mounted) setState(() => _erreur = messageErreurApi(e) ?? "Impossible de charger l'historique.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final envois = context.watch<EnvoisProvider>().envois;
    final lignes = _lignes;
    return Scaffold(
      backgroundColor: AppColors.fondAccueil,
      appBar: AppBar(title: const Text('Historique'), backgroundColor: AppColors.fondAccueil),
      body: RefreshIndicator(
        onRefresh: _charger,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
          children: [
            const Text(
              'Vos 50 dernières saisies, tous types confondus.',
              style: TextStyle(fontSize: 13, color: AppColors.texteSecondaire),
            ),
            const SizedBox(height: 12),
            if (envois.isNotEmpty) ...[
              CarteLignes([for (final e in envois) LigneEnvoi(e)]),
              const SizedBox(height: 14),
            ],
            if (_erreur != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  _erreur!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.rouge),
                ),
              )
            else if (lignes == null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (lignes.isEmpty && envois.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  "Aucune saisie pour l'instant.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.texteSecondaire),
                ),
              )
            else if (lignes.isNotEmpty)
              CarteLignes([for (final l in lignes) LigneHistorique(l)]),
          ],
        ),
      ),
    );
  }
}

/// Cloche : réponses du gestionnaire depuis la dernière visite.
Future<void> ouvrirNouveautes(BuildContext context) async {
  final donnees = context.read<DonneesProvider>();
  final lignes = donnees.nouveautes;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: AppColors.fondAccueil,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          children: [
            const Text('Réponses du gestionnaire', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              lignes.isEmpty
                  ? "Rien de nouveau. Quand le gestionnaire valide une prise, prend en charge un problème "
                        "ou fait avancer un sinistre, vous le verrez ici."
                  : 'Statut changé depuis votre dernière visite.',
              style: const TextStyle(fontSize: 13, color: AppColors.texteSecondaire),
            ),
            if (lignes.isNotEmpty) ...[
              const SizedBox(height: 12),
              CarteLignes([
                for (final l in lignes)
                  LigneHistorique(
                    l,
                    onTap: () {
                      Navigator.pop(ctx);
                      ouvrirLigne(context, l);
                    },
                  ),
              ]),
            ],
          ],
        ),
      ),
    ),
  );
  await donnees.marquerVues();
}
