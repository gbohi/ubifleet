// lib/features/accueil/accueil_screen.dart

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/donnees_provider.dart';
import '../../shared/providers/envois_provider.dart';
import '../../shared/theme/app_theme.dart';
import '../../core/services/hors_ligne.dart';
import '../../shared/widgets/liste_saisies.dart';
import '../envois/envois_screen.dart';
import 'historique_screen.dart';
import '../carburant/carburant_screen.dart';
import '../controle/controle_screen.dart';
import '../entretien/entretien_screen.dart';
import '../releves/releves_screen.dart';
import '../sinistres/sinistres_screen.dart';

/// Accueil : salutation et cloche, véhicule du jour, contrôle, raccourcis
/// de saisie et dernières saisies.
class AccueilScreen extends StatelessWidget {
  /// Ouvre un onglet de la barre du bas (Km, Carburant…)
  final void Function(int onglet) ouvrirOnglet;
  const AccueilScreen({super.key, required this.ouvrirOnglet});

  Future<void> _menuCompte(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
    final enAttente = context.read<EnvoisProvider>().envois.length;
    final deconnecter = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _Avatar(initiales: user?.initiales ?? ''),
                title: Text(user?.nomComplet ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([user?.roleNom, user?.agenceNom].whereType<String>().join(' · ')),
              ),
              if (enAttente > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    enAttente > 1
                        ? '$enAttente saisies pas encore envoyées : elles resteront sur ce téléphone '
                              'et partiront à votre prochaine connexion.'
                        : "Une saisie pas encore envoyée : elle restera sur ce téléphone "
                              'et partira à votre prochaine connexion.',
                    style: const TextStyle(fontSize: 13, color: AppColors.orangeTexte),
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: AppColors.rouge,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Se déconnecter'),
              ),
            ],
          ),
        ),
      ),
    );
    if (deconnecter == true) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final date = toBeginningOfSentenceCase(DateFormat('EEEE d MMMM', 'fr_FR').format(DateTime.now()));

    final donnees = context.watch<DonneesProvider>();
    final envois = context.watch<EnvoisProvider>().envois;
    final historique = [
      for (final e in envois) LigneEnvoi(e),
      for (final l in donnees.accueil?.historique ?? const <Map<String, dynamic>>[]) LigneHistorique(l),
    ].take(4).toList();
    return ColoredBox(
      color: AppColors.fondAccueil,
      child: SafeArea(
        child: RefreshIndicator(
          onRefresh: donnees.charger,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Mon compte',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _menuCompte(context),
                      child: _Avatar(initiales: user?.initiales ?? ''),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(date, style: const TextStyle(fontSize: 13, color: AppColors.texteSecondaire)),
                        Text(
                          'Bienvenue ${nomPropre(user?.prenomAffiche ?? '')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                        ),
                      ],
                    ),
                  ),
                  _Cloche(nombre: donnees.nouveautes.length, onTap: () => ouvrirNouveautes(context)),
                ],
              ),
              const SizedBox(height: 16),
              _CarteJour(ouvrirOnglet: ouvrirOnglet),
              const SizedBox(height: 14),
              _CarteControle(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ControlesScreen())),
                onNouveau: () => ouvrirSaisie(context, const ControleSaisieScreen()),
              ),
              const SizedBox(height: 20),
              const Text('Que voulez-vous faire ?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              // Hauteur fixe : même rendu sur un petit et un grand téléphone
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 108,
                ),
                children: [
                  _Raccourci(
                    'Relever le km',
                    Icons.speed_rounded,
                    AppColors.marineClair,
                    const Color(0xFF2F5FB3),
                    () => ouvrirSaisie(context, const ReleveSaisieScreen()),
                  ),
                  _Raccourci(
                    'Prise de carburant',
                    Icons.local_gas_station_rounded,
                    AppColors.vertClair,
                    AppColors.vert,
                    () => ouvrirSaisie(context, const PriseSaisieScreen()),
                  ),
                  _Raccourci(
                    'Signaler un problème',
                    Icons.build_rounded,
                    AppColors.orangeClair,
                    AppColors.orange,
                    () => ouvrirSaisie(context, const SignalementScreen()),
                  ),
                  _Raccourci(
                    'Déclarer un sinistre',
                    Icons.shield_rounded,
                    AppColors.rougeClair,
                    AppColors.rouge,
                    () => ouvrirSaisie(context, const SinistreSaisieScreen()),
                  ),
                ],
              ),
              if (historique.isNotEmpty) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    const Expanded(
                      child: Text('Mon historique', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: AppColors.vert),
                      onPressed: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoriqueScreen())),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Voir tout', style: TextStyle(fontWeight: FontWeight.w700)),
                          Icon(Icons.chevron_right_rounded, size: 20),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                CarteLignes(historique),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Cloche : nombre de réponses du gestionnaire pas encore vues.
