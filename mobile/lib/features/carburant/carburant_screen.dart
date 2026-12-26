// lib/features/carburant/carburant_screen.dart
//
// Prises de carburant (une prise n'est pas forcément un plein). Le prix du
// litre est celui fixé par le parc : affiché grisé, imposé par le serveur.

import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/lecture/lecture_photos.dart';
import '../../core/services/lecture_texte.dart';
import '../../core/format.dart';
import '../../core/services/mobile_service.dart';
import '../../shared/models/mobile.dart';
import '../../shared/providers/donnees_provider.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/detail_saisie.dart';
import '../../shared/widgets/etapes.dart';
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
        etiquette: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            Etiquette.ton(fcfa(lireNombre(e['montant_fcfa'])), 'gris'),
            if (e['mode_paiement_display'] != null) Etiquette.ton('${e['mode_paiement_display']}', 'gris'),
            if (statut.isNotEmpty && statut != 'valide')
              Etiquette.ton('${e['statut_display'] ?? statut}', _tonsStatut[statut] ?? 'gris'),
          ],
        ),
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
    BlocDetail(
      titre: 'Prise',
      lignes: [
        ('Date et heure', quand == null ? null : '${dateCourte(quand)} à ${heure(quand)}'),
        ('Mouvement', e['type_display']),
        ('Tournée', tournee),
        ('N° de tournée', e['tournee_effectuee_numero']),
        ('Station', e['station_nom']),
        ('Compteur', km(lireNombre(e['kilometrage_releve']))),
        ('Compteur au départ', km(lireNombre(e['kilometrage_depart']))),
        ('Consommation', conso == null ? null : '${nombre(conso)} L/100 km'),
      ],
    ),
    BlocDetail(
      titre: 'Paiement',
      lignes: [
        ('Volume', litres(lireNombre(e['volume_litres']))),
        ('Prix du litre', prix == null ? null : '${fcfa(prix)}/L'),
        ('Montant', fcfa(lireNombre(e['montant_fcfa']))),
        ('Mode de paiement', e['mode_paiement_display']),
        ('N° du bon', e['bon_carburant']),
      ],
    ),
    BlocDetail(
      titre: 'Vérification',
      lignes: [
        ('Statut', e['statut_display']),
        ('Motif', e['motif_anomalie']),
        ('Vérifiée le', jourHeure(lireDate(e['date_validation']))),
        ('Remarques', e['notes']),
      ],
    ),
    PhotosDetail(
      photos: [
        PhotoDetail.depuis(e['photo_bon'], 'Ticket / bon'),
        PhotoDetail.depuis(e['photo_tableau_bord'], 'Tableau de bord'),
      ],
    ),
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
  String? _photoCompteur;
  final _numero = TextEditingController();
  bool _envoi = false;
  int _etape = 0;
  bool _cloturer = false;
  final _commentaireTournee = TextEditingController();

  // Lecture des photos : ce qui a été lu, et les champs remplis par la lecture
  LectureTicket? _lectureTicket;
  LectureCompteur? _lectureCompteur;
  bool _lectureTicketEnCours = false;
  bool _lectureCompteurEnCours = false;
  final _valeursLues = <String, String>{};

  static const _paiements = [Choix('carte', 'Carte carburant'), Choix('especes', 'Espèces')];

  @override
  void initState() {
    super.initState();
    final donnees = context.read<DonneesProvider>();
    final types = donnees.referentiels.typesPrise;
    // « Tournée » par défaut (cas le plus fréquent), sinon le premier type proposé
    _type = types.any((t) => t.code == 'tournee') ? 'tournee' : (types.isEmpty ? null : types.first.code);
    final v = donnees.vehiculeHabituel;
    if (v != null) _changerVehicule(v);
    _litres.addListener(() => setState(() {}));
    _km.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _km.dispose();
    _litres.dispose();
    _numero.dispose();
    _commentaireTournee.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _changerVehicule(VehiculeCourt v) async {
    setState(() {
      _vehicule = v;
      _contexte = null;
      _contexteEnCours = true;
      _tournee = null;
      _cloturer = false;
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

  // ── Lecture des photos ───────────────────────────────────────────────

  /// Le champ affiche toujours la valeur lue (pas retouchée par le chauffeur)
  bool _lu(String champ, String valeurActuelle) => _valeursLues[champ] == valeurActuelle;

  void _remplir(String champ, String valeur, void Function() appliquer) {
    _valeursLues[champ] = valeur;
    appliquer();
  }

  Future<void> _photoTicket(String? chemin) async {
    setState(() {
      _ticket = chemin;
      _lectureTicket = null;
      _lectureTicketEnCours = chemin != null;
    });
    if (chemin == null) return;
    final lignes = await lecteurTexte.lignes(chemin);
    if (!mounted || _ticket != chemin) return;
    final t = lireTicket(lignes);
    final stations = context.read<DonneesProvider>().referentiels.stations;
    setState(() {
      _lectureTicket = t;
      _lectureTicketEnCours = false;
      if (t.quantite != null) {
        final texte = _texteLitres(t.quantite!);
        _remplir('litres', texte, () => _litres.text = texte);
      }
      if (t.date != null) {
        final d = t.avecHeure
            ? t.date!
            : DateTime(t.date!.year, t.date!.month, t.date!.day, _quand.hour, _quand.minute);
        _remplir('quand', d.toIso8601String(), () => _quand = d);
      }
      if (t.modePaiement != null) _remplir('paiement', t.modePaiement!, () => _paiement = t.modePaiement!);
      if (t.numero != null) _remplir('numero', t.numero!, () => _numero.text = t.numero!);
      final st = stationDuTicket(lignes, stations);
      if (st != null) _remplir('station', st.id, () => _station = st);
    });
  }

  Future<void> _photoTableauBord(String? chemin) async {
    setState(() {
      _photoCompteur = chemin;
      _lectureCompteur = null;
      _lectureCompteurEnCours = chemin != null;
    });
    if (chemin == null) return;
    final lignes = await lecteurTexte.lignes(chemin);
    if (!mounted || _photoCompteur != chemin) return;
    final c = lireCompteur(lignes, dernierKm: _contexte?.vehicule.kilometrage ?? _vehicule?.kilometrage);
    setState(() {
      _lectureCompteur = c;
      _lectureCompteurEnCours = false;
      if (c.kilometrage != null) {
        final texte = '${c.kilometrage}';
        _remplir('km', texte, () => _km.text = texte);
      }
    });
  }

  static String _texteLitres(double l) => l.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '').replaceAll('.', ',');

  static const _avecArticle = {'essence': "de l'essence", 'gasoil': 'du gasoil'};
  static const _rouleA = {'essence': "à l'essence", 'gasoil': 'au gasoil'};

  /// Points à vérifier avant l'envoi (n'empêchent pas d'enregistrer)
  List<String> get _aVerifier {
    final t = _lectureTicket, c = _lectureCompteur, v = _contexte?.vehicule ?? _vehicule;
    final prix = _contexte?.prixLitre;
    final type = v?.typeCarburant;
    final attendu = const {'essence': 'essence', 'hybride': 'essence', 'diesel': 'gasoil', 'gasoil': 'gasoil'}[type];
    return [
      if (t?.produit != null && attendu != null && t!.produit != attendu)
        'Le ticket indique ${_avecArticle[t.produit]}, mais ce véhicule roule ${_rouleA[attendu]}.',
      if (t?.immatriculation != null && v != null && !memeImmatriculation(t!.immatriculation!, v.immatriculation))
        'Le ticket porte l\'immatriculation ${t.immatriculation}, et non ${v.immatriculation}.',
      if (c?.plaque != null && v != null && !memeImmatriculation(c!.plaque!, v.immatriculation))
        'La plaque lue sur la photo du compteur est ${c.plaque}, et non ${v.immatriculation}.',
      if (c?.kilometrage != null && v != null && v.kilometrage > 0 && c!.kilometrage! < v.kilometrage)
        'Le compteur lu (${nombre(c.kilometrage)} km) est inférieur au dernier relevé (${nombre(v.kilometrage)} km).',
      if (t?.prixUnitaire != null && prix != null && (t!.prixUnitaire! - prix).abs() >= 1)
        'Le ticket indique ${fcfa(t.prixUnitaire)} le litre : le prix du parc (${fcfa(prix)}) sera appliqué.',
    ];
  }

  String? get _resumeTicket {
    final t = _lectureTicket;
    if (t == null) return null;
    if (t.vide) return 'Rien n\'a pu être lu : remplissez les champs.';
    return [
      if (t.quantite != null) litres(t.quantite),
      if (t.total != null) fcfa(t.total),
      if (t.date != null) t.avecHeure ? '${dateCourte(t.date!)} ${heure(t.date!)}' : dateCourte(t.date!),
    ].join(' · ');
  }

  String? get _resumeCompteur {
    final c = _lectureCompteur;
    if (c == null) return null;
    if (c.kilometrage == null) return 'Compteur non lu : saisissez-le.';
    return km(c.kilometrage);
  }

  /// Ce qui a été lu, envoyé au serveur pour les contrôles
  String? get _lectureJson {
    final l = {
      if (_lectureTicket != null && !_lectureTicket!.vide) 'ticket': _lectureTicket!.toJson(),
      if (_lectureCompteur != null && !_lectureCompteur!.vide) 'compteur': _lectureCompteur!.toJson(),
    };
    return l.isEmpty ? null : jsonEncode(l);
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
    final ok = await envoyerSaisie(
      context,
      Saisie.prises,
      {
        'vehicule': _vehicule!.id,
        'type_mouvement': _type,
        if (_type == 'tournee') 'tournee': te?.tournee ?? _tournee?.id,
        'date_plein': dateApi(_quand),
        'heure_plein': heureApi(_quand),
        'kilometrage_releve': _kmSaisi,
        'volume_litres': _volume!.toStringAsFixed(2),
        'mode_paiement': _paiement,
        'station': _station?.id,
        'bon_carburant': _numero.text.trim(),
        'lecture_photos': _lectureJson,
        'notes': _notes.text.trim(),
        if (_cloturer && _type == 'tournee') ...{
          'cloturer_tournee': 'true',
          'commentaire_tournee': _commentaireTournee.text.trim(),
        },
      },
      fichiersUniques: {'photo_bon': ?_ticket, 'photo_tableau_bord': ?_photoCompteur},
      titre: _vehicule!.immatriculation,
      detail: 'Prise de carburant · ${litres(_volume)} · ${jourHeure(_quand)}',
      succes: _cloturer && _type == 'tournee'
          ? 'Prise de carburant enregistrée, tournée clôturée'
          : 'Prise de carburant enregistrée',
    );
    if (!mounted) return;
    setState(() => _envoi = false);
    if (ok) Navigator.pop(context, true);
  }

  // ── Étapes : 0 photos, 1 prise, 2 récapitulatif ──────────────────────

  static const _titresEtapes = ['Photos', 'La prise', 'Récapitulatif'];

  List<String> get _erreursPrise {
    final te = _contexte?.tourneeEnCours;
    return [
      if (_type == null) 'Choisissez le type de prise.',
      if (_type == 'tournee' && te == null && _tournee == null) 'Choisissez la tournée.',
      if (_kmSaisi == null) 'Indiquez le kilométrage du compteur.',
      if (_volume == null || _volume! <= 0) 'Indiquez le nombre de litres.',
      if (_contexte != null && _contexte!.prixLitre == null)
        "Aucun prix du carburant n'est configuré pour ce véhicule : prévenez votre gestionnaire.",
    ];
  }

  void _suivant() {
    FocusScope.of(context).unfocus();
    if (_etape == 0) {
      if (_vehicule == null) return afficherMessage(context, 'Choisissez le véhicule.', erreur: true);
      if (_lectureTicketEnCours || _lectureCompteurEnCours) {
        return afficherMessage(context, 'Lecture des photos en cours, un instant…');
      }
    } else if (_etape == 1) {
      final erreurs = _erreursPrise;
      if (erreurs.isNotEmpty) return afficherMessage(context, erreurs.first, erreur: true);
    }
    setState(() => _etape++);
  }

  void _precedent() {
    FocusScope.of(context).unfocus();
    setState(() => _etape--);
  }

  String get _libelleSuivant {
    if (_etape == 2) return 'Enregistrer la prise';
    if (_etape == 1) return 'Voir le récapitulatif';
    return _ticket == null && _photoCompteur == null ? 'Continuer sans photo' : 'Suivant';
  }

  @override
  Widget build(BuildContext context) {
    final ref = context.watch<DonneesProvider>().referentiels;
    final te = _contexte?.tourneeEnCours;
    final prix = _contexte?.prixLitre;
    final Widget contenu = switch (_etape) {
      0 => ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const Libelle('Véhicule'),
          ChampVehicule(valeur: _vehicule, onChanged: _changerVehicule),
          if (_contexte?.horsLigne == true) const AvisHorsLigne(),
          const Libelle('Photos'),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _PhotoLue(
                  titre: 'Ticket',
                  icone: Icons.receipt_long_rounded,
                  chemin: _ticket,
                  enCours: _lectureTicketEnCours,
                  resume: _resumeTicket,
                  onChanged: _photoTicket,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _PhotoLue(
                  titre: 'Tableau de bord',
                  icone: Icons.speed_rounded,
                  chemin: _photoCompteur,
                  enCours: _lectureCompteurEnCours,
                  resume: _resumeCompteur,
                  onChanged: _photoTableauBord,
                ),
              ),
            ],
          ),
          const Aide(
            'Photographiez le ticket et le compteur : les champs de l\'étape suivante se remplissent '
            'tout seuls. Sans photo, vous les saisirez vous-même.',
            icone: Icons.auto_awesome_rounded,
          ),
        ],
      ),
      1 => ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          if (te != null)
            Aide(
              'Tournée ${te.libelle} en cours : la prise lui est rattachée automatiquement.',
              icone: Icons.route_rounded,
              couleur: AppColors.marine,
            )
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
            ],
          ],
          if (_type == 'tournee') ...[
            const SizedBox(height: 12),
            _DernierePrise(valeur: _cloturer, onChanged: (v) => setState(() => _cloturer = v)),
            if (_cloturer) ...[
              const Aide(
                "La tournée sera clôturée avec le compteur de cette prise comme KM retour. "
                "La prochaine prise ouvrira une nouvelle tournée.",
                icone: Icons.info_outline_rounded,
              ),
              const Libelle('Commentaire de la tournée', facultatif: true),
              TextField(
                controller: _commentaireTournee,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(hintText: "Ex. route barrée, détour par Abobo"),
              ),
            ],
          ],
          ChampDateHeure(valeur: _quand, libelleDate: 'Date de la prise', onChanged: (d) => setState(() => _quand = d)),
          if (_lu('quand', _quand.toIso8601String())) const _LuSurLaPhoto(),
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
          if (_lu('km', _km.text)) const _LuSurLaPhoto(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Libelle('Litres'),
                    TextField(
                      controller: _litres,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      decoration: const InputDecoration(hintText: 'Ex. 30', suffixText: 'L'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Libelle('Prix du litre'),
                    BoiteChamp(
                      icone: Icons.sell_outlined,
                      texte: prix == null ? (_contexteEnCours ? '…' : 'Non défini') : fcfa(prix),
                      indication: '',
                      verrouille: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_lu('litres', _litres.text)) const _LuSurLaPhoto(),
          const Aide('Prix en vigueur, fixé par le parc.', icone: Icons.lock_outline_rounded),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: AppColors.vertClair, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                const Text(
                  'Montant payé',
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.vertTexte),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      fcfa(_montant),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.vertTexte),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Libelle('Paiement'),
          Puces(
            options: _paiements,
            valeur: _paiement,
            couleur: AppColors.vert,
            onChanged: (p) => setState(() => _paiement = p),
          ),
          if (_lu('paiement', _paiement)) const _LuSurLaPhoto(),
          const Libelle('Station', facultatif: true),
          BoiteChamp(
            icone: Icons.place_outlined,
            texte: _station?.nom,
            indication: 'Choisir la station',
            onTap: () async {
              final s = await choisirDansListe<Station>(
                context,
                titre: 'Rechercher une station',
                elements: ref.stations,
                libelle: (s) => s.nom,
                detail: (s) => s.ville,
              );
              if (s != null) setState(() => _station = s);
            },
          ),
          if (_station != null && _lu('station', _station!.id)) const _LuSurLaPhoto(),
          const Libelle('N° du ticket', facultatif: true),
          TextField(
            controller: _numero,
            decoration: const InputDecoration(hintText: 'Numéro imprimé sur le ticket'),
            onChanged: (_) => setState(() {}),
          ),
          if (_lu('numero', _numero.text)) const _LuSurLaPhoto(),
          const Libelle('Commentaire', facultatif: true),
          TextField(
            controller: _notes,
            maxLines: 3,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Ex. pompe en panne, prise partielle'),
          ),
        ],
      ),
      _ => _recapitulatif(te, prix),
    };
    return PopScope(
      // Retour : étape précédente (jamais de saisie perdue d'un geste)
      canPop: _etape == 0,
      onPopInvokedWithResult: (aQuitte, _) {
        if (!aQuitte && _etape > 0) _precedent();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nouvelle prise de carburant'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(44),
            child: ProgressionEtapes(
              etape: _etape,
              nbEtapes: 3,
              titre: 'Étape ${_etape + 1} sur 3 · ${_titresEtapes[_etape]}',
            ),
          ),
        ),
        bottomNavigationBar: BarreEtapes(
          precedent: _etape > 0 ? _precedent : null,
          libelle: _libelleSuivant,
          enCours: _envoi,
          onPressed: _etape == 2 ? _envoyer : _suivant,
        ),
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(key: ValueKey(_etape), child: contenu),
        ),
      ),
    );
  }

  /// Dernière étape : tout ce qui part, points à vérifier en tête ; toucher une ligne = la corriger.
  Widget _recapitulatif(TourneeEnCours? te, double? prix) {
    final points = _aVerifier;
    final tournee = te != null ? te.libelle : _tournee?.affichage;
    final typeLibelle =
        context
            .read<DonneesProvider>()
            .referentiels
            .typesPrise
            .where((t) => t.code == _type)
            .map((t) => t.libelle)
            .firstOrNull ??
        '—';
    final photos = [if (_ticket != null) 'ticket', if (_photoCompteur != null) 'tableau de bord'].join(' et ');
    void corriger() => setState(() => _etape = 1);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        if (points.isNotEmpty) _AVerifier(points),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(color: AppColors.vertClair, borderRadius: BorderRadius.circular(18)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Montant payé',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.vertTexte),
              ),
              const SizedBox(height: 4),
              Text(
                fcfa(_montant),
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: AppColors.vertTexte),
              ),
              Text(
                '${litres(_volume)} × ${fcfa(prix)} (prix du parc)',
                style: const TextStyle(color: AppColors.vertTexte),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: AppColors.carte,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.bordure),
          ),
          child: Column(
            children: [
              _LigneRecap('Véhicule', _vehicule?.immatriculation ?? '—', () => setState(() => _etape = 0)),
              _LigneRecap('Type', tournee == null ? typeLibelle : '$typeLibelle · $tournee', corriger),
              if (_cloturer && _type == 'tournee')
                _LigneRecap('Tournée', 'Dernière prise : la tournée sera clôturée', corriger, important: true),
              _LigneRecap('Date', '${dateCourte(_quand)} à ${heure(_quand)}', corriger),
              _LigneRecap('Compteur', km(_kmSaisi), corriger),
              _LigneRecap(
                'Paiement',
                _paiements.where((p) => p.code == _paiement).map((p) => p.libelle).firstOrNull ?? '—',
                corriger,
              ),
              if (_station != null) _LigneRecap('Station', _station!.nom, corriger),
              if (_numero.text.trim().isNotEmpty) _LigneRecap('N° du ticket', _numero.text.trim(), corriger),
              _LigneRecap(
                'Photos',
                photos.isEmpty ? 'aucune' : photos,
                () => setState(() => _etape = 0),
                dernier: true,
              ),
            ],
          ),
        ),
        const Aide('Touchez une ligne pour la corriger.', icone: Icons.edit_outlined),
      ],
    );
  }
}

