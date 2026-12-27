// lib/features/entretien/entretien_screen.dart
//
// Problèmes signalés par le chauffeur : le gestionnaire les reçoit comme
// interventions d'entretien, avec une priorité tirée de « Pouvez-vous rouler ? ».

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/services/mobile_service.dart';
import '../../shared/models/mobile.dart';
import '../../shared/providers/donnees_provider.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/detail_saisie.dart';
import '../../shared/widgets/formulaire.dart';
import '../../shared/widgets/liste_saisies.dart';

/// Couleur du statut ; le libellé est celui du serveur, le même que sur le web
const _tonsStatut = {
  'planifie': 'bleu',
  'en_cours': 'orange',
  'attente_piece': 'orange',
  'termine': 'vert',
  'annule': 'gris',
};

class EntretienScreen extends StatelessWidget {
  const EntretienScreen({super.key});

  @override
  Widget build(BuildContext context) => ListeSaisies(
    saisie: Saisie.signalements,
    titre: 'Entretien',
    sousTitre: 'Les problèmes que vous avez signalés',
    iconeVide: Icons.build_circle_outlined,
    messageVide: 'Aucun problème signalé.\nUn bruit, un voyant ? Prévenez le gestionnaire.',
    libelleNouveau: 'Signaler',
    couleur: AppColors.orangeTexte,
    nouveau: (ctx) => ouvrirSaisie(ctx, const SignalementScreen()),
    detail: _detail,
    element: (_, e) {
      final (texte, ton) = ('${e['statut_display'] ?? e['statut'] ?? ''}', _tonsStatut['${e['statut']}'] ?? 'gris');
      final description = '${e['description'] ?? ''}'.trim();
      return CarteSaisie(
        icone: Icons.build_rounded,
        couleur: AppColors.orangeTexte,
        fond: AppColors.orangeClair,
        titre: '${e['zone_probleme_display'] ?? e['type_nom'] ?? ''} · ${e['vehicule_immat'] ?? ''}',
        sousTitre: [
          'Constaté ${jourHeure(lireDate(e['constate_le'] ?? e['date_planifiee'])).toLowerCase()}',
          if (description.isNotEmpty) description,
        ].join('\n'),
        etiquette: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            Etiquette.ton(texte, ton),
            if (e['etat_roulage'] == 'immobilise') Etiquette.ton('Immobilisé', 'rouge'),
          ],
        ),
      );
    },
  );
}

/// Détail (Problème signalé) : ouvert aussi depuis l'historique de l'accueil
const ContenuDetail detailSignalement = _detail;

List<Widget> _detail(BuildContext context, Map<String, dynamic> e) {
  final (texte, ton) = ('${e['statut_display'] ?? e['statut'] ?? ''}', _tonsStatut['${e['statut']}'] ?? 'gris');
  String? date(dynamic v) => DateTime.tryParse('${v ?? ''}') == null ? null : dateCourte(DateTime.parse('$v'));
  return [
    EnteteDetail(
      icone: Icons.build_rounded,
      couleur: AppColors.orangeTexte,
      fond: AppColors.orangeClair,
      titre: '${e['zone_probleme_display'] ?? e['type_nom'] ?? ''}',
      sousTitre: '${e['vehicule_immat'] ?? ''}',
      etiquettes: [
        Etiquette.ton(texte, ton),
        if (e['etat_roulage'] == 'immobilise') Etiquette.ton('Immobilisé', 'rouge'),
      ],
    ),
    BlocDetail(
      titre: 'Problème signalé',
      lignes: [
        ('Constaté le', jourHeure(lireDate(e['constate_le']))),
        ('Partie du véhicule', e['zone_probleme_display']),
        ('Peut-il rouler ?', e['etat_roulage_display']),
        ('Priorité', e['priorite_display']),
        ('Description', e['description']),
      ],
    ),
    BlocDetail(
      titre: 'Suivi',
      lignes: [
        ('Où en est-on ?', texte),
        ('Garage', e['prestataire_nom']),
        ('Début des travaux', date(e['date_debut'])),
        ('Fin des travaux', date(e['date_fin'])),
        ('Travaux effectués', e['rapport_intervention']),
      ],
    ),
    PhotosDetail(photos: [for (final p in (e['photos'] as List? ?? const [])) PhotoDetail.depuis((p as Map)['url'])]),
  ];
}