class _Cloche extends StatelessWidget {
  final int nombre;
  final VoidCallback onTap;
  const _Cloche({required this.nombre, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    excludeSemantics: true,
    label: nombre > 0 ? '$nombre réponse${nombre > 1 ? 's' : ''} du gestionnaire' : 'Réponses du gestionnaire',
    child: InkResponse(
      onTap: onTap,
      radius: 24,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Icon(Icons.notifications_rounded, color: AppColors.marine, size: 26),
            if (nombre > 0)
              Positioned(
                top: 5,
                right: 4,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.rouge,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: AppColors.fondAccueil, width: 2),
                  ),
                  child: Text(
                    nombre > 9 ? '9+' : '$nombre',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Carte marine : véhicule du jour (ou agence), synchronisation et activité.
class _CarteJour extends StatelessWidget {
  final void Function(int onglet) ouvrirOnglet;
  const _CarteJour({required this.ouvrirOnglet});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final donnees = context.watch<DonneesProvider>();
    final a = donnees.accueil;
    final v = a?.vehicule;
    final matricule = a?.chauffeur != null ? 'Matricule ${a!.chauffeur!.matricule}' : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.marine, AppColors.marineFonce],
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            v != null ? 'VOTRE VÉHICULE' : 'VOTRE AGENCE',
            style: const TextStyle(
              fontSize: 12,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
              color: Color(0xFFAFC0DA),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            v?.immatriculation ?? user?.agenceNom ?? 'UbiFleet',
            style: TextStyle(
              fontSize: v != null ? 30 : 25,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            [
              if (v != null) km(v.kilometrage),
              if (v != null && user?.agenceNom != null) user!.agenceNom!,
              ?matricule,
              if (v == null && a != null) 'aucun véhicule attribué',
            ].join(' · '),
            style: const TextStyle(fontSize: 13, color: Color(0xFFC9D5E8)),
          ),
          const SizedBox(height: 10),
          const _EtatSynchro(),
          if (donnees.erreur != null) ...[
            const SizedBox(height: 10),
            Text(donnees.erreur!, style: const TextStyle(fontSize: 13, color: Color(0xFFFFD7D2))),
          ],
          if (a != null) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, thickness: 1, color: Color(0x24FFFFFF)),
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Compteur(
                    '${a.relevesMois}',
                    'relevés\nce mois',
                    couleur: const Color(0xFFF3C77B),
                    pastille: donnees.releveAFaire,
                    onTap: () => ouvrirOnglet(1),
                  ),
                  const _Separateur(),
                  _Compteur('${a.prisesMois}', 'prises\nce mois', onTap: () => ouvrirOnglet(2)),
                  const _Separateur(),
                  _Compteur(
                    '${a.signalementsOuverts}',
                    'problèmes\nen cours',
                    couleur: const Color(0xFFF7A35C),
                    pastille: donnees.problemeAVoir,
                    onTap: () => ouvrirOnglet(4),
                  ),
                  const _Separateur(),
                  _Compteur(
                    '${a.sinistresOuverts}',
                    'sinistres\nouverts',
                    couleur: const Color(0xFFF28B82),
                    onTap: () => ouvrirOnglet(3),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// État de la synchronisation ; un appui ouvre « Mes envois ».
class _EtatSynchro extends StatelessWidget {
  const _EtatSynchro();

  @override
  Widget build(BuildContext context) {
    final reseau = context.watch<HorsLigne>();
    final envois = context.watch<EnvoisProvider>();
    final attente = envois.enAttente, refuses = envois.refuses;
    final (texte, couleur, fond) = refuses > 0
        ? ('$refuses refusée${refuses > 1 ? 's' : ''} : à voir', const Color(0xFFFFC2BC), const Color(0x59B42318))
        : reseau.deconnecte
        ? (
            [reseau.autorise ? 'Hors ligne' : 'Pas de réseau', if (attente > 0) '$attente en attente'].join(' · '),
            const Color(0xFFD6DEEA),
            const Color(0x24FFFFFF),
          )
        : attente > 0
        ? ("$attente en attente d'envoi", const Color(0xFFFFC877), const Color(0x38D97706))
        : ('Synchronisé', const Color(0xFF9BE0A7), const Color(0x2E71BA7D));
    return Material(
      color: fond,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: attente + refuses > 0 ? () => ouvrirEnvois(context) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: couleur, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                texte,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: couleur),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Separateur extends StatelessWidget {
  const _Separateur();
  @override
  Widget build(BuildContext context) => const VerticalDivider(width: 1, thickness: 1, color: Color(0x24FFFFFF));
}

class _Compteur extends StatelessWidget {
  final String valeur;
  final String libelle;
  final Color couleur;
  final bool pastille;
  final VoidCallback onTap;
  const _Compteur(this.valeur, this.libelle, {this.couleur = Colors.white, this.pastille = false, required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: Text(
                    valeur,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: couleur),
                  ),
                ),
                if (pastille)
                  Container(
                    key: ValueKey('pastille $libelle'),
                    margin: const EdgeInsets.only(left: 3, top: 5),
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(color: AppColors.orange, shape: BoxShape.circle),
                  ),
              ],
            ),
            Text(libelle, style: const TextStyle(fontSize: 11.5, height: 1.25, color: Color(0xFFC9D5E8))),
          ],
        ),
      ),
    ),
  );
}

