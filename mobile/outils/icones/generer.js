// Génère l'icône de l'application et les images de l'écran de lancement
// (Android, iOS) à partir de logo_ubi.svg (même dessin que lib/core/widgets/logo_ubi.dart).
//
//   cd mobile/outils/icones && node generer.js
//
// Nécessite Node et Playwright (Chromium).
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const RACINE = path.resolve(__dirname, '../..');
const SVG = fs.readFileSync(path.join(__dirname, 'logo_ubi.svg'), 'utf8').trim();
const RES = path.join(RACINE, 'android/app/src/main/res');
const IOS = path.join(RACINE, 'ios/Runner/Assets.xcassets');
const DENSITES = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };

// Tuile du démarrage : identique à SignatureUbiFleet / TuileUbi (84 points)
const TUILE = 84;

/** Une image : toile `toile` (unités logiques) rendue à l'échelle `echelle`. */
function html({ toile, fond = 'transparent', tuile = null, rayon = 0, ombre = false, logo }) {
  const t = tuile
    ? `<div style="position:absolute;left:${(toile - tuile) / 2}px;top:${(toile - tuile) / 2}px;width:${tuile}px;height:${tuile}px;
         background:#fff;border-radius:${rayon}px;${ombre ? 'box-shadow:0 8px 20px rgba(0,0,0,.18);' : ''}"></div>`
    : '';
  // Le logo est cadré par le SVG lui-même (viewBox élargi à toute la toile) :
  // pas de position fractionnaire arrondie au pixel par le navigateur.
  const [vx, vy, vl, vh] = SVG.match(/viewBox="([^"]+)"/)[1].split(/\s+/).map(Number);
  const k = toile / logo * vl;
  const vb = [vx + vl / 2 - k / 2, vy + vh / 2 - k / 2, k, k].join(' ');
  const svg = SVG.replace(/viewBox="[^"]+"/, `viewBox="${vb}"`)
    .replace('<svg ', `<svg width="${toile}" height="${toile}" style="position:absolute;left:0;top:0" `);
  return `<html style="background:transparent"><body style="margin:0;background:transparent">
    <div id="c" style="position:relative;width:${toile}px;height:${toile}px;background:${fond};overflow:hidden">${t}
      ${svg}</div></body></html>`;
}

async function rendre(page, opts, echelle, fichier) {
  await page.setViewportSize({ width: Math.ceil(opts.toile) + 2, height: Math.ceil(opts.toile) + 2 });
  await page.setContent(html(opts));
  fs.mkdirSync(path.dirname(fichier), { recursive: true });
  await page.screenshot({
    path: fichier,
    clip: { x: 0, y: 0, width: opts.toile, height: opts.toile },
    omitBackground: !opts.fond || opts.fond === 'transparent',
  });
  console.log(path.relative(RACINE, fichier));
}

(async () => {
  const navigateur = await chromium.launch();
  for (const [densite, echelle] of Object.entries(DENSITES)) {
    const page = await navigateur.newPage({ deviceScaleFactor: echelle });
    // Icône Android classique (48 dp) : tuile blanche arrondie
    await rendre(page, { toile: 48, tuile: 44, rayon: 11, logo: 36 }, echelle,
      path.join(RES, `mipmap-${densite}/ic_launcher.png`));
    // Icône adaptative (108 dp, zone sûre 66 dp) : logo seul sur fond blanc (couleur)
    await rendre(page, { toile: 108, logo: 50 }, echelle,
      path.join(RES, `mipmap-${densite}/ic_launcher_foreground.png`));
    // Lancement avant Android 12 : tuile au centre de l'écran marine
    await rendre(page, { toile: 140, tuile: TUILE, rayon: TUILE * 0.28, ombre: true, logo: TUILE * 0.82 }, echelle,
      path.join(RES, `drawable-${densite}/lancement_tuile.png`));
    // Android 12+ : icône du lancement système (288 dp, cercle visible de 192 dp)
    await rendre(page, { toile: 288, tuile: TUILE, rayon: TUILE * 0.28, logo: TUILE * 0.82 }, echelle,
      path.join(RES, `drawable-${densite}/lancement_android12.png`));
    await page.close();
  }

  // iOS : icônes opaques (le système arrondit les coins)
  const contenu = JSON.parse(fs.readFileSync(path.join(IOS, 'AppIcon.appiconset/Contents.json'), 'utf8'));
  const faits = new Set();
  for (const img of contenu.images) {
    if (faits.has(img.filename)) continue;
    faits.add(img.filename);
    const cote = parseFloat(img.size);
    const echelle = parseFloat(img.scale);
    const page = await navigateur.newPage({ deviceScaleFactor: echelle });
    await rendre(page, { toile: cote, fond: '#ffffff', logo: cote * 0.74 }, echelle,
      path.join(IOS, 'AppIcon.appiconset', img.filename));
    await page.close();
  }
  // iOS : image de l'écran de lancement (140 points)
  for (const [suffixe, echelle] of [['', 1], ['@2x', 2], ['@3x', 3]]) {
    const page = await navigateur.newPage({ deviceScaleFactor: echelle });
    await rendre(page, { toile: 140, tuile: TUILE, rayon: TUILE * 0.28, ombre: true, logo: TUILE * 0.82 }, echelle,
      path.join(IOS, `LaunchImage.imageset/LaunchImage${suffixe}.png`));
    await page.close();
  }
  await navigateur.close();
})();
