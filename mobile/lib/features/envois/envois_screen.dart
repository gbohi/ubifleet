// lib/features/envois/envois_screen.dart
//
// Saisies faites sans réseau : en attente d'envoi ou refusées par le serveur.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/services/hors_ligne.dart';
import '../../core/services/mobile_service.dart';
import '../../shared/providers/envois_provider.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/liste_saisies.dart';

({IconData icone, Color couleur, Color fond}) apparence(Saisie s) => switch (s) {
      Saisie.releves => (icone: Icons.speed_rounded, couleur: AppColors.marine, fond: AppColors.marineClair),
      Saisie.prises => (icone: Icons.local_gas_station_rounded, couleur: AppColors.vert, fond: AppColors.vertClair),
      Saisie.sinistres => (icone: Icons.shield_outlined, couleur: AppColors.rouge, fond: AppColors.rougeClair),
      Saisie.signalements => (icone: Icons.build_outlined, couleur: AppColors.orangeTexte, fond: AppColors.orangeClair),
      Saisie.controles => (icone: Icons.fact_check_outlined, couleur: AppColors.marine, fond: AppColors.marineClair),
    };

/// Saisie gardée sur le téléphone, telle qu'affichée en tête des listes.
class CarteEnvoi extends StatelessWidget {
  final EnvoiEnAttente envoi;
  final VoidCallback? onTap;
  const CarteEnvoi(this.envoi, {super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final a = apparence(envoi.saisie);
    final refuse = envoi.etat == EtatEnvoi.refuse;
    return GestureDetector(
      onTap: onTap,
      child: CarteSaisie(
        icone: a.icone,
        couleur: a.couleur,
        fond: a.fond,
        titre: envoi.titre,
        sousTitre: [
          envoi.detail,
          if (refuse && envoi.erreur != null) envoi.erreur!,
        ].where((t) => t.isNotEmpty).join('\n'),
        etiquette: refuse
            ? Etiquette.ton('Refusée par le serveur', 'rouge')
            : Etiquette.ton("En attente d'envoi", 'orange'),
      ),
    );
  }
}

/// En tête d'une liste : les saisies de ce type gardées sur le téléphone.
class EnvoisDeLaListe extends StatelessWidget {
  final Saisie saisie;
  const EnvoisDeLaListe(this.saisie, {super.key});

  @override
  Widget build(BuildContext context) {
    final envois = context.watch<EnvoisProvider>().pour(saisie);
    return Column(children: [
      for (final e in envois)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: CarteEnvoi(e, onTap: () => ouvrirEnvois(context)),
        ),
    ]);
  }
}

Future<void> ouvrirEnvois(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EnvoisScreen()));

class EnvoisScreen extends StatelessWidget {
  const EnvoisScreen({super.key});

  Future<void> _actions(BuildContext context, EnvoiEnAttente e) async {
    final envois = context.read<EnvoisProvider>();
    final choix = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.send_rounded),
            title: const Text('Renvoyer maintenant'),
            onTap: () => Navigator.pop(ctx, 'renvoyer'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline_rounded, color: AppColors.rouge),
            title: const Text('Supprimer cette saisie', style: TextStyle(color: AppColors.rouge)),
            subtitle: const Text('Elle ne sera jamais envoyée.'),
            onTap: () => Navigator.pop(ctx, 'supprimer'),
          ),
        ]),
      ),
    );
    if (choix == 'renvoyer') await envois.reessayer(e);
    if (choix == 'supprimer' && context.mounted) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Supprimer la saisie ?'),
          content: Text('${e.titre}\n${e.detail}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: AppColors.rouge),
              child: const Text('Supprimer'),
            ),
          ],
        ),
      );
      if (ok == true) await envois.supprimer(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final envois = context.watch<EnvoisProvider>();
    final reseau = context.watch<HorsLigne>();
    final liste = envois.envois;
    return Scaffold(
      appBar: AppBar(title: const Text("Saisies en attente")),
      bottomNavigationBar: liste.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                  onPressed: envois.synchronisation ? null : () => envois.synchroniser(refusees: true),
                  icon: envois.synchronisation
                      ? const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.cloud_upload_rounded),
                  label: Text(envois.synchronisation ? 'Envoi en cours…' : 'Tout envoyer maintenant'),
                ),
              ),
            ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
        Text(
          reseau.deconnecte
              ? "Pas de réseau pour l'instant. Ces saisies partiront d'elles-mêmes dès son retour ; "
                  "vous pouvez fermer l'application."
              : "Ces saisies n'ont pas encore été reçues par le serveur.",
          style: const TextStyle(fontSize: 14, color: AppColors.texteSecondaire, height: 1.4),
        ),
        const SizedBox(height: 16),
        if (liste.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Column(children: [
              Icon(Icons.cloud_done_rounded, size: 48, color: AppColors.vert),
              SizedBox(height: 10),
              Text('Tout est envoyé.', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ]),
          ),
        for (final e in liste) ...[
          CarteEnvoi(e, onTap: () => _actions(context, e)),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
            child: Text(
              'Saisie : ${jourHeure(e.creeLe)} · à envoyer avant le '
              '${dateCourte(e.creeLe.add(Duration(days: reseau.jours)))}',
              style: const TextStyle(fontSize: 12, color: AppColors.texteSecondaire),
            ),
          ),
        ],
      ]),
    );
  }
}