const _tonsControle = {
  'conforme': AppColors.vertTexte,
  'non_conforme': AppColors.rouge,
  'partiel': AppColors.orangeTexte,
};

/// Contrôle du véhicule : fait aujourd'hui, ou à faire.
class _CarteControle extends StatelessWidget {
  final VoidCallback onTap;
  final VoidCallback onNouveau;
  const _CarteControle({required this.onTap, required this.onNouveau});

  @override
  Widget build(BuildContext context) {
    final a = context.watch<DonneesProvider>().accueil;
    final dc = a?.dernierControle;
    final d = lireDate(dc?['date_heure']);
    final maintenant = DateTime.now();
    final fait = d != null && d.year == maintenant.year && d.month == maintenant.month && d.day == maintenant.day;
    String? ligne1;
    Color couleur1 = AppColors.orangeTexte;
    String ligne2;
    if (a == null) {
      ligne2 = "Avant de prendre la route : 2 minutes pour vérifier l'essentiel.";
    } else if (fait) {
      ligne1 = "Fait aujourd'hui à ${heure(d)} · ${dc?['statut_display'] ?? ''}";
      couleur1 = _tonsControle['${dc?['statut']}'] ?? AppColors.texteSecondaire;
      ligne2 = 'Voir le détail ou en refaire un';
    } else {
      ligne1 = "Pas encore fait aujourd'hui";
      final jours = d == null
          ? null
          : DateTime(
              maintenant.year,
              maintenant.month,
              maintenant.day,
            ).difference(DateTime(d.year, d.month, d.day)).inDays;
      ligne2 = [
        jours == null ? 'Aucun contrôle pour l’instant' : 'Dernier : ${jours == 1 ? 'hier' : 'il y a $jours jours'}',
        '2 minutes, avant le départ',
      ].join(' · ');
    }
    return Container(
      decoration: BoxDecoration(color: AppColors.carte, borderRadius: BorderRadius.circular(20), boxShadow: ombreCarte),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(color: AppColors.vertClair, borderRadius: BorderRadius.circular(15)),
                  child: Icon(
                    fait ? Icons.verified_rounded : Icons.fact_check_rounded,
                    color: AppColors.vert,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Contrôle véhicule', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      if (ligne1 != null)
                        Text(
                          ligne1,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: couleur1),
                        ),
                      Text(
                        ligne2,
                        style: const TextStyle(fontSize: 13, color: AppColors.texteSecondaire, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: IconButton.filled(
                    tooltip: 'Nouveau contrôle',
                    onPressed: onNouveau,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.vert,
                      foregroundColor: Colors.white,
                      elevation: 3,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 26),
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

class _Avatar extends StatelessWidget {
  final String initiales;
  const _Avatar({required this.initiales});
  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 25,
    backgroundColor: AppColors.marine,
    child: Text(
      initiales,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
    ),
  );
}

/// Raccourci de saisie : icône en haut, libellé centré dessous.
class _Raccourci extends StatelessWidget {
  final String libelle;
  final IconData icone;
  final Color fond;
  final Color couleur;
  final VoidCallback onTap;
  const _Raccourci(this.libelle, this.icone, this.fond, this.couleur, this.onTap);

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: AppColors.carte, borderRadius: BorderRadius.circular(18), boxShadow: ombreCarte),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(14)),
                child: Icon(icone, color: couleur, size: 26),
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  libelle,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
