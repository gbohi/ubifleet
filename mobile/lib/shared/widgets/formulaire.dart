// lib/shared/widgets/formulaire.dart
//
// Briques communes des écrans de saisie (maquettes) : libellés, véhicule
// (immatriculation seule, recherche à la frappe), date + heure, puces,
// champ verrouillé, photos et documents, bouton d'envoi.

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/services/mobile_service.dart';
import '../models/mobile.dart';
import '../providers/donnees_provider.dart';
import '../providers/envois_provider.dart';
import '../theme/app_theme.dart';

// ── Textes ───────────────────────────────────────────────────────────────

class Libelle extends StatelessWidget {
  final String texte;
  final bool facultatif;
  const Libelle(this.texte, {super.key, this.facultatif = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text.rich(TextSpan(
          text: texte,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.libelle),
          children: [
            if (facultatif)
              const TextSpan(
                  text: '  (facultatif)',
                  style: TextStyle(fontWeight: FontWeight.w400, color: AppColors.texteSecondaire)),
          ],
        )),
      );
}

/// Phrase d'aide sous un champ (vert : cohérent, orange : à vérifier).
class Aide extends StatelessWidget {
  final String texte;
  final Color couleur;
  final IconData? icone;
  const Aide(this.texte, {super.key, this.couleur = AppColors.texteSecondaire, this.icone});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, left: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icone != null) ...[Icon(icone, size: 16, color: couleur), const SizedBox(width: 6)],
          Expanded(child: Text(texte, style: TextStyle(fontSize: 12.5, color: couleur, height: 1.35))),
        ]),
      );
}

/// Boîte au style d'un champ de saisie, ouverte au toucher.
class BoiteChamp extends StatelessWidget {
  final IconData icone;
  final String? texte;
  final String indication;
  final VoidCallback? onTap;
  final Widget? fin;
  final bool verrouille;
  const BoiteChamp({
    super.key,
    required this.icone,
    required this.texte,
    required this.indication,
    this.onTap,
    this.fin,
    this.verrouille = false,
  });

  @override
  Widget build(BuildContext context) {
    final vide = texte == null || texte!.isEmpty;
    return Material(
      color: verrouille ? const Color(0xFFEAEEF4) : AppColors.carte,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: verrouille ? null : onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.bordure, width: 1.5),
          ),
          child: Row(children: [
            Icon(icone, size: 20, color: verrouille ? AppColors.texteSecondaire : AppColors.marine),
            const SizedBox(width: 10),
            Expanded(
              child: Text(vide ? indication : texte!,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: vide ? FontWeight.w400 : FontWeight.w700,
                    color: vide || verrouille ? AppColors.texteSecondaire : AppColors.texte,
                  )),
            ),
            fin ??
                Icon(verrouille ? Icons.lock_outline_rounded : Icons.expand_more_rounded,
                    size: 20, color: AppColors.texteSecondaire),
          ]),
        ),
      ),
    );
  }
}

// ── Véhicule : immatriculation seule, recherche à la frappe ─────────────

class ChampVehicule extends StatelessWidget {
  final VehiculeCourt? valeur;
  final ValueChanged<VehiculeCourt> onChanged;
  final bool verrouille;
  const ChampVehicule({super.key, required this.valeur, required this.onChanged, this.verrouille = false});

  @override
  Widget build(BuildContext context) => BoiteChamp(
        icone: Icons.directions_car_filled_rounded,
        texte: valeur?.immatriculation,
        indication: 'Choisir le véhicule',
        verrouille: verrouille,
        onTap: () async {
          final v = await choisirVehicule(context);
          if (v != null) onChanged(v);
        },
      );
}

Future<VehiculeCourt?> choisirVehicule(BuildContext context) => showModalBottomSheet<VehiculeCourt>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.fond,
      builder: (_) => const _RechercheVehicule(),
    );

class _RechercheVehicule extends StatefulWidget {
  const _RechercheVehicule();
  @override
  State<_RechercheVehicule> createState() => _RechercheVehiculeState();
}