/// Photo à lire : vignette, lecture en cours, résumé de ce qui a été lu.
class _PhotoLue extends StatelessWidget {
  final String titre;
  final IconData icone;
  final String? chemin;
  final bool enCours;
  final String? resume;
  final ValueChanged<String?> onChanged;
  const _PhotoLue({
    required this.titre,
    required this.icone,
    required this.chemin,
    required this.enCours,
    required this.resume,
    required this.onChanged,
  });

  Future<void> _prendre(BuildContext context) async {
    final p = await prendrePhoto(context);
    if (p != null) onChanged(p);
  }

  @override
  Widget build(BuildContext context) {
    final vignette = chemin == null
        ? Material(
            color: AppColors.vertClair,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _prendre(context),
              child: SizedBox(
                width: double.infinity,
                height: 150,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icone, color: AppColors.vert, size: 30),
                    const SizedBox(height: 6),
                    Text(
                      titre,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.vertTexte),
                    ),
                    const Text('Photographier', style: TextStyle(fontSize: 12, color: AppColors.texteSecondaire)),
                  ],
                ),
              ),
            ),
          )
        : ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 150,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.file(File(chemin!), fit: BoxFit.cover),
                  if (enCours)
                    Container(
                      color: Colors.black45,
                      alignment: Alignment.center,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Lecture…',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Row(
                      children: [
                        _Rond(Icons.refresh_rounded, 'Reprendre', () => _prendre(context)),
                        const SizedBox(width: 6),
                        _Rond(Icons.delete_outline_rounded, 'Retirer', () => onChanged(null)),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      color: Colors.black54,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      child: Text(titre, style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        vignette,
        if (resume != null && !enCours)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 2),
            child: Text(resume!, style: const TextStyle(fontSize: 12.5, color: AppColors.texteSecondaire, height: 1.3)),
          ),
      ],
    );
  }
}

