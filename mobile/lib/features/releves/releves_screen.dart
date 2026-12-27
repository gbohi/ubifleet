// lib/features/releves/releves_screen.dart

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/lecture/lecture_photos.dart';
import '../../core/services/lecture_texte.dart';
import '../../core/services/mobile_service.dart';
import '../../shared/models/mobile.dart';
import '../../shared/providers/donnees_provider.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/detail_saisie.dart';
import '../../shared/widgets/formulaire.dart';
import '../../shared/widgets/photo_lue.dart';
import '../../shared/widgets/liste_saisies.dart';

class RelevesScreen extends StatelessWidget {
  const RelevesScreen({super.key});

  @override
  Widget build(BuildContext context) => ListeSaisies(
    saisie: Saisie.releves,
    titre: 'Mes relevés km',
    sousTitre: 'Départs, retours et relevés du compteur',
    iconeVide: Icons.speed_rounded,
    messageVide: "Aucun relevé pour l'instant.\nNotez le compteur au départ et au retour.",
    libelleNouveau: 'Nouveau relevé',
    nouveau: (ctx) => ouvrirSaisie(ctx, const ReleveSaisieScreen()),
    detail: _detail,
    element: (_, e) {
      final quand = lireDateHeure(e['date_releve'], e['heure_releve']);
      final tournee = e['tournee_code'] == null ? '' : ' · ${e['tournee_code']}';
      return CarteSaisie(
        icone: Icons.speed_rounded,
        couleur: AppColors.marine,
        fond: AppColors.marineClair,
        titre: '${e['vehicule_immat'] ?? ''}',
        sousTitre: '${jourHeure(quand)}\n${e['type_display'] ?? ''}$tournee',
        valeur: km(lireNombre(e['kilometrage'])),
        etiquette: e['saisie_hors_delai'] == true ? Etiquette.ton('Hors délai', 'orange') : null,
      );
    },
  );
}

/// Détail (Relevé) : ouvert aussi depuis l'historique de l'accueil
const ContenuDetail detailReleve = _detail;

List<Widget> _detail(BuildContext context, Map<String, dynamic> e) {
  final quand = lireDateHeure(e['date_releve'], e['heure_releve']);
  final tournee = [e['tournee_code'], e['tournee_libelle']].map(texteOuRien).whereType<String>().join(' · ');
  return [
    EnteteDetail(
      icone: Icons.speed_rounded,
      couleur: AppColors.marine,
      fond: AppColors.marineClair,
      titre: '${e['vehicule_immat'] ?? ''}',
      sousTitre: texteOuRien(e['vehicule_designation']),
      valeur: km(lireNombre(e['kilometrage'])),
      etiquettes: [
        if (texteOuRien(e['type_display']) != null) Etiquette.ton('${e['type_display']}', 'bleu'),
        if (e['saisie_hors_delai'] == true) Etiquette.ton('Hors délai', 'orange'),
      ],
    ),
    BlocDetail(
      titre: 'Relevé',
      lignes: [
        ('Date et heure', quand == null ? null : '${dateCourte(quand)} à ${heure(quand)}'),
        ('Mouvement', e['type_display']),
        ('Tournée', tournee),
        ('Chauffeur', e['chauffeur_nom']),
        ('Enregistré le', jourHeure(lireDate(e['created_at']))),
        ('Hors délai', texteHorsDelai(e)),
        ('Remarques', e['notes']),
      ],
    ),
    PhotosDetail(
      titre: 'Tableau de bord',
      photos: [PhotoDetail.depuis(e['photo_tableau_bord_url'] ?? e['photo_tableau_bord'])],
    ),
  ];
}

class ReleveSaisieScreen extends StatefulWidget {
  const ReleveSaisieScreen({super.key});
  @override
  State<ReleveSaisieScreen> createState() => _ReleveSaisieScreenState();
}

class _ReleveSaisieScreenState extends State<ReleveSaisieScreen> {
  final _km = TextEditingController();
  final _notes = TextEditingController();
  VehiculeCourt? _vehicule;
  ContexteVehicule? _contexte;
  String? _type;
  Tournee? _tournee;
  DateTime _quand = DateTime.now();
  String? _photo;
  bool _envoi = false;
  bool _lectureEnCours = false;
  LectureCompteur? _lecture;
  final _valeursLues = <String, String>{};

