import { Routes } from '@angular/router';
import { ShellComponent } from './layout/shell.component';
import { LoginComponent } from './pages/login.component';
import { authGuard, permissionGuard, setupGuard } from './auth.guard';
import { PAGES } from './data/pages';
import { SetupComponent } from './pages/setup.component';

export const routes: Routes = [
  { path: 'setup', component: SetupComponent, canActivate: [setupGuard] },
  { path: 'login', component: LoginComponent },
  {
    path: '',
    component: ShellComponent,
    canActivate: [authGuard],
    children: [
      { path: '', redirectTo: 'dashboard', pathMatch: 'full' },
      // كل المسارات بتتولد من سجل الصفحات، وكل واحد ورا صلاحيته
      ...PAGES.map((page) => ({
        path: page.path,
        canActivate: [permissionGuard(page.capability)],
        component: page.component,
      })),
    ],
  },
  { path: '**', redirectTo: '' },
];
