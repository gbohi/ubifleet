// UbiFleet — Plein Form Component (Angular 18)
import {
  Component, inject, OnInit, input,
  ChangeDetectionStrategy, signal, computed, effect
} from '@angular/core';
import { Router, RouterLink } from '@angular/router';
import { DatePipe, DecimalPipe } from '@angular/common';
import { AbstractControl, FormBuilder, Validators, ReactiveFormsModule } from '@angular/forms';
import { toSignal } from '@angular/core/rxjs-interop';
import { CarburantApiService } from '../../../core/services/api.service';
import { OptionTournee, OptionVehicule, OptionsSaisieService, tourneesDuVehicule } from '../../../core/services/options-saisie.service';
import { OptionRecherche, SelectRechercheComponent } from '../../../shared/select-recherche/select-recherche.component';
import { FenetreSaisieService, messageErreurApi } from '../../../core/services/fenetre-saisie.service';
import { TypesMouvementService } from '../../../core/services/types-mouvement.service';
import { AuthService } from '../../../core/services/auth.service';
import { LecturePhotos } from '../../../core/models';

/** Code du type de mouvement réservé qui rattache la prise à une tournée. */
const TYPE_TOURNEE = 'tournee';
const ICONES: Record<string, string> = {
  tournee: 'fa-route', course: 'fa-taxi', ramassage: 'fa-people-carry', mission: 'fa-briefcase',
};
import { HistoriqueCorrectionsComponent } from '../../../shared/corrections/historique-corrections.component';
import { SuppressionMotifComponent } from '../../../shared/corrections/suppression-motif.component';

