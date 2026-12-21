// UbiFleet — Chauffeurs List Component (Angular 18)
import {
  Component, inject, OnInit,
  ChangeDetectionStrategy, signal
} from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { DatePipe } from '@angular/common';
import { ChauffeursStore } from '../../../store/chauffeurs/chauffeurs.store';
import { AgenceApiService, ChauffeurApiService } from '../../../core/services/api.service';
import { Agence, Chauffeur, FicheAcces } from '../../../core/models';
import { FichesAccesComponent } from '../../../shared/fiches-acces/fiches-acces.component';
import { exporterCsv } from '../../carburant/analyses/filtres-analyse.component';

@Component({
  selector: 'ubi-chauffeurs-list',
  standalone: true,
  imports: [RouterLink, DatePipe, FichesAccesComponent],
  templateUrl: './chauffeurs-list.component.html',
  styleUrls: ['./chauffeurs-list.component.scss'],
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class ChauffeursListComponent implements OnInit {
  store        = inject(ChauffeursStore);
  private router       = inject(Router);
  private agenceApi    = inject(AgenceApiService);
  private chauffeurApi = inject(ChauffeurApiService);

  agences       = signal<Agence[]>([]);
  viewMode      = signal<'cards' | 'table'>('cards');
  deleteConfirm = signal<string | null>(null);

  statutChips = [
    { label: 'En poste',  value: 'en_poste' },
    { label: 'Actifs',    value: 'actif' },
    { label: 'En congé',  value: 'conge' },
    { label: 'Absents',   value: 'absent' },
    { label: 'Suspendus', value: 'suspendu' },
    { label: 'Départs',   value: 'depart' },
    { label: 'Tous',      value: '' },
  ];

  /** Totaux de tout l'effectif (agence et recherche appliquées), pas de la seule page affichée. */
  stats = signal<any | null>(null);

  // ── Export : filtres de la liste appliqués, toutes les pages ──
  exportEnCours = signal(false);
  exporter(): void {
    if (this.exportEnCours()) return;
    const f = this.store.filters();
    const params: Record<string, any> = { page_size: 1000, ordering: 'nom' };
    if (f.search) params['search'] = f.search;
    if (f.agence) params['agence'] = f.agence;
    if (f.statut === 'en_poste') params['en_poste'] = 1; else if (f.statut) params['statut'] = f.statut;
    const tous: any[] = [];
    this.exportEnCours.set(true);
    const page = (n: number) => this.chauffeurApi.getAll({ ...params, page: n }).subscribe({
      next: (r: any) => {
        const l = Array.isArray(r) ? r : (r.results ?? []);
        tous.push(...l);
        if (!Array.isArray(r) && r.next) { page(n + 1); return; }
        this.exportEnCours.set(false);
        const fr = (d?: string | null) => d ? d.split('-').reverse().join('/') : '';
        exporterCsv(`chauffeurs_${new Date().toISOString().slice(0, 10)}.csv`,
          ['Matricule', 'Nom', 'Prénom', 'Agence', 'Statut', 'Téléphone', 'Email', 'Date de naissance',
           'N° permis', 'Catégories', 'Obtention permis', 'Expiration permis', 'N° chauffeur Total',
           'Véhicule attitré', 'Documents', 'Documents expirés', 'Adresse', 'Notes'],
          tous.map((c: any) => [c.matricule, c.nom, c.prenom, c.agence_nom ?? '', c.statut_display ?? c.statut,
            c.telephone ?? '', c.email ?? '', fr(c.date_naissance), c.numero_permis ?? '', c.categories_permis ?? '',
            fr(c.date_obtention_permis), fr(c.date_expiration_permis), c.numero_chauffeur_total ?? '',
            c.vehicule_actuel?.immatriculation ?? '', c.nb_documents ?? 0, c.documents_expires ?? 0,
            c.adresse ?? '', c.notes ?? '']));
      },
      error: () => this.exportEnCours.set(false),
    });
    page(1);
  }

  // ── Import Excel / CSV ──
  importOuvert   = signal(false);
  importFichier  = signal<File | null>(null);
  importEnCours  = signal(false);
  importErreur   = signal('');
  importResultat = signal<any | null>(null);

  ouvrirImport(): void {
    this.importFichier.set(null); this.importErreur.set(''); this.importResultat.set(null); this.importOuvert.set(true);
  }
  fermerImport(): void { this.importOuvert.set(false); }
  choisirFichierImport(e: Event): void {
    this.importFichier.set((e.target as HTMLInputElement).files?.[0] ?? null);
    this.importErreur.set(''); this.importResultat.set(null);
  }
  lancerImport(): void {
    const f = this.importFichier();
    if (!f || this.importEnCours()) return;
    this.importEnCours.set(true); this.importErreur.set(''); this.importResultat.set(null);
    this.chauffeurApi.importerExcel(f).subscribe({
      next: r => { this.importEnCours.set(false); this.importResultat.set(r); this.store.loadChauffeurs(); this.chargerStats(); },
      error: err => { this.importEnCours.set(false); this.importErreur.set(err?.error?.detail ?? "Erreur lors de l'import."); },
    });
  }
  /** Modèle CSV (s'ouvre dans Excel) : en-têtes reconnus et deux exemples. */
  telechargerModele(): void {
    const ag = this.agences()[0]?.code ?? 'ABJ';
    const lignes = [
      ['matricule', 'nom', 'prenom', 'agence', 'telephone', 'email', 'date_naissance', 'numero_permis',
       'categories_permis', 'date_obtention_permis', 'date_expiration_permis', 'numero_chauffeur_total', 'adresse', 'notes'],
      ['CH001', 'KONE', 'Awa', ag, '0707070707', '', '15/03/1988', 'AB123456', 'B', '10/01/2010', '10/01/2030', '', '', ''],
      ['CH002', 'TRAORE', 'Ali', ag, '', '', '', '', '', '', '', '', '', ''],
    ];
    const csv = '\uFEFF' + lignes.map(l => l.join(';')).join('\r\n');
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8;' }));
    a.download = 'modele_import_chauffeurs.csv';
    a.click(); URL.revokeObjectURL(a.href);
  }
  archiveErreur = signal('');
  private chargerStats(): void {
    const f = this.store.filters();
    const params: Record<string, any> = {};
    if (f.search) params['search'] = f.search;
    if (f.agence) params['agence'] = f.agence;
    this.chauffeurApi.getStats(params).subscribe({ next: s => this.stats.set(s), error: () => {} });
  }
  private recharger(): void { this.store.loadChauffeurs(); this.chargerStats(); }

  ngOnInit(): void {
    this.recharger();
    this.store.loadPermisExpirant();
    this.agenceApi.getAll().subscribe({
      next: (list) => this.agences.set(Array.isArray(list) ? list : []),
      error: () => this.agences.set([]),
    });
  }

  // ── Accès à l'application mobile ──
  readonly accesOptions = [
    { value: '', label: 'Tous' },
    { value: 'avec', label: 'Avec accès' },
    { value: 'sans', label: 'Sans accès' },
    { value: 'inactif', label: 'Accès désactivé' },
  ];
  onAccesFilter(valeur: string): void {
    this.store.setFilter('acces', valeur);
    this.recharger();
  }
  accesClasse(c: Chauffeur): string {
    const a = c.acces_mobile;
    if (!a) return 'acces-aucun';
    if (!a.actif) return 'acces-inactif';
    return a.doit_changer_mdp ? 'acces-provisoire' : 'acces-actif';
  }
  accesLibelle(c: Chauffeur): string {
    const a = c.acces_mobile;
    if (!a) return 'Sans accès';
    if (!a.actif) return 'Désactivé';
    return a.doit_changer_mdp ? 'Jamais connecté' : 'Accès actif';
  }
  accesTitre(c: Chauffeur): string {
    const a = c.acces_mobile;
    if (!a) return "Pas d'accès à l'application mobile";
    if (!a.actif) return 'Accès désactivé';
    return a.doit_changer_mdp ? 'Mot de passe provisoire pas encore changé' : 'Le chauffeur se connecte avec son matricule';
  }

  lotOuvert   = signal(false);
  lotEnCours  = signal(false);
  lotErreur   = signal('');
  lotResultat = signal<{ fiches: FicheAcces[]; erreurs: string[] } | null>(null);
  ouvrirLot(): void { this.lotErreur.set(''); this.lotOuvert.set(true); }
  /** Rappelle les filtres appliqués (agence, recherche) au lot. */
  lotPortee(): string {
    const f = this.store.filters();
    const parts: string[] = [];
    const agence = this.agences().find(a => a.id === f.agence);
    if (agence) parts.push(`de l'agence ${agence.nom}`);
    if (f.search) parts.push(`correspondant à « ${f.search} »`);
    return parts.length ? ' ' + parts.join(' et ') : '';
  }
  creerLot(): void {
    const f = this.store.filters();
    const filtres: Record<string, any> = {};
    if (f.search) filtres['search'] = f.search;
    if (f.agence) filtres['agence'] = f.agence;
    this.lotEnCours.set(true); this.lotErreur.set('');
    this.chauffeurApi.creerAccesLot(filtres).subscribe({
      next: r => {
        this.lotEnCours.set(false);
        if (!r.fiches.length && !r.erreurs.length) { this.lotErreur.set('Tous ces chauffeurs ont déjà un accès.'); return; }
        this.lotOuvert.set(false);
        this.lotResultat.set({ fiches: r.fiches, erreurs: r.erreurs });
        this.store.loadChauffeurs();
      },
      error: err => { this.lotEnCours.set(false); this.lotErreur.set(err?.error?.detail ?? 'Création impossible.'); },
    });
  }

  onSearch(event: Event): void {
    this.store.setFilter('search', (event.target as HTMLInputElement).value);
    this.recharger();
  }

  onAgenceFilter(event: Event): void {
    this.store.setFilter('agence', (event.target as HTMLSelectElement).value);
    this.recharger();
  }

  onStatutFilter(statut: string): void {
    this.store.setFilter('statut', statut);
    this.store.loadChauffeurs();
  }

  resetFilters(): void {
    this.store.setFilter('search', '');
    this.store.setFilter('agence', '');
    this.store.setFilter('statut', 'en_poste');
    this.store.setFilter('acces', '');
    this.recharger();
  }

  goToDetail(id: string): void  { this.router.navigate(['/chauffeurs', id]); }
  goToEdit(event: Event, id: string): void {
    event.stopPropagation();
    this.router.navigate(['/chauffeurs', id, 'modifier']);
  }
  goToNew(): void { this.router.navigate(['/chauffeurs', 'nouveau']); }

  confirmDelete(event: Event, id: string): void {
    event.stopPropagation();
    this.deleteConfirm.set(id);
  }
  cancelDelete(): void  { this.deleteConfirm.set(null); }
  doDelete(id: string): void {
    this.archiveErreur.set('');
    this.chauffeurApi.archiver(id).subscribe({
      next: () => { this.deleteConfirm.set(null); this.recharger(); },
      error: err => this.archiveErreur.set(err?.error?.detail ?? 'Archivage impossible.'),
    });
  }

  onPageChange(page: number): void {
    this.store.setPage(page);
    this.store.loadChauffeurs();
  }

  get totalPages(): number {
    const p = this.store.pagination();
    return Math.ceil(p.total / p.pageSize) || 1;
  }

  get pages(): number[] {
    const total = this.totalPages;
    const cur   = this.store.pagination().page;
    const range: number[] = [];
    for (let i = Math.max(1, cur - 2); i <= Math.min(total, cur + 2); i++) range.push(i);
    return range;
  }

  permisUrgenceClass(c: Chauffeur): string {
    if (c.permis_expire) return 'danger';
    const j = c.jours_expiration_permis;
    if (j !== null && j <= 30) return 'danger';
    if (j !== null && j <= 60) return 'warning';
    return 'ok';
  }

  statutBadgeClass(statut: string): string {
    const map: Record<string, string> = {
      actif: 'badge-green', conge: 'badge-info',
      absent: 'badge-warning', suspendu: 'badge-danger', depart: 'badge-gray',
    };
    return map[statut] ?? 'badge-gray';
  }

  trackById(_: number, c: Chauffeur): string { return c.id; }
}
