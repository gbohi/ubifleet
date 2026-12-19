// lib/core/widgets/logo_ubi.dart

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Logo UBI « La route » : le U devient une route où roule une voiture.
const logoUbiSvg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="14 10.75 82 76"><path fill="#71BA7D" d="M20 16h16v15.5H20z"/><path fill="#71BA7D" fill-rule="evenodd" d="M51 16h18c12 0 21 10 21 22.5S81 61 69 61H51z M51 31.5h17c2.5 0 4.5 1.5 4.5 7s-2 7-4.5 7H51z"/><path fill="#71BA7D" d="M20 45.5h16V57c0 3.5 3.2 6.4 7.5 6.4S51 60.5 51 57V45.5h15V62c0 11-10 19.5-22.8 19.5S20 73 20 62z"/><path d="M28 47.5V60c0 7.6 6.8 12.6 15.3 12.6S58.5 67.6 58.5 60V47.5" fill="none" stroke="#FFFFFF" stroke-width="1.3" stroke-linecap="round" stroke-dasharray="2.6 2.6"/><g transform="translate(47.6 72.1) rotate(-14)"><rect x="-7.2" y="-4.3" width="14.4" height="8.6" rx="2.6" fill="#13294B"/><rect x="-2.2" y="-3.3" width="4.6" height="6.6" rx="1.2" fill="#2C4673"/><path d="M2.6-3.3h1.9c.6 0 1 .4 1 1v4.6c0 .6-.4 1-1 1H2.6z" fill="#BFD8F2"/><path d="M-3-3.3h-1.4c-.6 0-1 .4-1 1v4.6c0 .6.4 1 1 1H-3z" fill="#8FB0D6"/><circle cx="6.6" cy="-2.6" r=".9" fill="#FFD66B"/><circle cx="6.6" cy="2.6" r=".9" fill="#FFD66B"/></g></svg>''';

/// Logo seul, à la taille demandée (largeur).
class LogoUbi extends StatelessWidget {
  final double largeur;
  const LogoUbi({super.key, this.largeur = 64});

  @override
  Widget build(BuildContext context) => SvgPicture.string(
        logoUbiSvg,
        width: largeur,
        height: largeur * 76 / 82,
        semanticsLabel: 'Logo UBI',
      );
}

/// Logo sur sa tuile blanche arrondie + « UbiFleet » (Fleet en vert).
class SignatureUbiFleet extends StatelessWidget {
  final double tuile;
  final Color couleurTexte;
  const SignatureUbiFleet(
      {super.key, this.tuile = 78, this.couleurTexte = Colors.white});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      TuileUbi(taille: tuile),
      const SizedBox(width: 14),
      Text.rich(
        TextSpan(children: [
          TextSpan(text: 'Ubi', style: TextStyle(color: couleurTexte)),
          const TextSpan(
              text: 'Fleet', style: TextStyle(color: Color(0xFF71BA7D))),
        ]),
        style: TextStyle(
            fontSize: tuile / 3, fontWeight: FontWeight.w800, letterSpacing: -0.3),
      ),
    ]);
  }
}

/// Logo sur sa tuile blanche arrondie. Même dessin que l'écran de lancement
/// natif (outils/icones/generer.js) : ne pas changer l'un sans l'autre.
class TuileUbi extends StatelessWidget {
  final double taille;
  const TuileUbi({super.key, this.taille = 84});

  @override
  Widget build(BuildContext context) => Container(
        width: taille,
        height: taille,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(taille * 0.28),
          boxShadow: const [
            BoxShadow(color: Color(0x2E000000), blurRadius: 20, offset: Offset(0, 8)),
          ],
        ),
        child: LogoUbi(largeur: taille * 0.82),
      );
}