@Component({
  selector: 'ubi-plein-form',
  standalone: true,
  imports: [ReactiveFormsModule, RouterLink, DecimalPipe, DatePipe, HistoriqueCorrectionsComponent, SuppressionMotifComponent, SelectRechercheComponent],
  templateUrl: './plein-form.component.html',
  styleUrls: ['./plein-form.component.scss'],
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class PleinFormComponent implements OnInit {
  id = input<string | undefined>(undefined);

  private fb           = inject(FormBuilder);
  private router       = inject(Router);
  private carburantApi = inject(CarburantApiService);
  private options      = inject(OptionsSaisieService);
  readonly fenetres      = inject(FenetreSaisieService);
  readonly typesMvt      = inject(TypesMouvementService);
  private auth           = inject(AuthService);

  isEditMode = computed(() => !!this.id());
  vehicules  = signal<OptionVehicule[]>([]);
  chauffeurs = signal<OptionRecherche[]>([]);
  private tournees = signal<OptionTournee[]>([]);
  stations   = signal<OptionRecherche[]>([]);
  /** Prix en vigueur à la date de la prise pour le carburant du véhicule. */
  prixReference = signal<{ prix: number | null; date_effet: string | null; type_carburant: string } | null>(null);
  private dernierPrixAuto: number | null = null;
  loading    = signal(false);
  saving     = signal(false);
  error      = signal('');
  success    = signal('');
  /** Prise de carburant sortie de la fenêtre de saisie : consultation seule. */
  verrouille = signal(false);
  /** Pas de droit de modification (ni rôle autorisé, ni auteur dans la fenêtre). */
  lectureSeule = signal(false);
  supprimable  = signal(false);
  /** Date d'origine hors de la fenêtre : toute correction exige un motif. */
  horsFenetre  = signal(false);
  infoHorsDelai = signal<string | null>(null);
  /** Motif de la consommation anormale de la prise (alerte ouverte). */
  anomalie = signal<string | null>(null);

  // ── Tournée effectuée ──
  /** Tournée en cours du véhicule (création) : la prise lui est rattachée. */
  tourneeEnCours = signal<any | null>(null);
  /** Tournée effectuée de la prise modifiée. */
  tourneeDeLaPrise = signal<{ numero: string; statut: string } | null>(null);
  /** « Dernière prise de cette tournée » : clôture à l'enregistrement. */
  cloturer = signal(false);
  commentaireTournee = signal('');
  peutCloturer = computed(() => this.auth.peutAcceder('tournee_cloturer'));
  motifCorrection = signal('');
  private dateCourante = signal<string | null>(null);
  motifRequis = computed(() => this.isEditMode()
    && (this.horsFenetre() || this.fenetres.horsDelai('carburant', this.dateCourante())));
  suppression        = signal(false);
  suppressionEnCours = signal(false);
  suppressionErreur  = signal('');

  // ── Photo tableau de bord ──
  photoFile        = signal<File | null>(null);
  photoPreview     = signal<string | null>(null);   // data URL pour prévisualisation
  photoExistante   = signal<string | null>(null);   // URL de la photo déjà enregistrée
  // Saisie depuis le mobile : photo du ticket, valeurs lues et écarts relevés
  photoTicket      = signal<string | null>(null);
  ecartsPhotos     = signal<{ code: string; message: string }[]>([]);
  lectureTicket    = signal<string | null>(null);
  lectureCompteur  = signal<string | null>(null);
  photoSupprimee   = signal(false);                 // si l'utilisateur veut supprimer la photo

  form = this.fb.group({
    vehicule:           ['', Validators.required],
    chauffeur:          [null as string | null],
    type_mouvement:     [TYPE_TOURNEE, Validators.required],
    tournee:            [null as number | null],
    station:            [null as string | null],
    date_plein:         [new Date().toISOString().split('T')[0],
                         [Validators.required, (c: AbstractControl) => this.fenetres.erreur('carburant', c.value) ? { fenetre: true } : null]],
    heure_plein:        [this.currentTimeStr(), Validators.required],
    volume_litres:      [null as number | null, [Validators.required, Validators.min(0.1)]],
    prix_litre:         [null as number | null],
    bon_carburant:      [''],
    mode_paiement:      ['carte'],
    kilometrage_releve: [null as number | null, Validators.required],
    notes:              [''],
  });

  get f() { return this.form.controls; }

  private vehiculeChoisi = toSignal(this.form.controls.vehicule.valueChanges, { initialValue: '' });
  private typeChoisi = toSignal(this.form.controls.type_mouvement.valueChanges, { initialValue: TYPE_TOURNEE });
  typeTournee = computed(() => this.typeChoisi() === TYPE_TOURNEE);
  typeCourant = computed(() => this.typeChoisi());
  /** Types proposés aux prises (et le type actuel d'une prise modifiée, même désactivé depuis). */
  typesProposes = computed(() => {
    const l = this.typesMvt.pourPrises(), courant = this.typeChoisi();
    const t = this.typesMvt.tous().find(x => x.code === courant);
    return t && !l.includes(t) ? [...l, t] : l;
  });
  /** Type et tournée imposés : tournée en cours, ou prise déjà rattachée à une tournée. */
  rattachee = computed(() => !!this.tourneeEnCours() || !!this.tourneeDeLaPrise());
  /** Case « Dernière prise » : tournée (en cours ou à ouvrir) non clôturée, droit de clôturer. */
  clotureProposee = computed(() => this.typeTournee() && this.peutCloturer() && !this.lectureSeule()
    && (!this.tourneeDeLaPrise() || this.tourneeDeLaPrise()!.statut === 'en_cours'));
  /** Tournées de l'agence du véhicule (l'agence de la prise est celle du véhicule). */
  tourneesProposees = computed(() => tourneesDuVehicule(
    this.tournees(), this.vehicules().find(v => v.value === this.vehiculeChoisi())?.agence));

  /** Prise de carburant enregistrée sans heure (avant qu'elle soit obligatoire) : à compléter. */
  heureManquante = signal(false);

  private currentTimeStr(): string {
    const now = new Date();
    return `${String(now.getHours()).padStart(2,'0')}:${String(now.getMinutes()).padStart(2,'0')}`;
  }

  get montantCalcule(): number {
    const vol  = Number(this.form.value.volume_litres  ?? 0);
    const prix = Number(this.form.value.prix_litre ?? 0);
    return vol > 0 && prix > 0 ? parseFloat((vol * prix).toFixed(2)) : 0;
  }

  constructor() {
    // Bornes reçues du serveur : date et heure du serveur par défaut, puis revalidation
    effect(() => {
      const f = this.fenetres.fenetre('carburant');
      if (!f) return;
      const date = this.form.controls.date_plein;
      const heure = this.form.controls.heure_plein;
      if (!this.isEditMode() && !date.dirty) date.setValue(f.date_max);
      if (!this.isEditMode() && !heure.dirty) heure.setValue(this.fenetres.heureServeur() ?? heure.value);
      date.updateValueAndValidity();
    });
    // Tournée obligatoire pour le type « tournée », vidée pour les autres
    effect(() => {
      const t = this.form.controls.tournee;
      if (this.typeTournee()) t.setValidators(Validators.required);
      else {
        t.clearValidators();
        if (t.value !== null) t.setValue(null, { emitEvent: false });
        this.cloturer.set(false);
      }
      t.updateValueAndValidity({ emitEvent: false });
    }, { allowSignalWrites: true });
  }

  icone(code: string): string { return ICONES[code] ?? 'fa-gas-pump'; }

  /** Véhicule choisi (création) : sa tournée en cours impose le type et la tournée. */
  private chargerTourneeEnCours(vehicule: string | null | undefined): void {
    if (this.isEditMode()) return;
    const type = this.form.controls.type_mouvement, tournee = this.form.controls.tournee;
    const liberer = () => {
      if (this.tourneeEnCours()) tournee.setValue(null);   // tournée imposée par l'autre véhicule
      this.tourneeEnCours.set(null);
      type.enable({ emitEvent: false });
      tournee.enable({ emitEvent: false });
    };
    if (!vehicule) { liberer(); return; }
    this.carburantApi.getTourneeEnCours(vehicule).subscribe({
      next: (r: any) => {
        if (this.form.getRawValue().vehicule !== vehicule) return;   // véhicule changé entre-temps
        const te = r?.tournee;
        if (!te) { liberer(); return; }
        this.tourneeEnCours.set(te);
        type.setValue(TYPE_TOURNEE);
        tournee.setValue(te.tournee_id);
        type.disable({ emitEvent: false });
        tournee.disable({ emitEvent: false });
      },
      error: () => liberer(),
    });
  }

  dateErreur(): string | null {
    return this.fenetres.erreur('carburant', this.form.controls.date_plein.value);
  }

  ngOnInit(): void {
    this.fenetres.charger();
    this.typesMvt.charger();
    this.dateCourante.set(this.form.controls.date_plein.value);
    this.form.controls.date_plein.valueChanges.subscribe(d => this.dateCourante.set(d));
    this.options.tournees().subscribe({ next: l => this.tournees.set(l), error: () => {} });
    this.options.vehicules().subscribe({ next: l => this.vehicules.set(l), error: () => {} });
    this.options.chauffeurs().subscribe({ next: l => this.chauffeurs.set(l), error: () => {} });
    // Stations actives (de l'agence de l'utilisateur et stations communes)
    this.carburantApi.getStations({ page_size: 500 }).subscribe({
      next: (res: any) => this.stations.set((Array.isArray(res) ? res : (res.results ?? [])).map((st: any) => ({
        value: st.id, label: st.nom,
        detail: [st.ville, st.est_partenaire ? 'partenaire' : ''].filter(Boolean).join(' · ') || undefined,
      }))),
      error: () => {},
    });
    // Prix au litre : prix en vigueur à la date du plein, recalculé quand le
    // véhicule ou la date change (sauf si l'utilisateur a saisi un autre prix)
    this.form.controls.date_plein.valueChanges.subscribe(() => this.chargerPrix());
    this.form.controls.vehicule.valueChanges.subscribe(v => {
      this.chargerPrix(v ?? undefined);
      this.chargerTourneeEnCours(v);
    });

    if (this.isEditMode() && this.id()) {
      this.loading.set(true);
      this.carburantApi.getPlein(this.id()!).subscribe({
        next: (p: any) => {
          if (p) {
            this.form.patchValue({
              vehicule:           p.vehicule,
              chauffeur:          p.chauffeur,
              type_mouvement:     p.type_mouvement,
              tournee:            p.tournee ?? null,
              station:            p.station ?? null,
              date_plein:         p.date_plein,
              heure_plein:        p.heure_plein ? p.heure_plein.substring(0, 5) : null,
              volume_litres:      p.volume_litres,
              prix_litre:         p.prix_litre,
              bon_carburant:      p.bon_carburant,
              mode_paiement:      (p as any).mode_paiement ?? 'carte',
              kilometrage_releve: p.kilometrage_releve,
              notes:              p.notes ?? '',
            });
            this.heureManquante.set(!p.heure_plein);
            if (p.tournee_effectuee) {
              // Prise d'une tournée : véhicule, type et tournée ne changent plus
              this.tourneeDeLaPrise.set({ numero: p.tournee_effectuee_numero, statut: p.tournee_effectuee_statut });
              for (const c of ['vehicule', 'type_mouvement', 'tournee'] as const) this.form.controls[c].disable({ emitEvent: false });
            }
            this.anomalie.set(p.statut_validation === 'anomalie' ? p.motif_anomalie || null : null);
            if (p.photo_tableau_bord) {
              this.photoExistante.set(p.photo_tableau_bord);
            }
            this.photoTicket.set(p.photo_bon || null);
            this.ecartsPhotos.set(p.controles_photos ?? []);
            this.resumerLecture(p.lecture_photos);
            this.verrouille.set(!!p.verrouille);
            this.lectureSeule.set(!!p.verrouille || p.modifiable === false);
            this.supprimable.set(!!p.supprimable);
            this.horsFenetre.set(!!p.hors_fenetre);
            if (this.lectureSeule()) this.form.disable();
            if (p.saisie_hors_delai) {
              this.infoHorsDelai.set(`Saisi ou corrigé hors délai${p.hors_delai_par_nom ? ' par ' + p.hors_delai_par_nom : ''}`
                + (p.hors_delai_le ? ` le ${new Date(p.hors_delai_le).toLocaleDateString('fr-FR')}` : '') + '.');
            }
          }
          this.loading.set(false);
        },
        error: () => this.loading.set(false),
      });
    }
  }

  /** `vehiculeId` : valeur venant de l'événement (le contrôle peut ne pas être encore à jour). */
  chargerPrix(vehiculeId?: string): void {
    const vehicule = vehiculeId ?? this.form.value.vehicule;
    const date = this.form.value.date_plein;
    if (!vehicule || !date) { this.prixReference.set(null); return; }
    this.carburantApi.prixEnVigueur({ vehicule, date }).subscribe({
      next: (r: any) => {
        const prix = r.prix !== null ? Number(r.prix) : null;
        this.prixReference.set({ prix, date_effet: r.date_effet, type_carburant: r.type_carburant });
        const actuel = this.form.value.prix_litre;
        // Ne pas écraser un prix saisi à la main
        if (prix !== null && (actuel === null || actuel === undefined || Number(actuel) === this.dernierPrixAuto)) {
          this.form.patchValue({ prix_litre: prix });
          this.dernierPrixAuto = prix;
        }
      },
      error: () => this.prixReference.set(null),
    });
  }

  // ── Gestion photo tableau de bord ──
  onPhotoChange(event: Event): void {
    const input = event.target as HTMLInputElement;
    const file  = input.files?.[0];
    if (!file) return;

    // Vérifier type et taille (max 5 Mo)
    if (!file.type.startsWith('image/')) {
      this.error.set('Le fichier doit être une image (JPG, PNG, WebP...).');
      return;
    }
    if (file.size > 5 * 1024 * 1024) {
      this.error.set('La photo ne doit pas dépasser 5 Mo.');
      return;
    }
    this.error.set('');
    this.photoFile.set(file);
    this.photoSupprimee.set(false);

    // Générer la prévisualisation
    const reader = new FileReader();
    reader.onload = (e) => this.photoPreview.set(e.target?.result as string);
    reader.readAsDataURL(file);
  }

  clearPhoto(): void {
    this.photoFile.set(null);
    this.photoPreview.set(null);
    if (this.photoExistante()) this.photoSupprimee.set(true);
  }

  /** Ce que le téléphone a lu sur les photos, en une ligne */
  private resumerLecture(l: LecturePhotos | undefined): void {
    const nombre = (v: string | number | undefined, d = 2) =>
      v === undefined || v === null || v === '' ? null : Number(v).toLocaleString('fr-FR', { maximumFractionDigits: d });
    const t = l?.ticket;
    if (t) {
      const date = t.date ? t.date.split('-').reverse().join('/') + (t.heure ? ' ' + t.heure : '') : null;
      this.lectureTicket.set([
        t.quantite && `${nombre(t.quantite)} L`,
        t.prix_unitaire && `${nombre(t.prix_unitaire, 0)} F/L`,
        t.total && `total ${nombre(t.total, 0)} F`,
        t.produit, date, t.numero && `ticket n° ${t.numero}`, t.immatriculation, t.station,
      ].filter(Boolean).join(' · ') || null);
    }
    const c = l?.compteur;
    if (c) {
      this.lectureCompteur.set([c.kilometrage && `${nombre(c.kilometrage, 0)} km`, c.plaque && `plaque ${c.plaque}`]
        .filter(Boolean).join(' · ') || null);
    }
  }

  currentPhotoUrl(): string | null {
    if (this.photoPreview()) return this.photoPreview();
    if (!this.photoSupprimee() && this.photoExistante()) return this.photoExistante();
    return null;
  }

  // ── Submit ──
  onSubmit(): void {
    if (this.saving() || this.lectureSeule()) return;
    if (this.form.invalid) {
      this.form.markAllAsTouched();
      this.error.set('Complétez les champs obligatoires (marqués *).');
      return;
    }
    if (this.motifRequis() && !this.motifCorrection().trim()) return;
    this.saving.set(true);
    this.error.set('');
    this.success.set('');

    const raw = this.form.getRawValue();

    // Toujours utiliser FormData pour supporter les fichiers
    const fd = new FormData();

    Object.entries(raw).forEach(([k, v]) => {
      if (v !== '' && v !== null && v !== undefined) fd.append(k, String(v));
    });

    // Calculer montant_fcfa si absent
    const vol  = Number(raw.volume_litres ?? 0);
    const prix = Number(raw.prix_litre    ?? 0);
    fd.append('montant_fcfa', prix > 0 ? (vol * prix).toFixed(2) : '0.00');

    if (this.isEditMode() && this.motifCorrection().trim()) {
      fd.append('motif_correction', this.motifCorrection().trim());
    }
    if (this.cloturer() && this.clotureProposee()) {
      fd.append('cloturer_tournee', 'true');
      if (this.commentaireTournee().trim()) fd.append('commentaire_tournee', this.commentaireTournee().trim());
    }

    // Photo tableau de bord
    if (this.photoFile()) {
      fd.append('photo_tableau_bord', this.photoFile()!);
    } else if (this.photoSupprimee()) {
      fd.append('photo_tableau_bord', '');   // vider le champ
    }

    const req = this.isEditMode()
      ? this.carburantApi.updatePlein(this.id()!, fd)
      : this.carburantApi.createPlein(fd);

    req.subscribe({
      next: (p: any) => {
        this.saving.set(false);
        const anormale = p?.statut_validation === 'anomalie';
        this.anomalie.set(anormale ? p.motif_anomalie || null : null);
        const te = p?.tournee_effectuee_numero
          ? ` Tournée n° ${p.tournee_effectuee_numero}${p.tournee_effectuee_statut === 'cloturee' ? ' clôturée.'
            : this.tourneeEnCours() || this.isEditMode() ? ' (en cours).' : ' ouverte.'}` : '';
        this.success.set((this.isEditMode() ? 'Prise de carburant modifiée.' : 'Prise de carburant enregistrée.')
          + te + (anormale ? ' Consommation anormale : une alerte a été ouverte.' : ''));
        setTimeout(() => this.router.navigate(['/carburant']), anormale ? 4000 : 1200);
      },
      error: (err) => {
        this.saving.set(false);
        this.error.set(messageErreurApi(err, 'Une erreur est survenue.'));
      },
    });
  }

  supprimer(motif: string): void {
    if (!this.id() || this.suppressionEnCours()) return;
    this.suppressionEnCours.set(true);
    this.suppressionErreur.set('');
    this.carburantApi.deletePlein(this.id()!, motif || undefined).subscribe({
      next: () => {
        this.suppressionEnCours.set(false);
        this.suppression.set(false);
        this.router.navigate(['/carburant']);
      },
      error: (err) => {
        this.suppressionEnCours.set(false);
        this.suppressionErreur.set(messageErreurApi(err, 'Suppression impossible.'));
      },
    });
  }

  cancel(): void { this.router.navigate(['/carburant']); }
}
