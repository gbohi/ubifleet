// UbiFleet — Chauffeur Form Component (Angular 18 — Ajout & Modification)
import {
  Component, inject, OnInit, input,
  ChangeDetectionStrategy, signal, computed
} from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { FormBuilder, Validators, ReactiveFormsModule } from '@angular/forms';
import { ChauffeurApiService, AgenceApiService, ParametrageApiService } from '../../../core/services/api.service';
import { Observable, forkJoin, of } from 'rxjs';
import { catchError, map } from 'rxjs/operators';
import { toSignal } from '@angular/core/rxjs-interop';
import { AccesMobile, Agence, FicheAcces } from '../../../core/models';
import { messageErreurApi } from '../../../core/services/fenetre-saisie.service';

@Component({
  selector: 'ubi-chauffeur-form',
  standalone: true,
  imports: [ReactiveFormsModule, RouterLink],
  templateUrl: './chauffeur-form.component.html',
  styleUrls: ['./chauffeur-form.component.scss'],
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class ChauffeurFormComponent implements OnInit {
  id = input<string | undefined>(undefined);

  private fb           = inject(FormBuilder);
  private router       = inject(Router);
  private chauffeurApi = inject(ChauffeurApiService);
  private agenceApi    = inject(AgenceApiService);
  private parametrageApi = inject(ParametrageApiService);

  // ── Documents (images, PDF, Word, Excel), envoyés après l'enregistrement du chauffeur ──
  readonly acceptDocuments = '.pdf,.jpg,.jpeg,.png,.webp,.doc,.docx,.xls,.xlsx,.odt,.ods,.txt';
  private readonly extensions = this.acceptDocuments.split(',').map(e => e.slice(1));
  typesDocument = signal<{ value: string; label: string }[]>([]);
  aEnvoyer = signal<{ fichier: File; type: string; expiration: string }[]>([]);
  docErreur = signal('');

  ajouterFichiers(e: Event): void {
    const input = e.target as HTMLInputElement;
    const fichiers = Array.from(input.files ?? []);
    input.value = '';
    const refus: string[] = [];
    const ok = fichiers.filter(f => {
      const ext = (f.name.split('.').pop() ?? '').toLowerCase();
      if (!this.extensions.includes(ext)) { refus.push(`${f.name} : format non accepté`); return false; }
      if (f.size > 10 * 1024 * 1024) { refus.push(`${f.name} : plus de 10 Mo`); return false; }
      return true;
    });
    this.docErreur.set(refus.join(' ; '));
    const type = this.typesDocument()[0]?.value ?? '';
    this.aEnvoyer.update(l => [...l, ...ok.map(f => ({ fichier: f, type, expiration: '' }))]);
  }
  majDocument(i: number, champ: 'type' | 'expiration', valeur: string): void {
    this.aEnvoyer.update(l => l.map((x, j) => j === i ? { ...x, [champ]: valeur } : x));
  }
  retirerFichier(i: number): void { this.aEnvoyer.update(l => l.filter((_, j) => j !== i)); }
  taille(o: number): string { return o < 1024 * 1024 ? `${Math.max(1, Math.round(o / 1024))} Ko` : `${(o / 1048576).toFixed(1)} Mo`; }
  icone(nom: string): string {
    const ext = (nom.split('.').pop() ?? '').toLowerCase();
    if (['jpg', 'jpeg', 'png', 'webp'].includes(ext)) return 'fas fa-file-image';
    if (ext === 'pdf') return 'fas fa-file-pdf';
    if (['doc', 'docx', 'odt'].includes(ext)) return 'fas fa-file-word';
    if (['xls', 'xlsx', 'ods'].includes(ext)) return 'fas fa-file-excel';
    return 'fas fa-file-alt';
  }

  // ── Accès à l'application mobile ──
  accesExistant = signal<AccesMobile | null>(null);
  donnerAcces = signal(false);

  /** Crée l'accès si la case est cochée ; un échec n'annule pas le chauffeur. */
  private creerAccesSiDemande(id: string): Observable<{ fiche?: FicheAcces; erreur?: string }> {
    if (!this.donnerAcces() || this.accesExistant() || !this.statutPermetAcces()) return of({});
    return this.chauffeurApi.creerAcces(id).pipe(
      map(r => ({ fiche: r as FicheAcces })),
      catchError(err => of({ erreur: messageErreurApi(err, "création de l'accès impossible") })));
  }

  /** Envoie les documents choisis puis ouvre la fiche ; un échec n'annule pas le chauffeur. */
  private envoyerDocuments(id: string, acces: { fiche?: FicheAcces; erreur?: string } = {}): void {
    // La fiche ouvre les identifiants à remettre (affichés une seule fois)
    const ouvrir = () => this.router.navigate(['/chauffeurs', id],
      acces.fiche ? { state: { fichesAcces: [acces.fiche] } } : {});
    const fin = (echecs: string[]) => {
      this.saving.set(false);
      const base = this.isEditMode() ? 'Chauffeur modifié avec succès.' : 'Chauffeur créé avec succès.';
      const problemes = [
        ...(echecs.length ? [`Document(s) non joint(s) : ${echecs.join(' ; ')}. Ajoutez-les depuis l'onglet Documents.`] : []),
        ...(acces.erreur ? [`Accès mobile non créé : ${acces.erreur}. Réessayez depuis la fiche.`] : []),
      ];
      if (problemes.length) {
        this.aEnvoyer.set([]);
        this.error.set(`${base} ${problemes.join(' ')}`);
        setTimeout(ouvrir, 4000);
        return;
      }
      this.success.set(base);
      setTimeout(ouvrir, acces.fiche ? 400 : 1200);
    };
    const docs = this.aEnvoyer();
    if (!docs.length) { fin([]); return; }
    forkJoin(docs.map(d => {
      const fd = new FormData();
      fd.append('chauffeur', id); fd.append('fichier', d.fichier); fd.append('type_document', d.type);
      if (d.expiration) fd.append('date_expiration', d.expiration);
      return this.chauffeurApi.enregistrerDocument(fd).pipe(
        catchError(err => of({ erreur: `${d.fichier.name} (${messageErreurApi(err, 'envoi impossible')})` })));
    })).subscribe(res => fin(res.filter((r: any) => r?.erreur).map((r: any) => r.erreur)));
  }

  isEditMode = computed(() => !!this.id());
  agences    = signal<Agence[]>([]);
  loading    = signal(false);
  saving     = signal(false);
  error      = signal('');
  success    = signal('');

  readonly statutsDisponibles = [
    { value: 'actif',    label: 'Actif' },
    { value: 'conge',    label: 'En congé' },
    { value: 'absent',   label: 'Absent' },
    { value: 'suspendu', label: 'Suspendu' },
  ];
  /** Statuts proposés : « Départ » seulement pour un chauffeur déjà parti (l'archivage se fait depuis la liste). */
  statutsProposes = computed(() => this.statutInitial() === 'depart'
    ? [...this.statutsDisponibles, { value: 'depart', label: 'Départ' }] : this.statutsDisponibles);
  private statutInitial = signal('');

  readonly categoriesPermis = ['B', 'C', 'D', 'BC', 'BD', 'CD', 'BCD', 'ABCDE'];
  /** Catégories proposées : la valeur enregistrée reste choisissable même hors liste. */
  categoriesProposees = computed(() => {
    const actuelle = this.categorieInitiale();
    return actuelle && !this.categoriesPermis.includes(actuelle)
      ? [...this.categoriesPermis, actuelle] : this.categoriesPermis;
  });
  private categorieInitiale = signal('');

  form = this.fb.group({
    nom:                  ['', [Validators.required, Validators.maxLength(100)]],
    prenom:               ['', [Validators.required, Validators.maxLength(100)]],
    matricule:            ['', [Validators.required, Validators.maxLength(20)]],
    date_naissance:       [''],
    telephone:            ['', Validators.maxLength(20)],
    email:                ['', Validators.email],
    adresse:              [''],
    numero_chauffeur_total: [''],
    numero_permis:        ['', Validators.maxLength(50)],
    categories_permis:    [''],
    date_obtention_permis: [''],
    date_expiration_permis:[''],
    agence:               ['', Validators.required],
    statut:               ['actif', Validators.required],
    notes:                [''],
  });

  get f() { return this.form.controls; }

  private statut = toSignal(this.form.controls.statut.valueChanges, { initialValue: this.form.controls.statut.value });
  statutPermetAcces = computed(() => !['suspendu', 'depart'].includes(this.statut() ?? ''));

  ngOnInit(): void {
    this.parametrageApi.getTypesDocumentChauffeur().subscribe({
      next: l => this.typesDocument.set(l.filter(t => t.actif).map(t => ({ value: t.code, label: t.libelle }))),
      error: () => {},
    });
    this.agenceApi.getAll().subscribe({
      next: (list) => this.agences.set(Array.isArray(list) ? list : []),
      error: () => {},
    });

    if (this.isEditMode() && this.id()) {
      this.loading.set(true);
      this.chauffeurApi.getById(this.id()!).subscribe({
        next: (c) => {
          this.form.patchValue({
            nom:                    c.nom,
            prenom:                 c.prenom,
            matricule:              c.matricule,
            date_naissance:         c.date_naissance ?? '',
            telephone:              c.telephone,
            email:                  c.email,
            adresse:                (c as any).adresse ?? '',
            numero_chauffeur_total: (c as any).numero_chauffeur_total ?? '',
            numero_permis:          c.numero_permis,
            categories_permis:      c.categories_permis,
            date_obtention_permis:  (c as any).date_obtention_permis ?? '',
            date_expiration_permis: c.date_expiration_permis ?? '',
            agence:                 c.agence,
            statut:                 c.statut,
            notes:                  (c as any).notes ?? '',
          });
          this.statutInitial.set(c.statut);
          this.categorieInitiale.set(c.categories_permis ?? '');
          this.accesExistant.set(c.acces_mobile ?? null);
          this.loading.set(false);
        },
        error: () => {
          this.error.set('Impossible de charger les données du chauffeur.');
          this.loading.set(false);
        },
      });
    }
  }

  onSubmit(): void {
    if (this.saving()) return;
    if (this.form.invalid) {
      this.form.markAllAsTouched();
      this.error.set('Complétez les champs obligatoires (marqués *).');
      return;
    }

    this.saving.set(true);
    this.error.set('');
    this.success.set('');

    // Création : champs vides omis. Modification : un champ vidé est envoyé (null pour les
    // dates) pour être effacé côté serveur.
    const raw = this.form.value;
    const DATES = ['date_naissance', 'date_obtention_permis', 'date_expiration_permis'];
    const payload: Record<string, any> = {};
    Object.entries(raw).forEach(([key, val]) => {
      const vide = val === '' || val === null || val === undefined;
      if (!vide) payload[key] = typeof val === 'string' ? val.trim() : val;
      else if (this.isEditMode()) payload[key] = DATES.includes(key) ? null : '';
    });

    const req = this.isEditMode()
      ? this.chauffeurApi.update(this.id()!, payload)
      : this.chauffeurApi.create(payload);

    req.subscribe({
      next: (c) => this.creerAccesSiDemande(c.id).subscribe(acces => this.envoyerDocuments(c.id, acces)),
      error: (err) => {
        this.saving.set(false);
        if (err?.error && typeof err.error === 'object') {
          this.error.set(messageErreurApi(err, 'Enregistrement impossible.'));
        } else if (err?.status === 0) {
          this.error.set('Serveur inaccessible. Vérifiez que le backend est démarré.');
        } else {
          this.error.set('Une erreur est survenue. Veuillez réessayer.');
        }
      },
    });
  }

  cancel(): void {
    if (this.isEditMode()) {
      this.router.navigate(['/chauffeurs', this.id()]);
    } else {
      this.router.navigate(['/chauffeurs']);
    }
  }
}