class SignalementScreen extends StatefulWidget {
  const SignalementScreen({super.key});
  @override
  State<SignalementScreen> createState() => _SignalementScreenState();
}

/// Réponses à « Pouvez-vous encore rouler ? »
const _etats = [
  (
    'ok',
    'Oui, sans souci pour l\'instant',
    Icons.sentiment_satisfied_alt_rounded,
    AppColors.vertTexte,
    AppColors.vertClair,
  ),
  ('a_voir', 'Oui, mais il faut voir vite', Icons.schedule_rounded, AppColors.orangeTexte, AppColors.orangeClair),
  ('immobilise', 'Non, le véhicule est immobilisé', Icons.block_rounded, AppColors.rouge, AppColors.rougeClair),
];

class _SignalementScreenState extends State<SignalementScreen> {
  final _description = TextEditingController();
  VehiculeCourt? _vehicule;
  DateTime _quand = DateTime.now();
  String? _zone;
  String? _etat;
  List<String> _fichiers = [];
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    _vehicule = context.read<DonneesProvider>().vehiculeHabituel;
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _envoyer() async {
    final erreurs = <String>[
      if (_vehicule == null) 'Choisissez le véhicule.',
      if (_zone == null) 'Indiquez ce que ça concerne.',
      if (_etat == null) 'Dites si vous pouvez encore rouler.',
      if (_description.text.trim().isEmpty) 'Décrivez le problème en quelques mots.',
    ];
    if (erreurs.isNotEmpty) return afficherMessage(context, erreurs.first, erreur: true);
    setState(() => _envoi = true);
    final ok = await envoyerSaisie(
      context,
      Saisie.signalements,
      {
        'vehicule': _vehicule!.id,
        'constate_le': dateHeureApi(_quand),
        'zone_probleme': _zone,
        'etat_roulage': _etat,
        'description': _description.text.trim(),
      },
      fichiers: _fichiers,
      titre: _vehicule!.immatriculation,
      detail: 'Problème signalé · ${jourHeure(_quand)}',
      succes: 'Problème signalé au gestionnaire',
    );
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ref = context.watch<DonneesProvider>().referentiels;
    return Scaffold(
      appBar: AppBar(title: const Text('Signaler un problème')),
      bottomNavigationBar: BoutonEnvoi(
        libelle: 'Envoyer au gestionnaire',
        enCours: _envoi,
        couleur: AppColors.marine,
        onPressed: _envoyer,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const Libelle('Véhicule'),
          ChampVehicule(valeur: _vehicule, onChanged: (v) => setState(() => _vehicule = v)),
          ChampDateHeure(valeur: _quand, libelleDate: 'Constaté le', onChanged: (d) => setState(() => _quand = d)),
          const Libelle('Ça concerne quoi ?'),
          Puces(
            options: ref.zonesProbleme,
            valeur: _zone,
            couleur: AppColors.orangeTexte,
            onChanged: (z) => setState(() => _zone = z),
          ),
          const Libelle('Pouvez-vous encore rouler ?'),
          for (final (code, texte, icone, couleur, fond) in _etats)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: _etat == code ? fond : AppColors.carte,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _etat = code),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _etat == code ? couleur : AppColors.bordure, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        Icon(icone, color: couleur),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            texte,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _etat == code ? couleur : AppColors.texte,
                            ),
                          ),
                        ),
                        Icon(
                          _etat == code ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                          color: _etat == code ? couleur : AppColors.bordure,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const Libelle('Décrivez ce que vous ressentez'),
          TextField(
            controller: _description,
            maxLines: 5,
            minLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Ex. ça grince à l\'avant quand je freine, surtout le matin.'),
          ),
          const Libelle('Photo ou facture', facultatif: true),
          PiecesJointes(fichiers: _fichiers, onChanged: (f) => setState(() => _fichiers = f)),
        ],
      ),
    );
  }
}
