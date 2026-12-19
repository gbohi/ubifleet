// lib/features/accueil/accueil_screen.dart

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/theme/app_theme.dart';

/// Accueil : salutation et raccourcis (les saisies arrivent ensuite).
class AccueilScreen extends StatelessWidget {
  /// Ouvre un onglet de la barre du bas (Km, Carburant…)
  final void Function(int onglet) ouvrirOnglet;
  const AccueilScreen({super.key, required this.ouvrirOnglet});

  Future<void> _menuCompte(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final user = auth.user;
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

    return SafeArea(
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 24), children: [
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
        if (user?.agenceNom != null)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                color: AppColors.marine, borderRadius: BorderRadius.circular(24)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('VOTRE AGENCE',
                  style: TextStyle(
                      fontSize: 12,
                      letterSpacing: 0.4,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB9C6DC))),
              const SizedBox(height: 4),
              Text(user!.agenceNom!,
                  style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
              if (user.roleNom != null)
                Text(user.roleNom!,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFFD5DEEC))),
            ]),
          ),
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
            _Raccourci('Relever le km', Icons.speed_rounded,
                AppColors.marineClair, AppColors.marine, () => ouvrirOnglet(1)),
            _Raccourci('Prise de carburant', Icons.local_gas_station_rounded,
                AppColors.vertClair, AppColors.vert, () => ouvrirOnglet(2)),
            _Raccourci('Déclarer un sinistre', Icons.shield_outlined,
                AppColors.rougeClair, AppColors.rouge, () => ouvrirOnglet(3)),
            _Raccourci('Signaler un problème', Icons.build_outlined,
                AppColors.orangeClair, AppColors.orangeTexte, () => ouvrirOnglet(4)),
          ],
        ),
      ]),
    );
  }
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
