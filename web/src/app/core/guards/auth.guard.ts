// UbiFleet — Auth Guard
import { inject } from '@angular/core';
import { CanActivateFn, Router } from '@angular/router';
import { AuthService } from '../services/auth.service';

export const authGuard: CanActivateFn = () => {
  const auth   = inject(AuthService);
  const router = inject(Router);

  if (auth.isLoggedIn()) {
    // Mot de passe provisoire : à remplacer avant tout le reste
    return auth.doitChangerMotDePasse() ? router.createUrlTree(['/premiere-connexion']) : true;
  }
  return router.createUrlTree(['/auth/login']);
};

/** Écran « Choisissez votre mot de passe » : connecté, mot de passe provisoire. */
export const premiereConnexionGuard: CanActivateFn = () => {
  const auth   = inject(AuthService);
  const router = inject(Router);
  if (!auth.isLoggedIn()) return router.createUrlTree(['/auth/login']);
  return auth.doitChangerMotDePasse() ? true : router.createUrlTree(['/dashboard']);
};

export const publicGuard: CanActivateFn = () => {
  const auth   = inject(AuthService);
  const router = inject(Router);

  if (!auth.isLoggedIn()) {
    return true;
  }
  return router.createUrlTree(['/dashboard']);
};
