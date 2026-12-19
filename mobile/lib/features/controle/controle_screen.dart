// lib/features/controle/controle_screen.dart
//
// Contrôle du véhicule : points du référentiel (Paramètres › Contrôle),
// regroupés par catégorie. Envoyer = valider : le serveur calcule le statut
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
          element: (_, e) {
            final statut = '${e['statut_global'] ?? ''}';
            final anomalies = lireNombre(e['nb_non_conformes']) ?? 0;
            return CarteSaisie(
              icone: Icons.fact_check_rounded,
              couleur: AppColors.marine,
              fond: AppColors.marineClair,
              titre: '${e['type_controle_display'] ?? ''} · ${e['vehicule_immat'] ?? ''}',
              sousTitre: '${jourHeure(lireDate(e['date_heure']))} · ${km(lireNombre(e['kilometrage']))}',
              etiquette: Wrap(spacing: 6, runSpacing: 6, children: [
                Etiquette.ton('${e['statut_global_display'] ?? statut}', _tonsStatut[statut] ?? 'gris'),
                if (anomalies > 0) Etiquette.ton('$anomalies anomalie${anomalies > 1 ? 's' : ''}', 'rouge'),
              ]),
            );
          },
        ),
      );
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

  List<ElementControle> get _elements => context.read<DonneesProvider>().referentiels.elementsControle;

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

  void _toutConforme(List<ElementControle> elements) => setState(() {
        for (final e in elements) {
          final r = _reponse(e.id);
          r.statut ??= 'conforme';
        }
      });

  Future<void> _envoyer() async {
    final elements = _elements;
    final manquants = elements.where((e) => e.obligatoire && _reponses[e.id]?.statut == null).toList();
    final sansGravite =
        elements.where((e) => _reponses[e.id]?.statut == 'non_conforme' && _reponses[e.id]?.gravite == null).toList();
    final kmSaisi = int.tryParse(_km.text.replaceAll(RegExp(r'\D'), ''));
    final erreurs = <String>[
      if (_vehicule == null) 'Choisissez le véhicule.',
      if (kmSaisi == null) 'Indiquez le kilométrage du compteur.',
      if (manquants.isNotEmpty) 'Points obligatoires à vérifier : ${manquants.map((e) => e.nom).join(', ')}.',
      if (sansGravite.isNotEmpty) 'Indiquez la gravité : ${sansGravite.map((e) => e.nom).join(', ')}.',
      if (_reponses.values.every((r) => r.statut == null)) 'Vérifiez au moins un point.',
    ];
    if (erreurs.isNotEmpty) return afficherMessage(context, erreurs.first, erreur: true);

    if (_reponses.values.any((r) => r.gravite == 'bloquant')) {
      final confirme = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.block_rounded, color: AppColors.rouge),
          title: const Text('Point bloquant'),
          content: const Text('Le véhicule ne doit pas rouler tant que ce n\'est pas réparé. '
              'Le gestionnaire sera prévenu dès l\'envoi.'),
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
    final ok = await envoyerSaisie(context, Saisie.controles, {
        'vehicule': _vehicule!.id,
        'type_controle': _type,
        'date_heure': dateHeureApi(_quand),
        'kilometrage': kmSaisi,
        'notes_generales': _notes.text.trim(),
        'points': jsonEncode(points),
      }, fichiersUniques: {for (final p in _photos.entries) 'photo_${p.key}': p.value},
        titre: _vehicule!.immatriculation,
        detail: 'Contrôle véhicule · ${jourHeure(_quand)}',
        succes: 'Contrôle validé');
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ref = context.watch<DonneesProvider>().referentiels;
    final elements = ref.elementsControle;
    final categories = <String, List<ElementControle>>{};
    for (final e in elements) {
      categories.putIfAbsent(e.categorieLibelle, () => []).add(e);
    }
    final verifies = elements.where((e) => _reponses[e.id]?.statut != null).length;
    final anomalies = elements.where((e) => _reponses[e.id]?.statut == 'non_conforme').length;

    return Scaffold(
      appBar: AppBar(title: const Text('Contrôle véhicule')),
      bottomNavigationBar: BoutonEnvoi(libelle: 'Valider le contrôle', enCours: _envoi, onPressed: _envoyer),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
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
        // Avancement
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: AppColors.marine, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text('$verifies point${verifies > 1 ? 's' : ''} sur ${elements.length} vérifié${verifies > 1 ? 's' : ''}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
              ),
              if (anomalies > 0)
                Etiquette('$anomalies anomalie${anomalies > 1 ? 's' : ''}',
                    couleur: AppColors.rouge, fond: AppColors.rougeClair),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: elements.isEmpty ? 0 : verifies / elements.length,
                minHeight: 8,
                backgroundColor: Colors.white24,
                color: AppColors.vertUbi,
              ),
            ),
          ]),
        ),
        if (elements.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Aide('Aucun point de contrôle n\'est configuré. Prévenez votre gestionnaire.',
                couleur: AppColors.orangeTexte, icone: Icons.info_outline_rounded),
          ),
        for (final c in categories.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 22, bottom: 8),
            child: Row(children: [
              Expanded(
                child: Text(c.key, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              TextButton.icon(
                onPressed: () => _toutConforme(c.value),
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: const Text('Tout est bon'),
              ),
            ]),
          ),
          Container(
            decoration: BoxDecoration(color: AppColors.carte, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              for (var i = 0; i < c.value.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14, color: AppColors.bordure),
                _LignePoint(
                  element: c.value[i],
                  reponse: _reponse(c.value[i].id),
                  onChanged: () => setState(() {}),
                ),
              ],
            ]),
          ),
        ],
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
      ]),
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
                    : Text(texte!,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: actif ? Colors.white : AppColors.texteSecondaire)),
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text.rich(TextSpan(text: element.nom, children: [
              if (element.obligatoire)
                const TextSpan(text: ' *', style: TextStyle(color: AppColors.rouge, fontWeight: FontWeight.w800)),
            ]), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
          _bouton('conforme', Icons.check_rounded, null, AppColors.vert, 'Conforme'),
          _bouton('non_conforme', Icons.close_rounded, null, AppColors.rouge, 'Problème'),
          _bouton('na', null, 'N/A', AppColors.texteSecondaire, 'Non applicable'),
        ]),
        if (reponse.statut == 'non_conforme') ...[
          const SizedBox(height: 10),
          const Text('Gravité', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.libelle)),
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
            decoration: const InputDecoration(hintText: 'Ex. feu stop arrière gauche ne s\'allume plus', isDense: true),
          ),
        ],
      ]),
    );
  }
}

class _PhotoCote extends StatelessWidget {
  final String libelle;
  final String? chemin;
  final ValueChanged<String?> onChanged;
  const _PhotoCote({required this.libelle, required this.chemin, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(children: [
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
                  : Stack(fit: StackFit.expand, children: [
                      Image.file(File(chemin!), fit: BoxFit.cover),
                      const Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: EdgeInsets.all(3),
                          child: Icon(Icons.cancel_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                    ]),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(libelle, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ]);
}
