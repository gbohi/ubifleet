// UbiFleet — Login Component (Angular 18)
import { Component, inject, signal, ChangeDetectionStrategy } from '@angular/core';
import { FormBuilder, Validators, ReactiveFormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import { AuthService } from '../../../core/services/auth.service';
import { LogoUbiComponent } from '../../../shared/logo-ubi/logo-ubi.component';

@Component({
  selector: 'ubi-login',
  standalone: true,
  imports: [ReactiveFormsModule, LogoUbiComponent],
  templateUrl: './login.component.html',
  styleUrls: ['./login.component.scss'],
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class LoginComponent {
  private fb     = inject(FormBuilder);
  private auth   = inject(AuthService);
  private router = inject(Router);

  loading      = signal(false);
  errorMsg     = signal('');
  showPassword = signal(false);
  currentYear  = new Date().getFullYear();

  form = this.fb.group({
    // E-mail ou matricule (comptes des chauffeurs)
    email:    ['', Validators.required],
    password: ['', [Validators.required, Validators.minLength(6)]]
  });

  get email()    { return this.form.get('email')!; }
  get password() { return this.form.get('password')!; }

  togglePassword(): void {
    this.showPassword.update(v => !v);
  }

  onSubmit(): void {
    if (this.form.invalid || this.loading()) return;
    this.loading.set(true);
    this.errorMsg.set('');

    this.auth.login(this.form.value as any).subscribe({
      next: () => this.router.navigate([this.auth.doitChangerMotDePasse() ? '/premiere-connexion' : '/dashboard']),
      error: (err) => {
        this.loading.set(false);
        if (err.status === 401) {
          this.errorMsg.set('Identifiant ou mot de passe incorrect.');
        } else if (err.status === 429) {
          const attente = Number(err.headers?.get?.('Retry-After')) || 60;
          this.errorMsg.set(`Trop de tentatives de connexion. Réessayez dans ${attente} secondes.`);
        } else if (err.status === 0) {
          this.errorMsg.set('Impossible de contacter le serveur. Vérifiez votre connexion.');
        } else {
          this.errorMsg.set('Une erreur est survenue. Veuillez réessayer.');
        }
      }
    });
  }
}
