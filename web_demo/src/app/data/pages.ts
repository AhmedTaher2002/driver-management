import { Type } from '@angular/core';
import { UserRole } from './models';
import { Capability, ROLE_PERMISSIONS } from './permissions';
import { ServerDashboardComponent } from '../pages/server-dashboard.component';
import { OwnersComponent } from '../pages/owners.component';
import { VehiclesComponent } from '../pages/vehicles.component';
import { VehicleDetailComponent } from '../pages/vehicle-detail.component';
import { DriversComponent } from '../pages/drivers.component';
import { ServerTripsComponent } from '../pages/server-trips.component';
import { ServerExpensesComponent } from '../pages/server-expenses.component';
import { ServerAccountsComponent } from '../pages/server-accounts.component';
import { ServerStatementComponent } from '../pages/server-statement.component';
import { ServerVehicleIncomeComponent } from '../pages/server-vehicle-income.component';
import { ServerReportsComponent } from '../pages/server-reports.component';
import { TrackingComponent } from '../pages/tracking.component';
import { SyncComponent } from '../pages/sync.component';
import { SettingsComponent } from '../pages/settings.component';
import { DriverDashboardComponent } from '../pages/driver-dashboard.component';
import { DriverTripsComponent } from '../pages/driver-trips.component';
import { DriverTripDetailComponent } from '../pages/driver-trip-detail.component';
import { DriverEntryComponent } from '../pages/driver-entry.component';
import { DriverTollCardsComponent } from '../pages/driver-toll-cards.component';
import { DriverExpensesComponent } from '../pages/driver-expenses.component';
import { DriverSyncComponent } from '../pages/driver-sync.component';
import { DriverMoreComponent } from '../pages/driver-more.component';

export interface PageDef {
  path: string;
  label: string;
  labelByRole?: Partial<Record<UserRole, string>>;
  icon: string;
  capability: Capability;
  /** صلاحيات بديلة: الصفحة تظهر لو الدور عنده أي واحدة منها. */
  capabilities?: Capability[];
  component: Type<unknown>;
  inNav: boolean;
}

/** سجل الصفحات: القايمة والمسارات والصلاحيات من مكان واحد. */
export const PAGES: PageDef[] = [
  { path: 'dashboard', label: 'لوحة التحكم', icon: 'fa-solid fa-chart-pie', capability: 'vehicles.view', capabilities: ['admin.view', 'vehicles.view'], component: ServerDashboardComponent, inNav: true },
  { path: 'owners', label: 'الملاك', icon: 'fa-solid fa-building-user', capability: 'owners.manage', component: OwnersComponent, inNav: true },
  { path: 'vehicles', label: 'العربيات', labelByRole: { owner: 'عربياتي' }, icon: 'fa-solid fa-truck', capability: 'vehicles.view', component: VehiclesComponent, inNav: true },
  { path: 'vehicles/:id', label: 'تفاصيل العربية', icon: 'fa-solid fa-circle-info', capability: 'vehicles.details', component: VehicleDetailComponent, inNav: false },
  { path: 'drivers', label: 'السواقين', labelByRole: { owner: 'سواقيني' }, icon: 'fa-solid fa-users', capability: 'drivers.view', component: DriversComponent, inNav: true },
  { path: 'trips', label: 'الرحلات', icon: 'fa-solid fa-route', capability: 'trips.view', component: ServerTripsComponent, inNav: true },
  { path: 'expenses', label: 'المصاريف', icon: 'fa-solid fa-receipt', capability: 'expenses.view', component: ServerExpensesComponent, inNav: true },
  { path: 'accounts', label: 'الحسابات', icon: 'fa-solid fa-wallet', capability: 'accounts.view', component: ServerAccountsComponent, inNav: true },
  { path: 'driver-statement', label: 'كشف حساب السواق', icon: 'fa-solid fa-file-invoice-dollar', capability: 'accounts.view', component: ServerStatementComponent, inNav: true },
  { path: 'vehicle-income', label: 'صافي دخل العربية', icon: 'fa-solid fa-coins', capability: 'accounts.view', component: ServerVehicleIncomeComponent, inNav: true },
  { path: 'reports', label: 'التقارير', icon: 'fa-solid fa-chart-column', capability: 'reports.view', component: ServerReportsComponent, inNav: true },
  { path: 'tracking', label: 'أجهزة التتبع', icon: 'fa-solid fa-satellite-dish', capability: 'tracking.view', component: TrackingComponent, inNav: true },
  { path: 'sync', label: 'مركز المزامنة', icon: 'fa-solid fa-arrows-rotate', capability: 'sync.view', component: SyncComponent, inNav: true },
  { path: 'settings', label: 'الإعدادات', icon: 'fa-solid fa-gear', capability: 'settings.view', component: SettingsComponent, inNav: true },
  // شاشات السواق
  { path: 'driver', label: 'لوحتي', icon: 'fa-solid fa-gauge-high', capability: 'driver.home', component: DriverDashboardComponent, inNav: true },
  { path: 'driver/trips', label: 'رحلاتي', icon: 'fa-solid fa-route', capability: 'driver.trips', component: DriverTripsComponent, inNav: true },
  { path: 'driver/trips/:id', label: 'تفاصيل الرحلة', icon: 'fa-solid fa-circle-info', capability: 'driver.trips', component: DriverTripDetailComponent, inNav: false },
  { path: 'driver/entry', label: 'تسجيل', icon: 'fa-solid fa-circle-plus', capability: 'driver.entry', component: DriverEntryComponent, inNav: true },
  { path: 'driver/toll-cards', label: 'كروت الطريق', icon: 'fa-solid fa-road', capability: 'driver.cards', component: DriverTollCardsComponent, inNav: true },
  { path: 'driver/expenses', label: 'مصاريفي', icon: 'fa-solid fa-receipt', capability: 'driver.expenses', component: DriverExpensesComponent, inNav: true },
  { path: 'driver/sync', label: 'المزامنة', icon: 'fa-solid fa-arrows-rotate', capability: 'driver.sync', component: DriverSyncComponent, inNav: true },
  { path: 'driver/more', label: 'إعداداتي', icon: 'fa-solid fa-gear', capability: 'driver.settings', component: DriverMoreComponent, inNav: true },
];

export function pagesFor(role: UserRole): PageDef[] {
  const allowed = ROLE_PERMISSIONS[role];
  return PAGES.filter((page) => (page.capabilities ?? [page.capability]).some((cap) => allowed.includes(cap)));
}

export function navFor(role: UserRole): PageDef[] {
  return pagesFor(role).filter((page) => page.inNav);
}

export function pageLabel(page: PageDef, role: UserRole): string {
  return page.labelByRole?.[role] ?? page.label;
}
