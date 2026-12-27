// lib/features/sinistres/sinistres_screen.dart

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/format.dart';
import '../../core/services/mobile_service.dart';
import '../../core/services/position_service.dart';
import '../../shared/models/mobile.dart';
import '../../shared/providers/donnees_provider.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/detail_saisie.dart';
import '../../shared/widgets/formulaire.dart';
import '../../shared/widgets/liste_saisies.dart';

const _tonsStatut = {
  'declare': 'bleu',
  'en_instruction': 'orange',
  'expertise': 'orange',
  'reparation': 'orange',
  'indemnise': 'vert',
  'clos': 'gris',
  'conteste': 'rouge',
};

class SinistresScreen extends StatelessWidget {
  const SinistresScreen({super.key});

  @override
  Widget build(BuildContext context) => ListeSaisies(
        saisie: Saisie.sinistres,
        titre: 'Sinistres',
        sousTitre: 'Vos déclarations et leur suivi',
        iconeVide: Icons.verified_user_outlined,
        messageVide: 'Aucun sinistre déclaré.\nBonne route, et prudence !',
        libelleNouveau: 'Déclarer',
        couleur: AppColors.rouge,
        nouveau: (ctx) => ouvrirSaisie(ctx, const SinistreSaisieScreen()),
        detail: _detail,
        element: (_, e) {
          final quand = lireDateHeure(e['date_sinistre'], e['heure_sinistre']);
          final statut = '${e['statut'] ?? ''}';
          final lieu = '${e['lieu'] ?? ''}'.trim();
          return CarteSaisie(
            icone: Icons.car_crash_rounded,
            couleur: AppColors.rouge,
            fond: AppColors.rougeClair,
            titre: '${e['type_display'] ?? ''} · ${e['vehicule_immat'] ?? ''}',
            sousTitre: [jourHeure(quand), if (lieu.isNotEmpty) lieu, 'Dossier ${e['numero_dossier'] ?? ''}'].join('\n'),
            etiquette: Etiquette.ton('${e['statut_display'] ?? statut}', _tonsStatut[statut] ?? 'gris'),
          );
        },
      );
}

const _responsabilites = {
  'total': 'Responsabilité totale',
  'partielle': 'Responsabilité partagée',
  'tiers': 'Tiers responsable',
  'force_majeure': 'Force majeure',
};

/// Détail (Sinistre) : ouvert aussi depuis l'historique de l'accueil
const ContenuDetail detailSinistre = _detail;

