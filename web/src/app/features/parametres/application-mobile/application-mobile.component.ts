// UbiFleet — Paramètres › Règles & seuils › Application mobile
//
// Mode hors ligne de l'application des chauffeurs : sans réseau, les saisies
// restent sur le téléphone et partent d'elles-mêmes au retour de la connexion.
// Délai d'envoi : au-delà, la fenêtre de saisie s'applique à la date d'envoi.
import {
  Component, ChangeDetectionStrategy, OnInit, computed, inject, input, signal,
} from '@angular/core';
import { ParametrageApiService } from '../../../core/services/api.service';

const CLE_ACTIF = 'mobile_hors_ligne';
const CLE_JOURS = 'mobile_hors_ligne_jours';
const JOURS_DEFAUT = 3;
const JOURS_MAX = 30;

@Component({
  selector: 'ubi-param-application-mobile',
  standalone: true,
  templateUrl: './application-mobile.component.html',
  styleUrls: ['../fenetre-saisie/fenetre-saisie.component.scss', './application-mobile.component.scss'],
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class ApplicationMobileComponent implements OnInit {
  private api = inject(ParametrageApiService);

  ecriture = input(false);
  readonly joursMax = JOURS_MAX;

  actif      = signal(false);
  jours      = signal(JOURS_DEFAUT);
  initial    = signal<{ actif: boolean; jours: number }>({ actif: false, jours: JOURS_DEFAUT });
  chargement = signal(true);
  enregistrement = signal(false);
  notice     = signal<{ type: 'ok' | 'err'; texte: string } | null>(null);

  joursInvalide = computed(() => {
    const j = this.jours();
    return !Number.isInteger(j) || j < 1 || j > JOURS_MAX;
  });
  modifiees = computed(() => {
    const init = this.initial(), items: { cle: string; valeur: string }[] = [];
    if (this.actif() !== init.actif) items.push({ cle: CLE_ACTIF, valeur: this.actif() ? '1' : '0' });
    if (this.jours() !== init.jours) items.push({ cle: CLE_JOURS, valeur: String(this.jours()) });
    return items;
  });

  ngOnInit(): void { this.charger(); }

  charger(): void {
    this.chargement.set(true);
    this.api.getAll().subscribe({
      next: list => {
        const val = (cle: string) => list.find((x: any) => x.cle === cle)?.valeur;
        const actif = Number(val(CLE_ACTIF)) === 1;
        const jours = Number(val(CLE_JOURS)) || JOURS_DEFAUT;
        this.initial.set({ actif, jours });
        this.actif.set(actif);
        this.jours.set(jours);
        this.chargement.set(false);
      },
      error: () => {
        this.chargement.set(false);
        this.notice.set({ type: 'err', texte: 'Impossible de charger les paramètres.' });
      },
    });
  }

  saisirJours(e: Event): void {
    const v = (e.target as HTMLInputElement).valueAsNumber;
    this.jours.set(Number.isNaN(v) ? -1 : v);
  }

  annuler(): void {
    const init = this.initial();
    this.actif.set(init.actif);
    this.jours.set(init.jours);
    this.notice.set(null);
  }

  enregistrer(): void {
    const items = this.modifiees();
    if (!items.length || this.joursInvalide() || this.enregistrement()) return;
    this.enregistrement.set(true);
    this.notice.set(null);
    this.api.bulkUpdate(items).subscribe({
      next: () => {
        this.enregistrement.set(false);
        this.notice.set({ type: 'ok', texte: this.actif()
          ? 'Mode hors ligne activé. Les téléphones le prennent en compte à leur prochaine connexion.'
          : 'Mode hors ligne désactivé. Les saisies déjà en attente sur les téléphones seront tout de même envoyées.' });
        this.charger();
      },
      error: (err: any) => {
        this.enregistrement.set(false);
        this.notice.set({ type: 'err', texte: err?.error?.detail ?? "Erreur lors de l'enregistrement." });
      },
    });
  }
}