class _Rond extends StatelessWidget {
  final IconData icone;
  final String info;
  final VoidCallback onTap;
  const _Rond(this.icone, this.info, this.onTap);

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.black54,
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Tooltip(
        message: info,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icone, color: Colors.white, size: 18),
        ),
      ),
    ),
  );
}

/// Sous un champ rempli par la lecture d'une photo
class _LuSurLaPhoto extends StatelessWidget {
  const _LuSurLaPhoto();

  @override
  Widget build(BuildContext context) =>
      const Aide('Lu sur la photo : vérifiez.', icone: Icons.auto_awesome_rounded, couleur: AppColors.vertTexte);
}

class _AVerifier extends StatelessWidget {
  final List<String> points;
  const _AVerifier(this.points);

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppColors.orangeClair, borderRadius: BorderRadius.circular(16)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.orangeTexte, size: 20),
            SizedBox(width: 8),
            Text(
              'À vérifier',
              style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.orangeTexte),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final p in points)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('• $p', style: const TextStyle(fontSize: 13.5, color: AppColors.orangeTexte, height: 1.35)),
          ),
        const SizedBox(height: 6),
        const Text(
          'Vous pouvez enregistrer : le gestionnaire sera prévenu.',
          style: TextStyle(fontSize: 12.5, color: AppColors.orangeTexte),
        ),
      ],
    ),
  );
}

