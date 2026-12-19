// lib/features/auth/login_screen.dart
//
// Connexion, d'après la maquette : en-tête bleu marine avec le logo,
// feuille beige qui remonte sur l'en-tête avec le formulaire.

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/widgets/logo_ubi.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifiantCtrl = TextEditingController();
  final _motDePasseCtrl = TextEditingController();
  bool _masque = true;

  // L'erreur du serveur disparaît dès que l'utilisateur corrige sa saisie
  bool _erreurMasquee = false;

  @override
  void dispose() {
    _identifiantCtrl.dispose();
    _motDePasseCtrl.dispose();
    super.dispose();
  }

  void _onSaisie(String _) {
    if (!_erreurMasquee) setState(() => _erreurMasquee = true);
  }

  Future<void> _soumettre() async {
    final auth = context.read<AuthProvider>();
    if (auth.loading) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() => _erreurMasquee = false);
    // La navigation suit AuthProvider (voir main.dart)
    await auth.login(_identifiantCtrl.text.trim(), _motDePasseCtrl.text);
  }

  Widget _libelle(String texte) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(texte,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.libelle)),
      );

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final erreur = auth.error != null && !_erreurMasquee ? auth.error : null;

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
                      const Text('Prêt pour la route ?',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5)),
                      const SizedBox(height: 10),
                      Text(
                          'Connectez-vous pour noter vos km, vos prises de '
                          'carburant et signaler un souci en quelques secondes.',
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
                      if (erreur != null)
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
                                child: Text(erreur,
                                    style: const TextStyle(
                                        color: AppColors.rouge, fontSize: 13))),
                          ]),
                        ),
                      _libelle('Matricule'),
                      TextFormField(
                        controller: _identifiantCtrl,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        onChanged: _onSaisie,
                        decoration: const InputDecoration(
                          hintText: 'Votre matricule',
                          prefixIcon: Icon(Icons.badge_outlined),
                          helperText: 'Le numéro inscrit sur votre badge',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Le matricule est requis'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      _libelle('Mot de passe'),
                      TextFormField(
                        controller: _motDePasseCtrl,
                        obscureText: _masque,
                        textInputAction: TextInputAction.done,
                        onChanged: _onSaisie,
                        onFieldSubmitted: (_) => _soumettre(),
                        decoration: InputDecoration(
                          hintText: 'Votre mot de passe',
                          prefixIcon: const Icon(Icons.lock_outline_rounded),
                          suffixIcon: IconButton(
                            tooltip: _masque
                                ? 'Afficher le mot de passe'
                                : 'Masquer le mot de passe',
                            icon: Icon(_masque
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined),
                            onPressed: () => setState(() => _masque = !_masque),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Le mot de passe est requis'
                            : null,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: auth.loading ? null : _soumettre,
                        child: auth.loading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                    semanticsLabel: 'Connexion en cours'))
                            : const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                    Text('Se connecter'),
                                    SizedBox(width: 8),
                                    Icon(Icons.arrow_forward_rounded, size: 20),
                                  ]),
                      ),
                      const SizedBox(height: 20),
                      const Text('Mot de passe oublié ?',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13, color: AppColors.texteSecondaire)),
                      const Text(
                          'Votre gestionnaire de parc peut le réinitialiser.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.marine)),
                    ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
