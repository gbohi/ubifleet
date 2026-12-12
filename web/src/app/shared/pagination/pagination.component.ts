// UbiFleet — Pagination réutilisable
//
// Listes côté serveur : passer le total renvoyé par l'API et recharger sur (pageChange).
// Listes côté navigateur : afficher `liste.slice(debut, fin)` (cf. paginer()).
import { ChangeDetectionStrategy, Component, computed, input, output } from '@angular/core';

/** Découpe une liste déjà chargée pour la page demandée. */
export function paginer<T>(liste: T[], page: number, taille: number): T[] {
  return liste.slice((page - 1) * taille, page * taille);
}

@Component({
  selector: 'ubi-pagination',
  standalone: true,
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    @if (total() > taille()) {
      <nav class="ubi-pagination" aria-label="Pagination">
        <button type="button" class="pg-btn" [disabled]="page() <= 1" (click)="aller(page() - 1)" aria-label="Page précédente">‹</button>
        @for (p of pages(); track $index) {
          @if (p === 0) { <span class="pg-sep">…</span> }
          @else { <button type="button" class="pg-btn" [class.actif]="p === page()" (click)="aller(p)">{{ p }}</button> }
        }
        <button type="button" class="pg-btn" [disabled]="page() >= nbPages()" (click)="aller(page() + 1)" aria-label="Page suivante">›</button>
        <span class="pg-info">{{ debut() }}–{{ fin() }} sur {{ total() }}</span>
      </nav>
    }
  `,
  styles: [`
    .ubi-pagination { display: flex; align-items: center; gap: 4px; flex-wrap: wrap; padding: 12px 16px; }
    .pg-btn { min-width: 32px; height: 32px; padding: 0 8px; border: 1px solid var(--gray-200); border-radius: var(--radius-md);
      background: var(--white); color: var(--gray-600, #4b5563); font-size: 13px; cursor: pointer; font-family: inherit; }
    .pg-btn:hover:not(:disabled):not(.actif) { border-color: var(--navy); color: var(--navy); }
    .pg-btn.actif { background: var(--navy); border-color: var(--navy); color: #fff; font-weight: 600; cursor: default; }
    .pg-btn:disabled { opacity: .4; cursor: not-allowed; }
    .pg-sep { color: var(--gray-400); padding: 0 2px; }
    .pg-info { margin-left: auto; font-size: 12px; color: var(--gray-400); white-space: nowrap; }
  `],
})
export class PaginationComponent {
  total  = input.required<number>();
  page   = input.required<number>();
  taille = input(25);
  pageChange = output<number>();

  nbPages = computed(() => Math.max(1, Math.ceil(this.total() / this.taille())));
  debut   = computed(() => this.total() ? (this.page() - 1) * this.taille() + 1 : 0);
  fin     = computed(() => Math.min(this.total(), this.page() * this.taille()));

  /** 1 … p-1 p p+1 … n (0 = points de suspension). */
  pages = computed(() => {
    const n = this.nbPages(), p = this.page();
    const res: number[] = [];
    for (let i = 1; i <= n; i++) {
      if (i === 1 || i === n || Math.abs(i - p) <= 1) res.push(i);
      else if (res[res.length - 1] !== 0) res.push(0);
    }
    return res;
  });

  aller(p: number): void {
    if (p >= 1 && p <= this.nbPages() && p !== this.page()) this.pageChange.emit(p);
  }
}
