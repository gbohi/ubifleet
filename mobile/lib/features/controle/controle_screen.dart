// lib/features/controle/controle_screen.dart
//
// Contrôle du véhicule : points du référentiel (Paramètres › Contrôle),
// vérifiés pas à pas, une catégorie par étape. Envoyer = valider : le serveur calcule le statut
// et prévient le gestionnaire en cas de point majeur ou bloquant.

import 'dart:convert';
import 'dart:io';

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

const _tonsStatut = {'conforme': 'vert', 'non_conforme': 'rouge', 'partiel': 'orange', 'en_cours': 'bleu'};

class ControlesScreen extends StatelessWidget {
  const ControlesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: ListeSaisies(
      saisie: Saisie.controles,
      titre: 'Mes contrôles',
      sousTitre: 'Vérifications du véhicule avant et après la route',
      iconeVide: Icons.fact_check_outlined,
      messageVide: 'Aucun contrôle pour le moment.',
      libelleNouveau: 'Nouveau contrôle',
      nouveau: (ctx) => ouvrirSaisie(ctx, const ControleSaisieScreen()),
      detail: _detail,
      element: (_, e) {
        final statut = '${e['statut_global'] ?? ''}';
        final anomalies = lireNombre(e['nb_non_conformes']) ?? 0;
        return CarteSaisie(
          icone: Icons.fact_check_rounded,
          couleur: AppColors.marine,
          fond: AppColors.marineClair,
          titre: '${e['type_controle_display'] ?? ''} · ${e['vehicule_immat'] ?? ''}',
          sousTitre: '${jourHeure(lireDate(e['date_heure']))} · ${km(lireNombre(e['kilometrage']))}',
          etiquette: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              Etiquette.ton('${e['statut_global_display'] ?? statut}', _tonsStatut[statut] ?? 'gris'),
              if (anomalies > 0) Etiquette.ton('$anomalies anomalie${anomalies > 1 ? 's' : ''}', 'rouge'),
            ],
          ),
        );
      },
    ),
  );
}

const _libellesCategorie = {
  'moteur': 'Moteur',
  'securite': 'Sécurité',
  'carrosserie': 'Carrosserie',
  'eclairage': 'Éclairage',
  'pneumatiques': 'Pneumatiques',
  'interieur': 'Intérieur',
  'administratif': 'Administratif',
  'autre': 'Autre',
};
const _tonsGravite = {'mineur': 'orange', 'majeur': 'rouge', 'bloquant': 'rouge'};

