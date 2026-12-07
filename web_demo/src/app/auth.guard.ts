import { inject } from '@angular/core';
import { CanActivateFn, Router } from '@angular/router';
import { Capability } from './data/permissions';
import { StoreService } from './data/store.service';

/** مفيش صفحة من غير دخول. */
export const authGuard: CanActivateFn = () => {
  const store = inject(StoreService);
  const router = inject(Router);
  if (store.signedIn()) return true;
  return router.createUrlTree(['/login']);
};

/** الإعداد الأول مرة واحدة: بعد ما السوبر أدمن يتعمل الشاشة دي بتقفل. */
export const setupGuard: CanActivateFn = () => {
  const store = inject(StoreService);
  const router = inject(Router);
  if (store.superAdminExists()) return router.createUrlTree(['/login']);
  return true;
};

/** الصفحة مسموحة بس لو الدور عنده الصلاحية — حتى لو العنوان اتكتب بالإيد. */
export function permissionGuard(capability: Capability): CanActivateFn {
  return () => {
    const store = inject(StoreService);
    const router = inject(Router);
    if (!store.signedIn()) return router.createUrlTree(['/login']);
    if (store.can(capability)) return true;
    return router.createUrlTree([store.homeFor(store.role())]);
  };
}
