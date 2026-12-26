// lib/features/carburant/carburant_screen.dart
//
// Prises de carburant (une prise n'est pas forcément un plein). Le prix du
// litre est celui fixé par le parc : affiché grisé, imposé par le serveur.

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

const _tonsStatut = {'valide': 'vert', 'en_attente': 'bleu', 'anomalie': 'orange', 'rejete': 'rouge'};

class CarburantScreen extends StatelessWidget {
  const CarburantScreen({super.key});

  @override
  Widget build(BuildContext context) => ListeSaisies(
        saisie: Saisie.prises,
        titre: 'Mes prises de carburant',
        sousTitre: 'Litres, montant et ticket de chaque prise',
        iconeVide: Icons.local_gas_station_rounded,
        messageVide: 'Aucune prise de carburant pour le moment.',
        libelleNouveau: 'Nouvelle prise',
        couleur: AppColors.vert,
        nouveau: (ctx) => ouvrirSaisie(ctx, const PriseSaisieScreen()),
        detail: _detail,
        element: (_, e) {
          final quand = lireDateHeure(e['date_plein'], e['heure_plein']);
          final details = [
            e['type_display'],
            if (e['tournee_code'] != null) e['tournee_code'],
            if (e['station_nom'] != null) e['station_nom'],
          ].whereType<Object>().join(' · ');
          final statut = '${e['statut_validation'] ?? ''}';
          return CarteSaisie(
            icone: Icons.local_gas_station_rounded,
            couleur: AppColors.vert,
            fond: AppColors.vertClair,
            titre: '${e['vehicule_immat'] ?? ''}',
            sousTitre: '${jourHeure(quand)}\n$details',
            valeur: litres(lireNombre(e['volume_litres'])),
            etiquette: Wrap(spacing: 6, runSpacing: 6, children: [
              Etiquette.ton(fcfa(lireNombre(e['montant_fcfa'])), 'gris'),
              if (e['mode_paiement_display'] != null) Etiquette.ton('${e['mode_paiement_display']}', 'gris'),
              if (statut.isNotEmpty && statut != 'valide')
                Etiquette.ton('${e['statut_display'] ?? statut}', _tonsStatut[statut] ?? 'gris'),
            ]),
          );
        },
      );
}

List<Widget> _detail(BuildContext context, Map<String, dynamic> e) {
  final quand = lireDateHeure(e['date_plein'], e['heure_plein']);
  final statut = '${e['statut_validation'] ?? ''}';
  final tournee = [e['tournee_code'], e['tournee_libelle']].map(texteOuRien).whereType<String>().join(' · ');
  final conso = lireNombre(e['consommation_calculee']);
  final prix = lireNombre(e['prix_litre']);
  return [
    EnteteDetail(
      icone: Icons.local_gas_station_rounded,
      couleur: AppColors.vert,
      fond: AppColors.vertClair,
      titre: '${e['vehicule_immat'] ?? ''}',
      sousTitre: texteOuRien(e['vehicule_designation']),
      valeur: litres(lireNombre(e['volume_litres'])),
      etiquettes: [
        if (statut.isNotEmpty) Etiquette.ton('${e['statut_display'] ?? statut}', _tonsStatut[statut] ?? 'gris'),
        if (e['saisie_hors_delai'] == true) Etiquette.ton('Saisi hors délai', 'orange'),
      ],
    ),
    BlocDetail(titre: 'Prise', lignes: [
      ('Date et heure', quand == null ? null : '${dateCourte(quand)} à ${heure(quand)}'),
      ('Mouvement', e['type_display']),
      ('Tournée', tournee),
      ('N° de tournée', e['tournee_effectuee_numero']),
      ('Station', e['station_nom']),
      ('Compteur', km(lireNombre(e['kilometrage_releve']))),
      ('Compteur au départ', km(lireNombre(e['kilometrage_depart']))),
      ('Consommation', conso == null ? null : '${nombre(conso)} L/100 km'),
    ]),
    BlocDetail(titre: 'Paiement', lignes: [
      ('Volume', litres(lireNombre(e['volume_litres']))),
      ('Prix du litre', prix == null ? null : '${fcfa(prix)}/L'),
      ('Montant', fcfa(lireNombre(e['montant_fcfa']))),
      ('Mode de paiement', e['mode_paiement_display']),
      ('N° du bon', e['bon_carburant']),
    ]),
    BlocDetail(titre: 'Vérification', lignes: [
      ('Statut', e['statut_display']),
      ('Motif', e['motif_anomalie']),
      ('Vérifiée le', jourHeure(lireDate(e['date_validation']))),
      ('Remarques', e['notes']),
    ]),
    PhotosDetail(photos: [
      PhotoDetail.depuis(e['photo_bon'], 'Ticket / bon'),
      PhotoDetail.depuis(e['photo_tableau_bord'], 'Tableau de bord'),
    ]),
  ];
}