List<Widget> _detail(BuildContext context, Map<String, dynamic> e) {
  final statut = '${e['statut_global'] ?? ''}';
  final anomalies = lireNombre(e['nb_non_conformes']) ?? 0;
  final points = [for (final p in (e['points'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
  final nonConformes = points.where((p) => p['statut'] == 'non_conforme').toList();
  // Autres points, par catégorie
  final parCategorie = <String, List<Map<String, dynamic>>>{};
  for (final p in points.where((p) => p['statut'] != 'non_conforme')) {
    parCategorie.putIfAbsent('${p['element_categorie'] ?? 'autre'}', () => []).add(p);
  }
  return [
    EnteteDetail(
      icone: Icons.fact_check_rounded,
      couleur: AppColors.marine,
      fond: AppColors.marineClair,
      titre: '${e['type_controle_display'] ?? 'Contrôle'}',
      sousTitre: '${e['vehicule_immat'] ?? ''}',
      etiquettes: [
        Etiquette.ton('${e['statut_global_display'] ?? statut}', _tonsStatut[statut] ?? 'gris'),
        if (anomalies > 0) Etiquette.ton('$anomalies anomalie${anomalies > 1 ? 's' : ''}', 'rouge'),
      ],
    ),
    BlocDetail(titre: 'Contrôle', lignes: [
      ('Date et heure', jourHeure(lireDate(e['date_heure']))),
      ('Compteur', km(lireNombre(e['kilometrage']))),
      ('Points vérifiés', lireNombre(e['nb_points'])),
      ('Validé le', jourHeure(lireDate(e['validee_le']))),
      ('Remarques', e['notes_generales']),
    ]),
    if (nonConformes.isNotEmpty)
      BlocDetail(titre: 'Anomalies', enPlus: [
        for (var i = 0; i < nonConformes.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: AppColors.bordure),
          _PointDetail(nonConformes[i]),
        ],
      ]),
    PhotosDetail(photos: [
      for (final p in (e['photos'] as List? ?? const []))
        PhotoDetail.depuis((p as Map)['image'], texteOuRien(p['type_photo_display'])),
      for (final p in points) PhotoDetail.depuis(p['photo_point'], texteOuRien(p['element_nom'])),
    ]),
    for (final MapEntry(key: cat, value: liste) in parCategorie.entries)
      BlocDetail(titre: _libellesCategorie[cat] ?? cat, enPlus: [
        for (var i = 0; i < liste.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: AppColors.bordure),
          _PointDetail(liste[i]),
        ],
      ]),
  ];
}

/// Un point contrôlé : nom, résultat, gravité et remarque éventuelles.
class _PointDetail extends StatelessWidget {
  final Map<String, dynamic> p;
  const _PointDetail(this.p);

  @override
  Widget build(BuildContext context) {
    final statut = '${p['statut'] ?? ''}';
    final (icone, couleur) = switch (statut) {
      'conforme' => (Icons.check_circle_rounded, AppColors.vert),
      'non_conforme' => (Icons.cancel_rounded, AppColors.rouge),
      _ => (Icons.remove_circle_outline_rounded, AppColors.texteSecondaire),
    };
    final remarque = texteOuRien(p['remarque']);
    final gravite = texteOuRien(p['gravite']);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, color: couleur, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['element_nom'] ?? ''}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            if (remarque != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(remarque, style: const TextStyle(fontSize: 13.5, color: AppColors.texteSecondaire)),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        if (gravite != null)
          Etiquette.ton('${p['gravite_display'] ?? gravite}', _tonsGravite[gravite] ?? 'gris')
        else
          Text('${p['statut_display'] ?? ''}', style: TextStyle(fontSize: 13, color: couleur, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

/// Réponse sur un point de contrôle
class _Reponse {
  String? statut; // conforme, non_conforme, na
  String? gravite; // mineur, majeur, bloquant
  final remarque = TextEditingController();
}

const _cotes = [('avant', 'Avant'), ('arriere', 'Arrière'), ('gauche', 'Gauche'), ('droite', 'Droite')];
const _gravites = [Choix('mineur', 'Mineur'), Choix('majeur', 'Majeur'), Choix('bloquant', 'Bloquant')];

class ControleSaisieScreen extends StatefulWidget {
  const ControleSaisieScreen({super.key});
  @override
  State<ControleSaisieScreen> createState() => _ControleSaisieScreenState();
}

/// Une étape par catégorie, dans l'ordre du référentiel (tour du véhicule)
const _ordreCategories = [
  'moteur',
  'securite',
  'carrosserie',
  'eclairage',
  'pneumatiques',
  'interieur',
  'administratif',
  'autre',
];
const _iconesCategories = {
  'moteur': Icons.settings_rounded,
  'securite': Icons.health_and_safety_outlined,
  'carrosserie': Icons.directions_car_outlined,
  'eclairage': Icons.lightbulb_outline_rounded,
  'pneumatiques': Icons.tire_repair_rounded,
  'interieur': Icons.event_seat_outlined,
  'administratif': Icons.description_outlined,
};

class _Categorie {
  final String code;
  final String libelle;
  final List<ElementControle> elements;
  const _Categorie(this.code, this.libelle, this.elements);
  IconData get icone => _iconesCategories[code] ?? Icons.checklist_rounded;
}

List<_Categorie> _categories(List<ElementControle> elements) {
  final parCode = <String, _Categorie>{};
  for (final e in elements) {
    parCode.putIfAbsent(e.categorie, () => _Categorie(e.categorie, e.categorieLibelle, [])).elements.add(e);
  }
  int rang(String c) {
    final i = _ordreCategories.indexOf(c);
    return i < 0 ? _ordreCategories.length : i;
  }

  return parCode.values.toList()..sort((a, b) => rang(a.code).compareTo(rang(b.code)));
}

/// Contrôle pas à pas : départ (véhicule, compteur), une étape par
/// catégorie, puis récapitulatif (anomalies, photos, remarques) et envoi.
class _ControleSaisieScreenState extends State<ControleSaisieScreen> {
  final _km = TextEditingController();
  final _notes = TextEditingController();
  final Map<int, _Reponse> _reponses = {};
  final Map<String, String> _photos = {};
  VehiculeCourt? _vehicule;
  ContexteVehicule? _contexte;
  String _type = 'depart';
  DateTime _quand = DateTime.now();
  bool _envoi = false;

  /// 0 : départ ; 1…n : catégories ; n + 1 : récapitulatif
  int _etape = 0;

  @override
  void initState() {
    super.initState();
    final v = context.read<DonneesProvider>().vehiculeHabituel;
    if (v != null) _changerVehicule(v);
  }

  @override
  void dispose() {
    _km.dispose();
    _notes.dispose();
    for (final r in _reponses.values) {
      r.remarque.dispose();
    }
    super.dispose();
  }

  Future<void> _changerVehicule(VehiculeCourt v) async {
    setState(() {
      _vehicule = v;
      _contexte = null;
    });
    final c = await chargerContexte(context, v);
    if (!mounted || c == null || _vehicule != v) return;
    setState(() {
      _contexte = c;
      if (_km.text.isEmpty) _km.text = '${c.vehicule.kilometrage}';
    });
  }

  _Reponse _reponse(int id) => _reponses.putIfAbsent(id, _Reponse.new);
  int? get _kmSaisi => int.tryParse(_km.text.replaceAll(RegExp(r'\D'), ''));

  void _toutConforme(List<ElementControle> elements) => setState(() {
    for (final e in elements) {
      _reponse(e.id).statut ??= 'conforme';
    }
  });

  /// Ce qui manque pour quitter l'étape (null : rien)
  String? _erreurEtape(List<_Categorie> categories) {
    if (_etape == 0) {
      if (_vehicule == null) return 'Choisissez le véhicule.';
      if (_kmSaisi == null) return 'Indiquez le kilométrage du compteur.';
      return null;
    }
    if (_etape > categories.length) return null;
    return _erreurPoints(categories[_etape - 1].elements);
  }

  String? _erreurPoints(List<ElementControle> elements) {
    final manquants = elements.where((e) => e.obligatoire && _reponses[e.id]?.statut == null);
    if (manquants.isNotEmpty) return 'À vérifier : ${manquants.map((e) => e.nom).join(', ')}.';
    final sansGravite = elements.where(
      (e) => _reponses[e.id]?.statut == 'non_conforme' && _reponses[e.id]?.gravite == null,
    );
    if (sansGravite.isNotEmpty) return 'Indiquez la gravité : ${sansGravite.map((e) => e.nom).join(', ')}.';
    return null;
  }

  void _suivant(List<_Categorie> categories) {
    final erreur = _erreurEtape(categories);
    if (erreur != null) return afficherMessage(context, erreur, erreur: true);
    FocusScope.of(context).unfocus();
    setState(() => _etape++);
  }

  void _precedent() {
    FocusScope.of(context).unfocus();
    setState(() => _etape--);
  }

  Future<void> _envoyer(List<_Categorie> categories) async {
    final elements = [for (final c in categories) ...c.elements];
    final erreurs = <String>[
      if (_vehicule == null) 'Choisissez le véhicule.',
      if (_kmSaisi == null) 'Indiquez le kilométrage du compteur.',
      ?_erreurPoints(elements),
      if (_reponses.values.every((r) => r.statut == null)) 'Vérifiez au moins un point.',
    ];
    if (erreurs.isNotEmpty) return afficherMessage(context, erreurs.first, erreur: true);

    if (_reponses.values.any((r) => r.statut == 'non_conforme' && r.gravite == 'bloquant')) {
      final confirme = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.block_rounded, color: AppColors.rouge),
          title: const Text('Point bloquant'),
          content: const Text(
            'Le véhicule ne doit pas rouler tant que ce n\'est pas réparé. '
            'Le gestionnaire sera prévenu dès l\'envoi.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Revoir')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer')),
          ],
        ),
      );
      if (confirme != true || !mounted) return;
    }

    setState(() => _envoi = true);
    final points = [
      for (final e in _reponses.entries)
        if (e.value.statut != null)
          {
            'element': e.key,
            'statut': e.value.statut,
            if (e.value.statut == 'non_conforme') 'gravite': e.value.gravite,
            'remarque': e.value.remarque.text.trim(),
          },
    ];
    final ok = await envoyerSaisie(
      context,
      Saisie.controles,
      {
        'vehicule': _vehicule!.id,
        'type_controle': _type,
        'date_heure': dateHeureApi(_quand),
        'kilometrage': _kmSaisi,
        'notes_generales': _notes.text.trim(),
        'points': jsonEncode(points),
      },
      fichiersUniques: {for (final p in _photos.entries) 'photo_${p.key}': p.value},
      titre: _vehicule!.immatriculation,
      detail: 'Contrôle véhicule · ${jourHeure(_quand)}',
      succes: 'Contrôle validé',
    );
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ref = context.watch<DonneesProvider>().referentiels;
    final categories = _categories(ref.elementsControle);
    final nbEtapes = categories.length + 2;
    if (_etape >= nbEtapes) _etape = nbEtapes - 1;
    final recap = _etape == nbEtapes - 1;
    final categorie = _etape > 0 && !recap ? categories[_etape - 1] : null;

    final String titreEtape;
    if (_etape == 0) {
      titreEtape = 'Avant de commencer';
    } else if (recap) {
      titreEtape = 'Récapitulatif';
    } else {
      titreEtape = 'Étape $_etape sur ${categories.length} · ${categorie!.libelle}';
    }

    final Widget contenu;
    if (_etape == 0) {
      contenu = _depart(ref);
    } else if (recap) {
      contenu = _recapitulatif(categories);
    } else {
      contenu = _etapeCategorie(categorie!);
    }

    return PopScope(
      // Retour : étape précédente (jamais de saisie perdue d'un geste)
      canPop: _etape == 0,
      onPopInvokedWithResult: (aQuitte, _) {
        if (!aQuitte && _etape > 0) _precedent();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Contrôle véhicule'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(44),
            child: _Progression(etape: _etape, nbEtapes: nbEtapes, titre: titreEtape),
          ),
        ),
        bottomNavigationBar: _BarreEtapes(
          precedent: _etape > 0 ? _precedent : null,
          libelle: recap ? 'Valider le contrôle' : (_etape == nbEtapes - 2 ? 'Voir le récapitulatif' : 'Suivant'),
          enCours: _envoi,
          onPressed: recap ? () => _envoyer(categories) : () => _suivant(categories),
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(key: ValueKey(_etape), child: contenu),
        ),
      ),
    );
  }

  Widget _depart(Referentiels ref) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
    children: [
      const Libelle('Véhicule'),
      ChampVehicule(valeur: _vehicule, onChanged: _changerVehicule),
      if (_contexte?.horsLigne == true) const AvisHorsLigne(),
      const Libelle('Type de contrôle'),
      Puces(options: ref.typesControle, valeur: _type, onChanged: (t) => setState(() => _type = t)),
      ChampDateHeure(valeur: _quand, onChanged: (d) => setState(() => _quand = d), joursPasses: 7),
      const Libelle('Kilométrage au compteur'),
      TextField(
        controller: _km,
        keyboardType: TextInputType.number,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        decoration: const InputDecoration(suffixText: 'km'),
      ),
      const SizedBox(height: 18),
      if (ref.elementsControle.isEmpty)
        const Aide(
          'Aucun point de contrôle n\'est configuré. Prévenez votre gestionnaire.',
          couleur: AppColors.orangeTexte,
          icone: Icons.info_outline_rounded,
        )
      else
        Aide(
          '${ref.elementsControle.length} points à vérifier en '
          '${_categories(ref.elementsControle).length} étapes, environ 2 minutes.',
          icone: Icons.timer_outlined,
        ),
    ],
  );

  Widget _etapeCategorie(_Categorie c) {
    final obligatoires = c.elements.where((e) => e.obligatoire).length;
    final faits = c.elements.where((e) => _reponses[e.id]?.statut != null).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: AppColors.marineClair, borderRadius: BorderRadius.circular(14)),
              child: Icon(c.icone, color: AppColors.marine),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.libelle, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  Text(
                    '$faits sur ${c.elements.length} vérifié${faits > 1 ? 's' : ''}'
                    '${obligatoires > 0 ? ' · * obligatoire' : ''}',
                    style: const TextStyle(fontSize: 13, color: AppColors.texteSecondaire),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: AppColors.vert,
            side: const BorderSide(color: AppColors.vert),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: () => _toutConforme(c.elements),
          icon: const Icon(Icons.done_all_rounded),
          label: const Text('Tout est bon', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(color: AppColors.carte, borderRadius: BorderRadius.circular(18)),
          child: Column(
            children: [
              for (var i = 0; i < c.elements.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.bordure),
                _LignePoint(
                  element: c.elements[i],
                  reponse: _reponse(c.elements[i].id),
                  onChanged: () => setState(() {}),
                ),
              ],
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 10),
          child: Aide('✓ conforme · ✕ problème (avec sa gravité) · N/A si le véhicule n\'en a pas.'),
        ),
      ],
    );
  }

  Widget _recapitulatif(List<_Categorie> categories) {
    final anomalies = [
      for (final c in categories)
        for (final e in c.elements)
          if (_reponses[e.id]?.statut == 'non_conforme') e,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: anomalies.isEmpty ? AppColors.vertClair : AppColors.rougeClair,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Icon(
                anomalies.isEmpty ? Icons.verified_rounded : Icons.report_problem_rounded,
                color: anomalies.isEmpty ? AppColors.vert : AppColors.rouge,
                size: 30,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  anomalies.isEmpty
                      ? 'Tout est en ordre. Bonne route !'
                      : '${anomalies.length} anomalie${anomalies.length > 1 ? 's' : ''} signalée${anomalies.length > 1 ? 's' : ''} au gestionnaire.',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: anomalies.isEmpty ? AppColors.vertTexte : AppColors.rouge,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final e in anomalies)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              '• ${e.nom} — ${_gravites.firstWhere((g) => g.code == _reponses[e.id]!.gravite, orElse: () => const Choix('', '?')).libelle}'
              '${_reponses[e.id]!.remarque.text.trim().isEmpty ? '' : ' : ${_reponses[e.id]!.remarque.text.trim()}'}',
              style: const TextStyle(fontSize: 14, height: 1.35),
            ),
          ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(color: AppColors.carte, borderRadius: BorderRadius.circular(18)),
          child: Column(
            children: [
              for (var i = 0; i < categories.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.bordure),
                _LigneRecap(categorie: categories[i], reponses: _reponses, onTap: () => setState(() => _etape = i + 1)),
              ],
            ],
          ),
        ),
        const Libelle('Photos du véhicule', facultatif: true),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 8,
          childAspectRatio: 0.8,
          children: [
            for (final (code, libelle) in _cotes)
              _PhotoCote(
                libelle: libelle,
                chemin: _photos[code],
                onChanged: (p) => setState(() => p == null ? _photos.remove(code) : _photos[code] = p),
              ),
          ],
        ),
        const Libelle('Remarques générales', facultatif: true),
        TextField(
          controller: _notes,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ex. véhicule propre, plein fait'),
        ),
      ],
    );
  }
}

