// lib/features/accueil/accueil_screen.dart

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/donnees_provider.dart';
import '../../shared/providers/envois_provider.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/liste_saisies.dart';
import '../carburant/carburant_screen.dart';
import '../controle/controle_screen.dart';
import '../entretien/entretien_screen.dart';
import '../releves/releves_screen.dart';
import '../sinistres/sinistres_screen.dart';

/// Accueil : salutation, véhicule du jour, contrôle et raccourcis de saisie.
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
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: _Avatar(initiales: user?.initiales ?? ''),
              title: Text(user?.nomComplet ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text([user?.roleNom, user?.agenceNom]
                  .whereType<String>()
                  .join(' · ')),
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
                    style: const TextStyle(fontSize: 13, color: AppColors.orangeTexte)),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: AppColors.rouge),
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Se déconnecter'),
            ),
          ]),
        ),
      ),
    );
    if (deconnecter == true) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final date = toBeginningOfSentenceCase(
        DateFormat('EEEE d MMMM', 'fr_FR').format(DateTime.now()));

    final donnees = context.watch<DonneesProvider>();
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: donnees.charger,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(20, 20, 20, 24), children: [
        Row(children: [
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
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(date,
                  style: const TextStyle(
                      fontSize: 13, color: AppColors.texteSecondaire)),
              Text('Bonjour ${user?.prenomAffiche ?? ''},',
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3)),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        const SizedBox(height: 0),
        _CarteJour(),
        const SizedBox(height: 14),
        _CarteControle(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ControlesScreen())),
            onNouveau: () => ouvrirSaisie(context, const ControleSaisieScreen())),
        const SizedBox(height: 18),
        const Text('Que voulez-vous faire ?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2.5,
          children: [
            _Raccourci('Relever le km', Icons.speed_rounded, AppColors.marineClair, AppColors.marine,
                () => ouvrirSaisie(context, const ReleveSaisieScreen())),
            _Raccourci('Prise de carburant', Icons.local_gas_station_rounded, AppColors.vertClair, AppColors.vert,
                () => ouvrirSaisie(context, const PriseSaisieScreen())),
            _Raccourci('Signaler un problème', Icons.build_outlined, AppColors.orangeClair, AppColors.orangeTexte,
                () => ouvrirSaisie(context, const SignalementScreen())),
            _Raccourci('Déclarer un sinistre', Icons.shield_outlined, AppColors.rougeClair, AppColors.rouge,
                () => ouvrirSaisie(context, const SinistreSaisieScreen())),
          ],
        ),
      ]),
      ),
    );
  }
}

/// Carte marine : véhicule du jour, agence et activité du mois.
class _CarteJour extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final donnees = context.watch<DonneesProvider>();
    final a = donnees.accueil;
    final v = a?.vehicule;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: AppColors.marine, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(v != null ? 'VOTRE VÉHICULE' : 'VOTRE AGENCE',
            style: const TextStyle(
                fontSize: 12, letterSpacing: 0.4, fontWeight: FontWeight.w600, color: Color(0xFFB9C6DC))),
        const SizedBox(height: 4),
        Text(v?.immatriculation ?? user?.agenceNom ?? 'UbiFleet',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5)),
        Text(
            [
              if (v != null) km(v.kilometrage),
              if (v != null && user?.agenceNom != null) user!.agenceNom!,
              if (a?.chauffeur != null) 'Matricule ${a!.chauffeur!.matricule}',
            ].join(' · '),
            style: const TextStyle(fontSize: 13, color: Color(0xFFD5DEEC))),
        if (donnees.erreur != null) ...[
          const SizedBox(height: 10),
          Text(donnees.erreur!, style: const TextStyle(fontSize: 13, color: Color(0xFFFFD7D2))),
        ],
        if (a != null) ...[
          const SizedBox(height: 16),
          Row(children: [
            _Compteur('${a.relevesMois}', 'relevés\nce mois'),
            _Compteur('${a.prisesMois}', 'prises\nce mois'),
            _Compteur('${a.signalementsOuverts}', 'problèmes\nen cours'),
            _Compteur('${a.sinistresOuverts}', 'sinistres\nouverts'),
          ]),
        ],
      ]),
    );
  }
}

class _Compteur extends StatelessWidget {
  final String valeur;
  final String libelle;
  const _Compteur(this.valeur, this.libelle);

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(valeur, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.vertUbi)),
          Text(libelle, style: const TextStyle(fontSize: 11.5, height: 1.25, color: Color(0xFFD5DEEC))),
        ]),
      );
}

/// Contrôle du véhicule mis en avant (maquette).
class _CarteControle extends StatelessWidget {
  final VoidCallback onTap;
  final VoidCallback onNouveau;
  const _CarteControle({required this.onTap, required this.onNouveau});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.carte,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
            child: Row(children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: AppColors.vertClair, borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.fact_check_rounded, color: AppColors.vert, size: 26),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Contrôle véhicule', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  SizedBox(height: 2),
                  Text('Mes contrôles et leur détail. Avant de prendre la route : 2 minutes pour vérifier l\'essentiel.',
                      style: TextStyle(fontSize: 13, color: AppColors.texteSecondaire, height: 1.35)),
                ]),
              ),
              IconButton.filled(
                tooltip: 'Nouveau contrôle',
                onPressed: onNouveau,
                style: IconButton.styleFrom(backgroundColor: AppColors.vert, foregroundColor: Colors.white),
                icon: const Icon(Icons.add_rounded),
              ),
            ]),
          ),
        ),
      );
}

class _Avatar extends StatelessWidget {
  final String initiales;
  const _Avatar({required this.initiales});
  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: 23,
        backgroundColor: AppColors.marine,
        child: Text(initiales,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
      );
}

class _Raccourci extends StatelessWidget {
  final String libelle;
  final IconData icone;
  final Color fond;
  final Color couleur;
  final VoidCallback onTap;
  const _Raccourci(this.libelle, this.icone, this.fond, this.couleur, this.onTap);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.carte,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                  color: fond, borderRadius: BorderRadius.circular(12)),
              child: Icon(icone, color: couleur, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
                child: Text(libelle,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700, height: 1.25))),
          ]),
        ),
      ),
    );
  }
}