List<Widget> _detail(BuildContext context, Map<String, dynamic> e) {
  final quand = lireDateHeure(e['date_sinistre'], e['heure_sinistre']);
  final statut = '${e['statut'] ?? ''}';
  final pieces = [for (final p in (e['pièces_jointes'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
  final images = pieces.where((p) => p['est_image'] == true);
  final autres = pieces.where((p) => p['est_image'] != true).toList();
  String? date(dynamic v) => v == null ? null : (DateTime.tryParse('$v') == null ? null : dateCourte(DateTime.parse('$v')));
  return [
    EnteteDetail(
      icone: Icons.car_crash_rounded,
      couleur: AppColors.rouge,
      fond: AppColors.rougeClair,
      titre: '${e['type_display'] ?? ''}',
      sousTitre: '${e['vehicule_immat'] ?? ''} · Dossier ${e['numero_dossier'] ?? ''}',
      etiquettes: [
        Etiquette.ton('${e['statut_display'] ?? statut}', _tonsStatut[statut] ?? 'gris'),
        if (e['blesses'] == true) Etiquette.ton('Blessés', 'rouge'),
      ],
    ),
    BlocDetail(titre: 'Déclaration', lignes: [
      ('Date et heure', quand == null ? null : '${dateCourte(quand)} à ${heure(quand)}'),
      ('Lieu', e['lieu']),
      ('Compteur', km(lireNombre(e['kilometrage_sinistre']))),
      ('Blessés', e['blesses'] == true ? 'Oui' : 'Non'),
      ('Que s\'est-il passé ?', e['description']),
    ]),
    BlocDetail(titre: 'Autre véhicule', lignes: [
      ('Immatriculation', e['tiers_immatriculation']),
      ('Conducteur', e['tiers_nom']),
      ('Assureur', e['tiers_assureur']),
    ]),
    BlocDetail(titre: 'Suivi du dossier', lignes: [
      ('Statut', e['statut_display']),
      ('Responsabilité', _responsabilites[e['responsabilite']] ?? 'Non déterminée'), // comme sur le web
      ('N° du constat', e['numero_constat']),
      ('Déclaré à l\'assureur le', date(e['date_declaration_assureur'])),
      ('Expertise le', date(e['date_expertise'])),
      ('Clôturé le', date(e['date_cloture'])),
    ]),
    PhotosDetail(photos: [for (final p in images) PhotoDetail.depuis(p['fichier'])]),
    BlocDetail(titre: 'Documents', lignes: [
      for (final p in autres) ('${p['type_document_display'] ?? 'Document'}', p['nom']),
    ]),
  ];
}

class SinistreSaisieScreen extends StatefulWidget {
  const SinistreSaisieScreen({super.key});
  @override
  State<SinistreSaisieScreen> createState() => _SinistreSaisieScreenState();
}

class _SinistreSaisieScreenState extends State<SinistreSaisieScreen> {
  final _lieu = TextEditingController();
  final _description = TextEditingController();
  final _tiers = TextEditingController();
  VehiculeCourt? _vehicule;
  DateTime _quand = DateTime.now();
  String? _type;
  bool? _blesses;
  PositionTrouvee? _position;
  bool _localisation = false;
  List<String> _fichiers = [];
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    _vehicule = context.read<DonneesProvider>().vehiculeHabituel;
    _localiser();
  }

  @override
  void dispose() {
    _lieu.dispose();
    _description.dispose();
    _tiers.dispose();
    super.dispose();
  }

  Future<void> _localiser() async {
    setState(() => _localisation = true);
    try {
      final p = await positionService.positionActuelle();
      if (!mounted) return;
      setState(() {
        _position = p;
        if (p.adresse != null && _lieu.text.trim().isEmpty) _lieu.text = p.adresse!;
      });
    } catch (e) {
      if (mounted) afficherMessage(context, e is PositionIndisponible ? e.message : 'Position introuvable.', erreur: true);
    } finally {
      if (mounted) setState(() => _localisation = false);
    }
  }

  Future<void> _envoyer() async {
    final erreurs = <String>[
      if (_vehicule == null) 'Choisissez le véhicule.',
      if (_type == null) "Indiquez ce qui s'est passé.",
      if (_blesses == null) "Indiquez si quelqu'un est blessé.",
      if (_description.text.trim().isEmpty) 'Racontez en quelques mots ce qui s\'est passé.',
    ];
    if (erreurs.isNotEmpty) return afficherMessage(context, erreurs.first, erreur: true);
    setState(() => _envoi = true);
    final ok = await envoyerSaisie(context, Saisie.sinistres, {
        'vehicule': _vehicule!.id,
        'type_sinistre': _type,
        'date_sinistre': dateApi(_quand),
        'heure_sinistre': heureApi(_quand),
        'blesses': _blesses! ? 'true' : 'false',
        'lieu': _lieu.text.trim(),
        if (_position != null) 'latitude': _position!.latitude.toStringAsFixed(6),
        if (_position != null) 'longitude': _position!.longitude.toStringAsFixed(6),
        'tiers_immatriculation': _tiers.text.trim().toUpperCase(),
        'description': _description.text.trim(),
      }, fichiers: _fichiers,
        titre: _vehicule!.immatriculation,
        detail: 'Sinistre · ${jourHeure(_quand)}',
        succes: 'Déclaration envoyée au gestionnaire');
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ref = context.watch<DonneesProvider>().referentiels;
    return Scaffold(
      appBar: AppBar(title: const Text('Déclarer un sinistre')),
      bottomNavigationBar: BoutonEnvoi(
        libelle: 'Envoyer la déclaration',
        enCours: _envoi,
        couleur: AppColors.rouge,
        onPressed: _envoyer,
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        const Libelle('Véhicule'),
        ChampVehicule(valeur: _vehicule, onChanged: (v) => setState(() => _vehicule = v)),
        ChampDateHeure(
          valeur: _quand,
          libelleDate: 'Date du sinistre',
          onChanged: (d) => setState(() => _quand = d),
        ),
        const Libelle("Que s'est-il passé ?"),
        Puces(
          options: ref.typesSinistre,
          valeur: _type,
          couleur: AppColors.rouge,
          onChanged: (t) => setState(() => _type = t),
        ),
        const Libelle("Quelqu'un est blessé ?"),
        Puces(
          options: const [Choix('non', 'Non'), Choix('oui', 'Oui')],
          valeur: _blesses == null ? null : (_blesses! ? 'oui' : 'non'),
          couleur: AppColors.rouge,
          onChanged: (c) => setState(() => _blesses = c == 'oui'),
        ),
        if (_blesses == true)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.rougeClair, borderRadius: BorderRadius.circular(14)),
            child: const Row(children: [
              Icon(Icons.emergency_rounded, color: AppColors.rouge),
              SizedBox(width: 10),
              Expanded(
                child: Text('Appelez d\'abord les secours : SAMU 185, pompiers 180.',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.rouge)),
              ),
            ]),
          ),
        const Libelle('Lieu'),
        TextField(
          controller: _lieu,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: 'Ex. Bd de la Paix, Plateau',
            prefixIcon: const Icon(Icons.place_outlined),
            suffixIcon: _localisation
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : IconButton(
                    tooltip: 'Utiliser ma position',
                    icon: const Icon(Icons.my_location_rounded),
                    onPressed: _localiser,
                  ),
          ),
        ),
        if (_position != null)
          const Aide('Position détectée par GPS', couleur: AppColors.vertTexte, icone: Icons.gps_fixed_rounded),
        const Libelle('Autre véhicule impliqué', facultatif: true),
        TextField(
          controller: _tiers,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'Immatriculation du tiers'),
        ),
        const Libelle('Photos et documents', facultatif: true),
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text('Avant, côtés, constat amiable… (images, PDF, Word, Excel)',
              style: TextStyle(fontSize: 12.5, color: AppColors.texteSecondaire)),
        ),
        PiecesJointes(fichiers: _fichiers, onChanged: (f) => setState(() => _fichiers = f)),
        const Libelle('Racontez en quelques mots'),
        TextField(
          controller: _description,
          maxLines: 5,
          minLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ex. un véhicule m\'a heurté à l\'arrière au feu rouge'),
        ),
      ]),
    );
  }
}