/// Barre d'étapes sous le titre : segments + nom de l'étape.
class _Progression extends StatelessWidget {
  final int etape;
  final int nbEtapes;
  final String titre;
  const _Progression({required this.etape, required this.nbEtapes, required this.titre});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < nbEtapes; i++)
              Expanded(
                child: Container(
                  height: 5,
                  margin: EdgeInsets.only(right: i < nbEtapes - 1 ? 4 : 0),
                  decoration: BoxDecoration(
                    color: i <= etape ? AppColors.vert : AppColors.bordure,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          titre,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.texteSecondaire),
        ),
      ],
    ),
  );
}

/// Boutons du bas : Précédent / Suivant (ou Valider).
class _BarreEtapes extends StatelessWidget {
  final VoidCallback? precedent;
  final String libelle;
  final bool enCours;
  final VoidCallback onPressed;
  const _BarreEtapes({required this.precedent, required this.libelle, required this.enCours, required this.onPressed});

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Row(
        children: [
          if (precedent != null) ...[
            SizedBox(
              width: 56,
              height: 56,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: enCours ? null : precedent,
                child: const Icon(Icons.arrow_back_rounded, semanticLabel: 'Étape précédente'),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: SizedBox(
              height: 56,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.vert,
                  minimumSize: const Size.fromHeight(56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                onPressed: enCours ? null : onPressed,
                child: enCours
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : Text(libelle),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Ligne du récapitulatif : catégorie, avancement, anomalies ; touche = y revenir.
class _LigneRecap extends StatelessWidget {
  final _Categorie categorie;
  final Map<int, _Reponse> reponses;
  final VoidCallback onTap;
  const _LigneRecap({required this.categorie, required this.reponses, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final els = categorie.elements;
    final faits = els.where((e) => reponses[e.id]?.statut != null).length;
    final anomalies = els.where((e) => reponses[e.id]?.statut == 'non_conforme').length;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(categorie.icone, size: 20, color: AppColors.marine),
            const SizedBox(width: 10),
            Expanded(
              child: Text(categorie.libelle, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            if (anomalies > 0)
              Etiquette.ton('$anomalies anomalie${anomalies > 1 ? 's' : ''}', 'rouge')
            else
              Text(
                '$faits/${els.length}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: faits == els.length ? AppColors.vertTexte : AppColors.texteSecondaire,
                ),
              ),
            if (anomalies == 0 && faits == els.length)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(Icons.check_circle_rounded, size: 18, color: AppColors.vert),
              ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.texteSecondaire),
          ],
        ),
      ),
    );
  }
}

class _LignePoint extends StatelessWidget {
  final ElementControle element;
  final _Reponse reponse;
  final VoidCallback onChanged;
  const _LignePoint({required this.element, required this.reponse, required this.onChanged});

  Widget _bouton(String code, IconData? icone, String? texte, Color couleur, String info) {
    final actif = reponse.statut == code;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Tooltip(
        message: info,
        child: Material(
          color: actif ? couleur : const Color(0xFFF1EEE8),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              reponse.statut = actif ? null : code;
              if (reponse.statut != 'non_conforme') reponse.gravite = null;
              onChanged();
            },
            child: SizedBox(
              width: 42,
              height: 38,
              child: Center(
                child: icone != null
                    ? Icon(icone, size: 20, color: actif ? Colors.white : AppColors.texteSecondaire)
                    : Text(
                        texte!,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: actif ? Colors.white : AppColors.texteSecondaire,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: element.nom,
                    children: [
                      if (element.obligatoire)
                        const TextSpan(
                          text: ' *',
                          style: TextStyle(color: AppColors.rouge, fontWeight: FontWeight.w800),
                        ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              _bouton('conforme', Icons.check_rounded, null, AppColors.vert, 'Conforme'),
              _bouton('non_conforme', Icons.close_rounded, null, AppColors.rouge, 'Problème'),
              _bouton('na', null, 'N/A', AppColors.texteSecondaire, 'Non applicable'),
            ],
          ),
          if (reponse.statut == 'non_conforme') ...[
            const SizedBox(height: 10),
            const Text(
              'Gravité',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.libelle),
            ),
            const SizedBox(height: 6),
            Puces(
              options: _gravites,
              valeur: reponse.gravite,
              couleur: AppColors.rouge,
              onChanged: (g) {
                reponse.gravite = g;
                onChanged();
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: reponse.remarque,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Précisez le problème (facultatif)', isDense: true),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhotoCote extends StatelessWidget {
  final String libelle;
  final String? chemin;
  final ValueChanged<String?> onChanged;
  const _PhotoCote({required this.libelle, required this.chemin, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: Material(
          color: chemin == null ? AppColors.marineClair : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () async {
              if (chemin != null) return onChanged(null);
              final p = await prendrePhoto(context);
              if (p != null) onChanged(p);
            },
            child: chemin == null
                ? const Center(child: Icon(Icons.add_a_photo_rounded, color: AppColors.marine))
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.file(File(chemin!), fit: BoxFit.cover),
                      const Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: EdgeInsets.all(3),
                          child: Icon(Icons.cancel_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text(libelle, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ],
  );
}