class _RechercheVehiculeState extends State<_RechercheVehicule> {
  Timer? _attente;
  List<VehiculeCourt> _resultats = const [];
  bool _chargement = true;
  String? _erreur;
  int _requete = 0;

  @override
  void initState() {
    super.initState();
    _chercher('');
  }

  @override
  void dispose() {
    _attente?.cancel();
    super.dispose();
  }

  void _frappe(String texte) {
    _attente?.cancel();
    _attente = Timer(const Duration(milliseconds: 250), () => _chercher(texte.trim()));
  }

  Future<void> _chercher(String texte) async {
    final numero = ++_requete;
    setState(() => _chargement = true);
    try {
      final r = await mobileService.vehicules(texte);
      if (!mounted || numero != _requete) return;
      setState(() {
        _resultats = r;
        _erreur = null;
      });
    } catch (e) {
      if (!mounted || numero != _requete) return;
      setState(() => _erreur = messageErreurApi(e) ?? 'Recherche impossible.');
    } finally {
      if (mounted && numero == _requete) setState(() => _chargement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: TextField(
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'Rechercher une immatriculation',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: _frappe,
            ),
          ),
          if (_chargement) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: _erreur != null
                ? Center(child: Text(_erreur!, textAlign: TextAlign.center))
                : _resultats.isEmpty && !_chargement
                    ? const Center(
                        child: Text('Aucun véhicule trouvé.',
                            style: TextStyle(color: AppColors.texteSecondaire)))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                        itemCount: _resultats.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final v = _resultats[i];
                          return Material(
                            color: AppColors.carte,
                            borderRadius: BorderRadius.circular(14),
                            child: ListTile(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              leading: const Icon(Icons.directions_car_filled_rounded, color: AppColors.marine),
                              title: Text(v.immatriculation,
                                  style: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.3)),
                              onTap: () => Navigator.pop(context, v),
                            ),
                          );
                        },
                      ),
          ),
        ]),
      ),
    );
  }
}

/// Liste à choisir avec recherche (tournées, stations).
Future<T?> choisirDansListe<T>(
  BuildContext context, {
  required String titre,
  required List<T> elements,
  required String Function(T) libelle,
  String Function(T)? detail,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.fond,
      builder: (_) => _ListeRecherche<T>(titre: titre, elements: elements, libelle: libelle, detail: detail),
    );

class _ListeRecherche<T> extends StatefulWidget {
  final String titre;
  final List<T> elements;
  final String Function(T) libelle;
  final String Function(T)? detail;
  const _ListeRecherche({required this.titre, required this.elements, required this.libelle, this.detail});
  @override
  State<_ListeRecherche<T>> createState() => _ListeRechercheState<T>();
}

class _ListeRechercheState<T> extends State<_ListeRecherche<T>> {
  String _filtre = '';

  @override
  Widget build(BuildContext context) {
    final f = _filtre.toLowerCase();
    final visibles = widget.elements
        .where((e) =>
            widget.libelle(e).toLowerCase().contains(f) ||
            (widget.detail?.call(e).toLowerCase().contains(f) ?? false))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: TextField(
              decoration: InputDecoration(hintText: widget.titre, prefixIcon: const Icon(Icons.search_rounded)),
              onChanged: (t) => setState(() => _filtre = t.trim()),
            ),
          ),
          Expanded(
            child: visibles.isEmpty
                ? const Center(child: Text('Aucun résultat.', style: TextStyle(color: AppColors.texteSecondaire)))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    itemCount: visibles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final e = visibles[i];
                      final d = widget.detail?.call(e);
                      return Material(
                        color: AppColors.carte,
                        borderRadius: BorderRadius.circular(14),
                        child: ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          title: Text(widget.libelle(e), style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: d == null || d.isEmpty ? null : Text(d),
                          onTap: () => Navigator.pop(context, e),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

// ── Date + heure ─────────────────────────────────────────────────────────

class ChampDateHeure extends StatelessWidget {
  final DateTime valeur;
  final ValueChanged<DateTime> onChanged;
  final String libelleDate;
  /// Nombre de jours dans le passé autorisés au choix
  final int joursPasses;
  const ChampDateHeure({
    super.key,
    required this.valeur,
    required this.onChanged,
    this.libelleDate = 'Date',
    this.joursPasses = 30,
  });

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        flex: 3,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Libelle(libelleDate),
          BoiteChamp(
            icone: Icons.calendar_today_rounded,
            texte: dateCourte(valeur),
            indication: '',
            fin: const SizedBox.shrink(),
            onTap: () async {
              final maintenant = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: valeur,
                firstDate: maintenant.subtract(Duration(days: joursPasses)),
                lastDate: maintenant,
                locale: const Locale('fr', 'FR'),
              );
              if (d != null) onChanged(DateTime(d.year, d.month, d.day, valeur.hour, valeur.minute));
            },
          ),
        ]),
      ),
      const SizedBox(width: 10),
      Expanded(
        flex: 2,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Libelle('Heure'),
          BoiteChamp(
            icone: Icons.schedule_rounded,
            texte: heure(valeur),
            indication: '',
            fin: const SizedBox.shrink(),
            onTap: () async {
              final h = await showTimePicker(
                context: context,
                initialTime: TimeOfDay.fromDateTime(valeur),
                builder: (ctx, enfant) =>
                    MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: enfant!),
              );
              if (h != null) onChanged(DateTime(valeur.year, valeur.month, valeur.day, h.hour, h.minute));
            },
          ),
        ]),
      ),
    ]);
  }
}