class PriseSaisieScreen extends StatefulWidget {
  const PriseSaisieScreen({super.key});
  @override
  State<PriseSaisieScreen> createState() => _PriseSaisieScreenState();
}

class _PriseSaisieScreenState extends State<PriseSaisieScreen> {
  final _km = TextEditingController();
  final _litres = TextEditingController();
  final _notes = TextEditingController();
  VehiculeCourt? _vehicule;
  ContexteVehicule? _contexte;
  bool _contexteEnCours = false;
  String? _type;
  Tournee? _tournee;
  Station? _station;
  String _paiement = 'carte';
  DateTime _quand = DateTime.now();
  String? _ticket;
  bool _envoi = false;

  static const _paiements = [Choix('carte', 'Carte carburant'), Choix('especes', 'Espèces')];

  @override
  void initState() {
    super.initState();
    final donnees = context.read<DonneesProvider>();
    final types = donnees.referentiels.typesPrise;
    // Hors tournée en cours, on propose d'abord un autre type que « Tournée »
    final autres = types.where((t) => t.code != 'tournee');
    _type = autres.isNotEmpty ? autres.first.code : (types.isEmpty ? null : types.first.code);
    final v = donnees.vehiculeHabituel;
    if (v != null) _changerVehicule(v);
    _litres.addListener(() => setState(() {}));
    _km.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _km.dispose();
    _litres.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _changerVehicule(VehiculeCourt v) async {
    setState(() {
      _vehicule = v;
      _contexte = null;
      _contexteEnCours = true;
      _tournee = null;
    });
    final c = await chargerContexte(context, v);
    if (!mounted || _vehicule != v) return;
    setState(() {
      _contexte = c;
      _contexteEnCours = false;
      // Véhicule en tournée : la prise lui est rattachée (règle du serveur)
      if (c?.tourneeEnCours != null) _type = 'tournee';
    });
  }

  double? get _volume => double.tryParse(_litres.text.replaceAll(',', '.').replaceAll(' ', ''));
  int? get _kmSaisi => int.tryParse(_km.text.replaceAll(RegExp(r'\D'), ''));
  double? get _montant {
    final p = _contexte?.prixLitre;
    final l = _volume;
    return p == null || l == null ? null : (p * l).roundToDouble();
  }

  Future<void> _envoyer() async {
    final te = _contexte?.tourneeEnCours;
    final erreurs = <String>[
      if (_vehicule == null) 'Choisissez le véhicule.',
      if (_type == null) 'Choisissez le type de prise.',
      if (_type == 'tournee' && te == null && _tournee == null) 'Choisissez la tournée.',
      if (_kmSaisi == null) 'Indiquez le kilométrage du compteur.',
      if (_volume == null || _volume! <= 0) 'Indiquez le nombre de litres.',
      if (_contexte != null && _contexte!.prixLitre == null)
        "Aucun prix du carburant n'est configuré pour ce véhicule : prévenez votre gestionnaire.",
    ];
    if (erreurs.isNotEmpty) return afficherMessage(context, erreurs.first, erreur: true);
    setState(() => _envoi = true);
    final ok = await envoyerSaisie(context, Saisie.prises, {
        'vehicule': _vehicule!.id,
        'type_mouvement': _type,
        if (_type == 'tournee') 'tournee': te?.tournee ?? _tournee?.id,
        'date_plein': dateApi(_quand),
        'heure_plein': heureApi(_quand),
        'kilometrage_releve': _kmSaisi,
        'volume_litres': _volume!.toStringAsFixed(2),
        'mode_paiement': _paiement,
        'station': _station?.id,
        'notes': _notes.text.trim(),
      }, fichiersUniques: {'photo_bon': ?_ticket},
        titre: _vehicule!.immatriculation,
        detail: 'Prise de carburant · ${litres(_volume)} · ${jourHeure(_quand)}',
        succes: 'Prise de carburant enregistrée');
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final ref = context.watch<DonneesProvider>().referentiels;
    final te = _contexte?.tourneeEnCours;
    final prix = _contexte?.prixLitre;
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle prise de carburant')),
      bottomNavigationBar: BoutonEnvoi(libelle: 'Enregistrer la prise', enCours: _envoi, onPressed: _envoyer),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        const Libelle('Véhicule'),
        ChampVehicule(valeur: _vehicule, onChanged: _changerVehicule),
        if (_contexte?.horsLigne == true) const AvisHorsLigne(),
        if (te != null)
          Aide('Tournée ${te.libelle} en cours : la prise lui est rattachée automatiquement.',
              icone: Icons.route_rounded, couleur: AppColors.marine)
        else ...[
          const Libelle('Type de prise'),
          Puces(
            options: ref.typesPrise,
            valeur: _type,
            couleur: AppColors.vert,
            onChanged: (t) => setState(() => _type = t),
          ),
          if (_type == 'tournee') ...[
            const Libelle('Tournée'),
            BoiteChamp(
              icone: Icons.route_rounded,
              texte: _tournee?.affichage,
              indication: 'Choisir la tournée',
              onTap: () async {
                final t = await choisirDansListe<Tournee>(context,
                    titre: 'Rechercher une tournée',
                    elements: ref.tournees,
                    libelle: (t) => t.affichage,
                    detail: (t) => t.libelle);
                if (t != null) setState(() => _tournee = t);
              },
            ),
          ],
        ],
        ChampDateHeure(
          valeur: _quand,
          libelleDate: 'Date de la prise',
          onChanged: (d) => setState(() => _quand = d),
        ),
        const Libelle('Compteur (km)'),
        TextField(
          controller: _km,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            hintText: _contexte == null ? 'Kilométrage' : 'Dernier : ${nombre(_contexte!.vehicule.kilometrage)}',
            suffixText: 'km',
          ),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Libelle('Litres'),
              TextField(
                controller: _litres,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                decoration: const InputDecoration(hintText: 'Ex. 30', suffixText: 'L'),
              ),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Libelle('Prix du litre'),
              BoiteChamp(
                icone: Icons.sell_outlined,
                texte: prix == null ? (_contexteEnCours ? '…' : 'Non défini') : fcfa(prix),
                indication: '',
                verrouille: true,
              ),
            ]),
          ),
        ]),
        const Aide('Prix en vigueur, fixé par le parc.', icone: Icons.lock_outline_rounded),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(color: AppColors.vertClair, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            const Text('Montant payé',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.vertTexte)),
            const SizedBox(width: 12),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(fcfa(_montant),
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.vertTexte)),
              ),
            ),
          ]),
        ),
        const Libelle('Paiement'),
        Puces(
          options: _paiements,
          valeur: _paiement,
          couleur: AppColors.vert,
          onChanged: (p) => setState(() => _paiement = p),
        ),
        const Libelle('Station', facultatif: true),
        BoiteChamp(
          icone: Icons.place_outlined,
          texte: _station?.nom,
          indication: 'Choisir la station',
          onTap: () async {
            final s = await choisirDansListe<Station>(context,
                titre: 'Rechercher une station', elements: ref.stations, libelle: (s) => s.nom, detail: (s) => s.ville);
            if (s != null) setState(() => _station = s);
          },
        ),
        const Libelle('Photo du ticket', facultatif: true),
        PhotoUnique(chemin: _ticket, onChanged: (p) => setState(() => _ticket = p), libelle: 'Photographier le ticket'),
        const Libelle('Commentaire', facultatif: true),
        TextField(
          controller: _notes,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ex. pompe en panne, prise partielle'),
        ),
      ]),
    );
  }
}
