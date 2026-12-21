// lib/features/auth/choix_mot_de_passe_screen.dart
//
// Première connexion : le gestionnaire a remis un mot de passe provisoire ;
// le chauffeur choisit le sien avant d'utiliser l'application (le serveur
// refuse tout le reste tant que ce n'est pas fait).

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/widgets/logo_ubi.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/theme/app_theme.dart';

/// Longueur minimale (même règle que le serveur)
const longueurMinMotDePasse = 8;

class ChoixMotDePasseScreen extends StatefulWidget {
  const ChoixMotDePasseScreen({super.key});
  @override
  State<ChoixMotDePasseScreen> createState() => _ChoixMotDePasseScreenState();
}

class _ChoixMotDePasseScreenState extends State<ChoixMotDePasseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nouveauCtrl = TextEditingController();
  final _confirmationCtrl = TextEditingController();
  bool _masque = true;
  String? _erreur;

  @override
  void dispose() {
    _nouveauCtrl.dispose();
    _confirmationCtrl.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    final auth = context.read<AuthProvider>();
    if (auth.loading) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _erreur = null);
    // Réussite : main.dart ouvre l'application (indicateur levé)
    final erreur = await auth.choisirMotDePasse(_nouveauCtrl.text);
    if (mounted && erreur != null) setState(() => _erreur = erreur);
  }

  Widget _libelle(String texte) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(texte,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.libelle)),
      );

  Widget _oeil() => IconButton(
        tooltip: _masque ? 'Afficher les mots de passe' : 'Masquer les mots de passe',
        icon: Icon(_masque
            ? Icons.visibility_outlined
            : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _masque = !_masque),
      );

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final prenom = auth.user?.prenomAffiche ?? '';
    return Scaffold(
      backgroundColor: AppColors.fond,
      body: SingleChildScrollView(
        child: Column(children: [
          // ── En-tête ───────────────────────────────────────
          Container(
            width: double.infinity,
            color: AppColors.marine,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 32, 28, 64),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SignatureUbiFleet(),
                      const SizedBox(height: 22),
                      Text('Bienvenue${prenom.isEmpty ? '' : ' $prenom'} !',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5)),
                      const SizedBox(height: 10),
                      Text(
                          'Vous vous êtes connecté avec un mot de passe '
                          'provisoire. Choisissez maintenant le vôtre : '
                          'vous seul le connaîtrez.',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 15,
                              height: 1.45)),
                    ]),
              ),
            ),
          ),

          // ── Formulaire ────────────────────────────────────
          Transform.translate(
            offset: const Offset(0, -30),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              decoration: const BoxDecoration(
                color: AppColors.fond,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: Form(
                key: _formKey,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_erreur != null)
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: AppColors.rougeClair,
                              borderRadius: BorderRadius.circular(12)),
                          child: Row(children: [
                            const Icon(Icons.error_outline_rounded,
                                color: AppColors.rouge, size: 18),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text(_erreur!,
                                    style: const TextStyle(
                                        color: AppColors.rouge, fontSize: 13))),
                          ]),
                        ),
                      _libelle('Nouveau mot de passe'),
                      TextFormField(
                        controller: _nouveauCtrl,
                        obscureText: _masque,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.newPassword],
                        decoration: InputDecoration(
                          hintText: 'Au moins $longueurMinMotDePasse caractères',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: _oeil(),
                          helperText:
                              'Évitez votre nom, votre matricule ou 12345678',
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'Choisissez un mot de passe';
                          }
                          if (v.length < longueurMinMotDePasse) {
                            return 'Au moins $longueurMinMotDePasse caractères';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      _libelle('Confirmez le mot de passe'),
                      TextFormField(
                        controller: _confirmationCtrl,
                        obscureText: _masque,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _valider(),
                        decoration: const InputDecoration(
                          hintText: 'Le même, une deuxième fois',
                          prefixIcon: Icon(Icons.lock_reset_rounded),
                        ),
                        validator: (v) => v != _nouveauCtrl.text
                            ? 'Les deux mots de passe sont différents'
                            : null,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: auth.loading ? null : _valider,
                        child: auth.loading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                    semanticsLabel: 'Enregistrement en cours'))
                            : const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                    Text('Enregistrer et continuer'),
                                    SizedBox(width: 8),
                                    Icon(Icons.arrow_forward_rounded, size: 20),
                                  ]),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: auth.loading ? null : auth.logout,
                        child: const Text('Se déconnecter'),
                      ),
                    ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
