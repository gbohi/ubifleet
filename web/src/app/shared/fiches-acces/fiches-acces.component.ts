// UbiFleet — Identifiants de l'application mobile à remettre aux chauffeurs.
// Le mot de passe provisoire n'est affiché qu'ici, une seule fois : on
// l'imprime (une fiche par chauffeur, à découper) ou on le recopie.
import { ChangeDetectionStrategy, Component, input, output, signal } from '@angular/core';
import { FicheAcces } from '../../core/models';
import { LOGO_UBI_TUILE_SVG } from '../logo-ubi/logo-ubi-svg';

@Component({
  selector: 'ubi-fiches-acces',
  standalone: true,
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="modal-backdrop" (click)="$event.target === $event.currentTarget && demanderFermeture()">
      <div class="modal-container fa-modal" role="dialog" aria-modal="true" [attr.aria-label]="titre()">
        <div class="modal-header">
          <div>
            <div class="modal-title"><i class="fas fa-mobile-alt"></i> {{ titre() }}</div>
            <div class="fa-sous-titre">{{ fiches().length }} chauffeur(s)</div>
          </div>
          <button class="modal-close" type="button" (click)="demanderFermeture()" aria-label="Fermer">
            <i class="fas fa-times"></i>
          </button>
        </div>

        <div class="fa-avertissement">
          <i class="fas fa-exclamation-triangle"></i>
          <span>Les mots de passe <strong>ne seront plus affichés</strong> après fermeture : imprimez-les ou
            notez-les maintenant. Le chauffeur choisira son propre mot de passe à sa première connexion.</span>
        </div>

        <div class="fa-liste">
          @for (f of fiches(); track f.chauffeur) {
            <div class="fa-ligne">
              <div class="fa-qui">
                <strong>{{ f.nom_complet }}</strong>
                <span>{{ f.agence_nom }}</span>
              </div>
              <div class="fa-champ">
                <span>Identifiant</span>
                <code>{{ f.identifiant }}</code>
              </div>
              <div class="fa-champ">
                <span>Mot de passe provisoire</span>
                <code class="fa-mdp">{{ f.mot_de_passe }}</code>
              </div>
              <button class="btn btn-icon btn-sm" type="button" (click)="copier(f)"
                      [attr.aria-label]="'Copier les identifiants de ' + f.nom_complet"
                      [title]="copie() === f.chauffeur ? 'Copié' : 'Copier'">
                <i [class]="copie() === f.chauffeur ? 'fas fa-check' : 'far fa-copy'"></i>
              </button>
            </div>
          }
        </div>

        @if (erreurs().length) {
          <div class="fa-erreurs">
            <strong>Non créés :</strong>
            <ul>@for (e of erreurs(); track e) { <li>{{ e }}</li> }</ul>
          </div>
        }

        <div class="fa-actions">
          @if (confirmer()) {
            <span class="fa-question">Fermer sans imprimer ?</span>
            <button class="btn btn-outline" type="button" (click)="confirmer.set(false)">Non</button>
            <button class="btn btn-danger" type="button" (click)="fermer.emit()">Oui, fermer</button>
          } @else {
            <button class="btn btn-outline" type="button" (click)="demanderFermeture()">Fermer</button>
            <button class="btn btn-primary" type="button" (click)="imprimer()">
              <i class="fas fa-print"></i> Imprimer {{ fiches().length > 1 ? 'les fiches' : 'la fiche' }}
            </button>
          }
        </div>
      </div>
    </div>
  `,
  styles: [`
    .fa-modal { width: 680px; }
    .modal-title i { color: var(--green-dark); margin-right: 6px; }
    .fa-sous-titre { font-size: 12px; color: var(--gray-500); margin-top: 4px; }
    .fa-avertissement {
      display: flex; gap: 10px; align-items: flex-start;
      background: #fff7e6; border: 1px solid #f5d08a; color: #7a5200;
      border-radius: var(--radius-md); padding: 10px 14px; font-size: 13px; line-height: 1.45;
      margin-bottom: 16px;
      i { margin-top: 2px; }
    }
    .fa-liste { display: flex; flex-direction: column; gap: 8px; max-height: 46vh; overflow-y: auto; }
    .fa-ligne {
      display: grid; grid-template-columns: 1.4fr 1fr 1.2fr auto; gap: 12px; align-items: center;
      border: 1px solid var(--gray-200); border-radius: var(--radius-md); padding: 10px 14px;
    }
    .fa-qui { display: flex; flex-direction: column; min-width: 0;
      strong { color: var(--navy); font-size: 14px; }
      span { color: var(--gray-500); font-size: 12px; }
    }
    .fa-champ { display: flex; flex-direction: column; gap: 2px;
      span { font-size: 11px; color: var(--gray-500); text-transform: uppercase; letter-spacing: .4px; }
      code { font-size: 15px; font-weight: 700; color: var(--navy); font-family: 'JetBrains Mono', Consolas, monospace; }
    }
    .fa-mdp { letter-spacing: 1.5px; }
    .fa-erreurs { margin-top: 12px; font-size: 13px; color: var(--danger);
      ul { margin: 4px 0 0 18px; padding: 0; }
    }
    .fa-actions { display: flex; justify-content: flex-end; align-items: center; gap: 10px; margin-top: 20px; }
    .fa-question { font-size: 13px; color: var(--gray-600); margin-right: auto; }
    @media (max-width: 640px) {
      .fa-ligne { grid-template-columns: 1fr 1fr; }
      .fa-qui { grid-column: 1 / -1; }
    }
  `],
})
export class FichesAccesComponent {
  fiches  = input.required<FicheAcces[]>();
  erreurs = input<string[]>([]);
  titre   = input("Accès à l'application mobile");
  fermer  = output<void>();

  copie = signal<string | null>(null);
  confirmer = signal(false);
  private imprime = false;

  demanderFermeture(): void {
    if (this.imprime) { this.fermer.emit(); return; }
    this.confirmer.set(true);
  }

  copier(f: FicheAcces): void {
    const texte = `UbiFleet — ${f.nom_complet}\nIdentifiant : ${f.identifiant}\nMot de passe provisoire : ${f.mot_de_passe}`;
    navigator.clipboard?.writeText(texte).then(() => {
      this.copie.set(f.chauffeur);
      setTimeout(() => this.copie.set(null), 1500);
    }).catch(() => {});
  }

  /** Une fiche par chauffeur (à découper), dans une fenêtre à part. */
  imprimer(): void {
    const echapper = (t: string) => t.replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]!));
    const fiches = this.fiches().map(f => `
      <section class="fiche">
        <header>${LOGO_UBI_TUILE_SVG}<div><b>Ubi<span>Fleet</span></b><small>Application mobile</small></div></header>
        <p class="nom">${echapper(f.nom_complet)}</p>
        <p class="agence">${echapper(f.agence_nom)}</p>
        <dl>
          <dt>Identifiant</dt><dd>${echapper(f.identifiant)}</dd>
          <dt>Mot de passe provisoire</dt><dd class="mdp">${echapper(f.mot_de_passe)}</dd>
        </dl>
        <p class="note">À la première connexion, l'application vous demandera de choisir votre propre mot de passe.
          Ne communiquez jamais votre mot de passe.</p>
      </section>`).join('');
    const fenetre = window.open('', '_blank', 'width=900,height=700');
    if (!fenetre) { window.alert("Autorisez les fenêtres surgissantes (pop-up) pour imprimer."); return; }
    fenetre.document.write(`<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8">
      <title>Accès application mobile — UbiFleet</title>
      <style>
        @page { size: A4; margin: 12mm; }
        body { font-family: Arial, Helvetica, sans-serif; color: #13294B; margin: 0; }
        .grille { display: grid; grid-template-columns: 1fr 1fr; gap: 0; }
        .fiche { border: 1px dashed #9aa5b4; padding: 14px 16px; break-inside: avoid; }
        header { display: flex; gap: 10px; align-items: center; margin-bottom: 10px; }
        header > svg { width: 34px; height: 34px; flex-shrink: 0; }
        header b { display: block; font-size: 17px; } header b span { color: #3f9a55; }
        header small { color: #6b7280; font-size: 11px; }
        .nom { font-size: 15px; font-weight: bold; margin: 0; }
        .agence { font-size: 12px; color: #6b7280; margin: 2px 0 10px; }
        dl { display: grid; grid-template-columns: auto 1fr; gap: 6px 12px; margin: 0; align-items: baseline; }
        dt { font-size: 11px; color: #6b7280; text-transform: uppercase; }
        dd { margin: 0; font: bold 16px 'Courier New', monospace; }
        .mdp { letter-spacing: 2px; font-size: 18px; }
        .note { font-size: 10.5px; color: #4b5563; margin: 10px 0 0; line-height: 1.4; }
      </style></head><body><div class="grille">${fiches}</div>
      <script>window.onload = () => { window.print(); };<\/script></body></html>`);
    fenetre.document.close();
    this.imprime = true;
    this.confirmer.set(false);
  }
}