// ── Puces de choix ───────────────────────────────────────────────────────

class Puces extends StatelessWidget {
  final List<Choix> options;
  final String? valeur;
  final ValueChanged<String> onChanged;
  final Color couleur;

  /// Toutes les options sur une ligne, de même largeur (4 au plus)
  final bool uneLigne;
  const Puces({
    super.key,
    required this.options,
    required this.valeur,
    required this.onChanged,
    this.couleur = AppColors.marine,
    this.uneLigne = false,
  });

  Widget _case(Choix o) {
    final choisi = o.code == valeur;
    return Material(
      color: choisi ? couleur : AppColors.carte,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: choisi ? couleur : AppColors.bordure, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onChanged(o.code),
        child: Container(
          height: 42,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(o.libelle,
                maxLines: 1,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: choisi ? Colors.white : AppColors.texte)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => uneLigne && options.length <= 4
      ? Row(children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(child: _case(options[i])),
          ],
        ])
      : Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in options)
          ChoiceChip(
            label: Text(o.libelle),
            selected: o.code == valeur,
            showCheckmark: false,
            labelStyle: TextStyle(
              fontWeight: FontWeight.w600,
              color: o.code == valeur ? Colors.white : AppColors.texte,
            ),
            selectedColor: couleur,
            backgroundColor: AppColors.carte,
            side: BorderSide(color: o.code == valeur ? couleur : AppColors.bordure, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            onSelected: (_) => onChanged(o.code),
          ),
      ]);
}

// ── Photos et documents ──────────────────────────────────────────────────

const extensionsDocuments = ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'doc', 'docx', 'xls', 'xlsx', 'odt', 'ods'];

/// Tests : remplace l'appareil photo
Future<String?> Function()? photoPourTest;

Future<String?> prendrePhoto(BuildContext context, {bool galerie = false}) async {
  if (photoPourTest != null) return photoPourTest!();
  try {
    final x = await ImagePicker().pickImage(
      source: galerie ? ImageSource.gallery : ImageSource.camera,
      imageQuality: 70,
      maxWidth: 1600,
    );
    return x?.path;
  } catch (_) {
    if (context.mounted) {
      afficherMessage(context, "Impossible d'ouvrir l'appareil photo. Vérifiez l'autorisation dans les réglages.",
          erreur: true);
    }
    return null;
  }
}