/// Case « Dernière prise de cette tournée » : le chauffeur clôture sa tournée
class _DernierePrise extends StatelessWidget {
  const _DernierePrise({required this.valeur, required this.onChanged});
  final bool valeur;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: valeur ? AppColors.marineClair : AppColors.carte,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: valeur ? AppColors.marine : AppColors.bordure),
    ),
    child: SwitchListTile(
      value: valeur,
      onChanged: onChanged,
      activeThumbColor: AppColors.marine,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      secondary: const Icon(Icons.flag_rounded, color: AppColors.marine),
      title: const Text(
        'Dernière prise de cette tournée',
        style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.texte),
      ),
      subtitle: const Text(
        'Clôturer la tournée à l\'enregistrement',
        style: TextStyle(color: AppColors.texteSecondaire),
      ),
    ),
  );
}

/// Ligne du récapitulatif : libellé, valeur ; toucher = revenir à l'étape
class _LigneRecap extends StatelessWidget {
  final String libelle;
  final String valeur;
  final VoidCallback onTap;
  final bool important;
  final bool dernier;
  const _LigneRecap(this.libelle, this.valeur, this.onTap, {this.important = false, this.dernier = false});

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        border: dernier ? null : const Border(bottom: BorderSide(color: AppColors.bordure)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(libelle, style: const TextStyle(color: AppColors.texteSecondaire)),
          ),
          Expanded(
            child: Text(
              valeur,
              style: TextStyle(fontWeight: FontWeight.w700, color: important ? AppColors.marine : AppColors.texte),
            ),
          ),
        ],
      ),
    ),
  );
}
