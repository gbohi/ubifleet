// UbiFleet — Listes des formulaires de saisie (pleins, relevés kilométriques)
//
// Options des listes avec recherche : véhicule (immatriculation), chauffeur
// (matricule et nom), tournée (code et libellé). Le serveur ne renvoie que
// les données de l'agence de l'utilisateur.
import { Injectable, inject } from '@angular/core';
import { Observable, map } from 'rxjs';
import { ChauffeurApiService, ParametrageApiService, VehiculeApiService } from './api.service';
import { OptionRecherche } from '../../shared/select-recherche/select-recherche.component';

export interface OptionVehicule extends OptionRecherche { value: string; agence: string | null; km: number; }
export interface OptionTournee extends OptionRecherche { value: number; agence: string | null; }

const liste = (res: any): any[] => Array.isArray(res) ? res : (res?.results ?? []);

@Injectable({ providedIn: 'root' })
export class OptionsSaisieService {
  private vehiculeApi    = inject(VehiculeApiService);
  private chauffeurApi   = inject(ChauffeurApiService);
  private parametrageApi = inject(ParametrageApiService);

  vehicules(): Observable<OptionVehicule[]> {
    return this.vehiculeApi.getAll({ page_size: 1000, ordering: 'immatriculation' }).pipe(map(res =>
      liste(res).map((v: any) => ({
        value: v.id, label: v.immatriculation, agence: v.agence ?? null, km: v.kilometrage_actuel ?? 0,
      }))));
  }

  /** Chauffeurs actifs (saisie) ; `tous` : aussi les inactifs (filtres de consultation). */
  chauffeurs(tous = false): Observable<OptionRecherche[]> {
    return this.chauffeurApi.getAll({ page_size: 1000, ...(tous ? {} : { statut: 'actif' }) }).pipe(map(res =>
      liste(res).map((c: any) => ({
        value: c.id,
        label: [c.matricule, c.nom_complet || `${c.prenom ?? ''} ${c.nom ?? ''}`.trim()].filter(Boolean).join(' — '),
      }))));
  }

  tournees(): Observable<OptionTournee[]> {
    return this.parametrageApi.getTournees({ actif: true }).pipe(map(l =>
      liste(l).map((t: any) => ({
        value: t.id, label: `${t.code} — ${t.libelle}`, detail: t.agence_nom ?? undefined, agence: t.agence ?? null,
      }))));
  }
}

/** Tournées de l'agence du véhicule (toutes tant que le véhicule n'est pas choisi). */
export function tourneesDuVehicule(tournees: OptionTournee[], agence: string | null | undefined): OptionTournee[] {
  if (!agence) return tournees;
  // Un code de tournée n'a de sens que dans son agence : jamais de tournée d'une autre agence
  return tournees.filter(t => t.agence === agence);
}