/// Grande zone « Prendre la photo » (compteur, ticket…)
class PhotoUnique extends StatelessWidget {
  final String? chemin;
  final ValueChanged<String?> onChanged;
  final String libelle;
  final String aide;
  const PhotoUnique({
    super.key,
    required this.chemin,
    required this.onChanged,
    this.libelle = 'Prendre la photo',
    this.aide = '',
  });

  @override
  Widget build(BuildContext context) {
    if (chemin != null) {
      return Stack(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.file(File(chemin!), height: 170, width: double.infinity, fit: BoxFit.cover),
        ),
        Positioned(
          top: 8,
          right: 8,
          child: Row(children: [
            _BoutonRond(Icons.refresh_rounded, 'Reprendre', () async {
              final p = await prendrePhoto(context);
              if (p != null) onChanged(p);
            }),
            const SizedBox(width: 8),
            _BoutonRond(Icons.delete_outline_rounded, 'Retirer', () => onChanged(null)),
          ]),
        ),
      ]);
    }
    return Material(
      color: AppColors.marineClair,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          final p = await prendrePhoto(context);
          if (p != null) onChanged(p);
        },
        child: Container(
          height: 96,
          alignment: Alignment.center,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.photo_camera_rounded, color: AppColors.marine, size: 28),
            const SizedBox(height: 4),
            Text(libelle, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.marine)),
            if (aide.isNotEmpty)
              Text(aide, style: const TextStyle(fontSize: 12, color: AppColors.texteSecondaire)),
          ]),
        ),
      ),
    );
  }
}

class _BoutonRond extends StatelessWidget {
  final IconData icone;
  final String info;
  final VoidCallback onTap;
  const _BoutonRond(this.icone, this.info, this.onTap);

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.black54,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: info,
          icon: Icon(icone, color: Colors.white, size: 20),
          onPressed: onTap,
        ),
      );
}

/// Plusieurs pièces jointes : photos (appareil ou galerie) et documents.
class PiecesJointes extends StatelessWidget {
  final List<String> fichiers;
  final ValueChanged<List<String>> onChanged;
  final bool documents;
  final int maximum;
  const PiecesJointes({
    super.key,
    required this.fichiers,
    required this.onChanged,
    this.documents = true,
    this.maximum = 10,
  });

  static bool estImage(String chemin) =>
      RegExp(r'\.(jpe?g|png|webp|heic)$', caseSensitive: false).hasMatch(chemin);

  Future<void> _ajouter(BuildContext context) async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded),
            title: const Text('Prendre une photo'),
            onTap: () => Navigator.pop(ctx, 'photo'),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded),
            title: const Text('Choisir dans la galerie'),
            onTap: () => Navigator.pop(ctx, 'galerie'),
          ),
          if (documents)
            ListTile(
              leading: const Icon(Icons.description_rounded),
              title: const Text('Joindre un document'),
              subtitle: const Text('PDF, Word, Excel'),
              onTap: () => Navigator.pop(ctx, 'document'),
            ),
        ]),
      ),
    );
    if (choix == null || !context.mounted) return;
    final nouveaux = <String>[];
    if (choix == 'document') {
      try {
        final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensionsDocuments);
        nouveaux.addAll(r.map((f) => f.path).whereType<String>());
      } catch (_) {
        if (context.mounted) afficherMessage(context, "Impossible d'ouvrir les fichiers.", erreur: true);
      }
    } else {
      final p = await prendrePhoto(context, galerie: choix == 'galerie');
      if (p != null) nouveaux.add(p);
    }
    if (nouveaux.isEmpty) return;
    final tous = [...fichiers, ...nouveaux];
    if (tous.length > maximum && context.mounted) {
      afficherMessage(context, '$maximum fichiers au plus.', erreur: true);
    }
    onChanged(tous.take(maximum).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final f in fichiers)
        Stack(clipBehavior: Clip.none, children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: AppColors.carte,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.bordure),
            ),
            clipBehavior: Clip.antiAlias,
            child: estImage(f)
                ? Image.file(File(f), fit: BoxFit.cover)
                : Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.description_rounded, color: AppColors.marine),
                      Text(f.split(RegExp(r'[/\\]')).last,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 10)),
                    ]),
                  ),
          ),
          Positioned(
            top: -8,
            right: -8,
            child: Material(
              color: AppColors.rouge,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => onChanged([...fichiers]..remove(f)),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 16, color: Colors.white),
                ),
              ),
            ),
          ),
        ]),
      if (fichiers.length < maximum)
        Material(
          color: AppColors.marineClair,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _ajouter(context),
            child: const SizedBox(
              width: 84,
              height: 84,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.add_a_photo_rounded, color: AppColors.marine),
                SizedBox(height: 4),
                Text('Ajouter', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.marine, fontSize: 12)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

// ── Envoi ────────────────────────────────────────────────────────────────

class BoutonEnvoi extends StatelessWidget {
  final String libelle;
  final bool enCours;
  final VoidCallback? onPressed;
  final Color couleur;
  const BoutonEnvoi({
    super.key,
    required this.libelle,
    required this.enCours,
    required this.onPressed,
    this.couleur = AppColors.vert,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: couleur,
              minimumSize: const Size.fromHeight(56),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            onPressed: enCours ? null : onPressed,
            child: enCours
                ? const SizedBox(
                    width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(libelle),
          ),
        ),
      );
}

void afficherMessage(BuildContext context, String message, {bool erreur = false, Color? couleur}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: couleur ?? (erreur ? AppColors.rouge : AppColors.vertTexte),
    ));
}

