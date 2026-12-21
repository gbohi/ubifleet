// UbiFleet — Première connexion : le mot de passe provisoire (donné avec
// l'accès créé depuis la fiche chauffeur) est remplacé avant toute autre action.
import { ChangeDetectionStrategy, Component, inject, signal } from '@angular/core';
import { FormBuilder, ReactiveFormsModule, Validators } from '@angular/forms';
import { Router } from '@angular/router';
import { AuthService } from '../../../core/services/auth.service';
import { UserApiService } from '../../../core/services/api.service';
import { messageErreurApi } from '../../../core/services/fenetre-saisie.service';
import { LogoUbiComponent } from '../../../shared/logo-ubi/logo-ubi.component';

@Component({
  selector: 'ubi-premiere-connexion',
  standalone: true,
  imports: [ReactiveFormsModule, LogoUbiComponent],
  changeDetection: ChangeDetectionStrategy.OnPush,
  template: `
    <div class="pc-page">
      <form class="pc-carte" [formGroup]="form" (ngSubmit)="valider()" novalidate>
        <div class="pc-logo"><ubi-logo [taille]="56" /></div>
        <h1>Choisissez votre mot de passe</h1>
        <p class="pc-intro">
          Bonjour {{ prenom }}, vous vous êtes connecté avec un mot de passe provisoire.
          Choisissez maintenant le vôtre : vous l'utiliserez sur le web et dans l'application mobile.
        </p>

        @if (erreur()) { <div class="pc-erreur"><i class="fas fa-exclamation-circle"></i> {{ erreur() }}</div> }

        <div class="form-group">
          <label class="form-label" for="pc-nouveau">Nouveau mot de passe</label>
          <div class="pc-champ">
            <input id="pc-nouveau" class="form-control" [type]="voir() ? 'text' : 'password'"
                   formControlName="nouveau" autocomplete="new-password" />
            <button type="button" class="pc-oeil" (click)="voir.set(!voir())"
                    [attr.aria-label]="voir() ? 'Masquer les mots de passe' : 'Afficher les mots de passe'">
              <i class="fas" [class.fa-eye]="!voir()" [class.fa-eye-slash]="voir()"></i>
            </button>
          </div>
          <small class="pc-aide">8 caractères au moins ; évitez votre nom, votre matricule ou un mot trop courant.</small>
        </div>

        <div class="form-group">
          <label class="form-label" for="pc-confirmation">Confirmez le mot de passe</label>
          <input id="pc-confirmation" class="form-control" [type]="voir() ? 'text' : 'password'"
                 formControlName="confirmation" autocomplete="new-password" />
        </div>

        <button type="submit" class="btn btn-primary pc-valider" [disabled]="envoi()">
          @if (envoi()) { <i class="fas fa-circle-notch fa-spin"></i> Enregistrement… }
          @else { <i class="fas fa-check"></i> Enregistrer et continuer }
        </button>
        <button type="button" class="pc-deconnexion" (click)="auth.logout()">Se déconnecter</button>
      </form>
    </div>
  `,
  styles: [`
    .pc-page {
      min-height: 100vh; display: flex; align-items: center; justify-content: center; padding: 24px;
      background: radial-gradient(circle at 30% 20%, #12345a 0, var(--navy) 55%);
    }
    .pc-carte {
      width: 420px; max-width: 100%; background: var(--white); border-radius: var(--radius-xl);
      padding: 32px; box-shadow: var(--shadow-xl); display: flex; flex-direction: column;
    }
    .pc-logo { display: flex; justify-content: center; margin-bottom: 16px; }
    h1 { font-family: var(--font-display); color: var(--navy); font-size: 22px; text-align: center; margin: 0 0 8px; }
    .pc-intro { font-size: 13.5px; color: var(--gray-600); line-height: 1.5; text-align: center; margin: 0 0 20px; }
    .pc-champ { position: relative; .form-control { padding-right: 42px; } }
    .pc-oeil { position: absolute; right: 6px; top: 50%; transform: translateY(-50%); border: none;
      background: none; color: var(--gray-400); width: 32px; height: 32px; cursor: pointer; }
    .pc-aide { display: block; font-size: 11.5px; color: var(--gray-400); margin-top: 6px; }
    .pc-erreur { display: flex; gap: 8px; align-items: flex-start; background: var(--danger-light); color: var(--danger);
      border-radius: var(--radius-md); padding: 10px 12px; font-size: 13px; margin-bottom: 6px; }
    .pc-valider { justify-content: center; margin-top: 8px; height: 44px; font-size: 14px; }
    .pc-deconnexion { border: none; background: none; color: var(--gray-500); font-size: 13px; margin-top: 12px;
      cursor: pointer; text-decoration: underline; align-self: center; }
  `],
})
export class PremiereConnexionComponent {
  auth = inject(AuthService);
  private userApi = inject(UserApiService);
  private router = inject(Router);
  private fb = inject(FormBuilder);

  prenom = this.auth.currentUser()?.first_name ?? '';
  voir = signal(false);
  envoi = signal(false);
  erreur = signal('');

  form = this.fb.group({
    nouveau: ['', [Validators.required, Validators.minLength(8)]],
    confirmation: ['', Validators.required],
  });

  valider(): void {
    if (this.envoi()) return;
    const { nouveau, confirmation } = this.form.getRawValue();
    if (!nouveau || nouveau.length < 8) { this.erreur.set('Le mot de passe doit faire au moins 8 caractères.'); return; }
    if (nouveau !== confirmation) { this.erreur.set('Les deux mots de passe ne sont pas identiques.'); return; }
    this.envoi.set(true); this.erreur.set('');
    this.userApi.changePassword({ old_password: '', new_password: nouveau }).subscribe({
      next: () => {
        this.auth.motDePasseChoisi();
        this.router.navigate(['/dashboard']);
      },
      error: err => { this.envoi.set(false); this.erreur.set(messageErreurApi(err, 'Enregistrement impossible.')); },
    });
  }
}