  @override
  void initState() {
    super.initState();
    final donnees = context.read<DonneesProvider>();
    final types = donnees.referentiels.typesReleve;
    _type = types.any((t) => t.code == 'releve') ? 'releve' : (types.isEmpty ? null : types.first.code);
    final v = donnees.vehiculeHabituel;
    if (v != null) _changerVehicule(v);
    _km.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _km.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _changerVehicule(VehiculeCourt v) async {
    setState(() {
      _vehicule = v;
      _contexte = null;
      _tournee = null;
    });
    final c = await chargerContexte(context, v);
    if (mounted && _vehicule == v) setState(() => _contexte = c);
  }

  bool _lu(String champ, String? valeur) => valeur != null && _valeursLues[champ] == valeur;

  /// Photo du compteur : kilométrage (ODO) et plaque lus sur le téléphone
  Future<void> _photoCompteur(String? chemin) async {
    setState(() {
      _photo = chemin;
      _lecture = null;
      _lectureEnCours = chemin != null;
    });
    if (chemin == null) return;
    final lignes = await lecteurTexte.lignes(chemin);
    if (!mounted || _photo != chemin) return;
    final c = lireCompteur(lignes, dernierKm: _contexte?.vehicule.kilometrage ?? _vehicule?.kilometrage);
    setState(() {
      _lecture = c;
      _lectureEnCours = false;
      if (c.kilometrage != null) {
        _valeursLues['km'] = '${c.kilometrage}';
        _km.text = '${c.kilometrage}';
      }
    });
    final plaque = c.plaque;
    if (plaque == null) return;
    final actuel = _vehicule;
    if (actuel != null && memeImmatriculation(plaque, actuel.immatriculation)) {
      setState(() => _valeursLues['vehicule'] = actuel.id);
      return;
    }
    final v = await vehiculeDeLaPlaque(plaque);
    if (!mounted || v == null || _vehicule != actuel) return;
    _valeursLues['vehicule'] = v.id;
    await _changerVehicule(v);
  }

  String? get _resumeLecture {
    final c = _lecture;
    if (c == null) return null;
    if (c.kilometrage == null) return 'Compteur non lu : saisissez-le.';
    return [km(c.kilometrage), if (c.plaque != null) 'plaque ${c.plaque}'].join(' · ');
  }

  /// Plaque lue qui n'est pas celle du véhicule choisi
  String? get _plaqueDifferente {
    final p = _lecture?.plaque, v = _vehicule;
    if (p == null || v == null || memeImmatriculation(p, v.immatriculation)) return null;
    return 'La plaque lue sur la photo est $p, et non ${v.immatriculation} : vérifiez le véhicule.';
  }

  int? get _kmSaisi => int.tryParse(_km.text.replaceAll(RegExp(r'\D'), ''));
  bool get _typeTournee => _type == 'tournee';

  Widget? _aideKm() {
    final compteur = _contexte?.vehicule.kilometrage;
    final saisi = _kmSaisi;
    if (compteur == null) return null;
    if (saisi == null) return Aide('Dernier compteur connu : ${km(compteur)}');
    final ecart = saisi - compteur;
    if (ecart < 0) {
      return Aide(
        'Inférieur au dernier compteur (${km(compteur)}). Vérifiez le chiffre.',
        couleur: AppColors.orangeTexte,
        icone: Icons.warning_amber_rounded,
      );
    }
    if (ecart > 1500) {
      return Aide(
        '+${km(ecart)} depuis le dernier compteur : c\'est beaucoup, vérifiez le chiffre.',
        couleur: AppColors.orangeTexte,
        icone: Icons.warning_amber_rounded,
      );
    }
    return Aide(
      '+${km(ecart)} depuis le dernier compteur (${nombre(compteur)}).',
      couleur: AppColors.vertTexte,
      icone: Icons.check_circle_rounded,
    );
  }

  Future<void> _envoyer() async {
    final erreurs = <String>[
      if (_vehicule == null) 'Choisissez le véhicule.',
      if (_type == null) 'Choisissez le type de relevé.',
      if (_kmSaisi == null) 'Indiquez le kilométrage du compteur.',
      if (_typeTournee && _contexte?.tourneeEnCours == null && _tournee == null) 'Choisissez la tournée.',
    ];
    if (erreurs.isNotEmpty) return afficherMessage(context, erreurs.first, erreur: true);
    setState(() => _envoi = true);
    final ok = await envoyerSaisie(
      context,
      Saisie.releves,
      {
        'vehicule': _vehicule!.id,
        'type_mouvement': _type,
        if (_typeTournee) 'tournee': _contexte?.tourneeEnCours?.tournee ?? _tournee?.id,
        'kilometrage': _kmSaisi,
        'date_releve': dateApi(_quand),
        'heure_releve': heureApi(_quand),
        'notes': _notes.text.trim(),
      },
      fichiersUniques: {'photo_tableau_bord': ?_photo},
      titre: _vehicule!.immatriculation,
      detail: 'Relevé · ${km(_kmSaisi)} · ${jourHeure(_quand)}',
      succes: 'Relevé enregistré',
    );
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ref = context.watch<DonneesProvider>().referentiels;
    final te = _contexte?.tourneeEnCours;
    return Scaffold(
      appBar: AppBar(title: const Text('Nouveau relevé')),
      bottomNavigationBar: BoutonEnvoi(libelle: 'Enregistrer le relevé', enCours: _envoi, onPressed: _envoyer),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const Libelle('Type de relevé'),
          Puces(options: ref.typesReleve, valeur: _type, onChanged: (t) => setState(() => _type = t)),
          const Libelle('Photo du compteur'),
          PhotoLue(
            titre: 'Tableau de bord',
            icone: Icons.speed_rounded,
            chemin: _photo,
            enCours: _lectureEnCours,
            resume: _resumeLecture,
            onChanged: _photoCompteur,
          ),
          const Aide(
            'Photographiez le compteur : le kilométrage et le véhicule se remplissent tout seuls. '
            'Vérifiez-les.',
            icone: Icons.auto_awesome_rounded,
          ),
          const Libelle('Véhicule'),
          ChampVehicule(valeur: _vehicule, onChanged: _changerVehicule),
          if (_lu('vehicule', _vehicule?.id)) const LuSurLaPhoto(),
          if (_plaqueDifferente != null)
            Aide(_plaqueDifferente!, couleur: AppColors.orangeTexte, icone: Icons.warning_amber_rounded),
          if (_contexte?.horsLigne == true) const AvisHorsLigne(),
          if (_typeTournee) ...[
            const Libelle('Tournée'),
            if (te != null)
              BoiteChamp(icone: Icons.route_rounded, texte: 'Tournée ${te.libelle}', indication: '', verrouille: true)
            else
              BoiteChamp(
                icone: Icons.route_rounded,
                texte: _tournee?.affichage,
                indication: 'Choisir la tournée',
                onTap: () async {
                  final t = await choisirDansListe<Tournee>(
                    context,
                    titre: 'Rechercher une tournée',
                    elements: ref.tournees,
                    libelle: (t) => t.affichage,
                    detail: (t) => t.libelle,
                  );
                  if (t != null) setState(() => _tournee = t);
                },
              ),
            if (te != null) const Aide('Le véhicule est en tournée : le relevé lui est rattaché automatiquement.'),
          ],
          ChampDateHeure(valeur: _quand, libelleDate: 'Date du relevé', onChanged: (d) => setState(() => _quand = d)),
          const Libelle('Kilométrage au compteur'),
          TextField(
            controller: _km,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 0.5),
            decoration: const InputDecoration(hintText: 'Ex. 128 536', suffixText: 'km'),
          ),
          if (_lu('km', _km.text)) const LuSurLaPhoto(),
          ?_aideKm(),
          const Libelle('Un mot pour le gestionnaire', facultatif: true),
          TextField(
            controller: _notes,
            maxLines: 3,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Ex. voyant allumé au démarrage'),
          ),
        ],
      ),
    );
  }
}