/// Envoie une saisie ; affiche l'erreur du serveur si elle est refusée.
/// Sans réseau (mode hors ligne activé sur le web), la saisie est gardée sur
/// le téléphone et partira d'elle-même. Renvoie vrai si elle est envoyée ou
/// gardée : le formulaire peut se fermer.
///
/// [titre] et [detail] : ce qu'affichent les listes tant qu'elle attend.
Future<bool> envoyerSaisie(
  BuildContext context,
  Saisie saisie,
  Map<String, dynamic> champs, {
  Map<String, String> fichiersUniques = const {},
  List<String> fichiers = const [],
  required String titre,
  String detail = '',
  required String succes,
}) async {
  final envois = context.read<EnvoisProvider>();
  final donnees = context.read<DonneesProvider>();
  try {
    final r = await envois.soumettre(saisie, champs,
        fichiersUniques: fichiersUniques, fichiers: fichiers, titre: titre, detail: detail);
    if (r == ResultatEnvoi.envoye) {
      donnees.saisieEnregistree(saisie);
      if (context.mounted) afficherMessage(context, succes);
    } else if (context.mounted) {
      afficherMessage(context,
          "Pas de réseau : saisie gardée sur le téléphone. Elle partira d'elle-même dès le retour du réseau.",
          couleur: AppColors.marine);
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      afficherMessage(context, messageErreurApi(e) ?? "L'envoi a échoué. Réessayez.", erreur: true);
    }
    return false;
  }
}

/// Contexte lu sans réseau : prévenir que le serveur vérifiera à l'envoi.
class AvisHorsLigne extends StatelessWidget {
  const AvisHorsLigne({super.key});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.marineClair, borderRadius: BorderRadius.circular(14)),
        child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.wifi_off_rounded, size: 18, color: AppColors.marine),
          SizedBox(width: 8),
          Expanded(
            child: Text(
                "Hors ligne : compteur, prix et tournée viennent de la dernière connexion. "
                "Le serveur vérifiera tout à l'envoi.",
                style: TextStyle(fontSize: 12.5, color: AppColors.marine, height: 1.35)),
          ),
        ]),
      );
}

/// Contexte du véhicule (compteur, prix, tournée) avec gestion d'erreur.
Future<ContexteVehicule?> chargerContexte(BuildContext context, VehiculeCourt v) async {
  try {
    return await mobileService.contexte(v.id);
  } catch (e) {
    if (context.mounted) {
      afficherMessage(context, messageErreurApi(e) ?? 'Véhicule indisponible.', erreur: true);
    }
    return null;
  }
}
