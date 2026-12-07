import { UserRole } from './models';

/** الصلاحيات: كل صفحة وكل شاشة ليها صلاحية، والأدوار بتتعرّف بمجموعة صلاحيات. */
export type Capability =
  | 'owners.manage'
  | 'vehicles.view'
  | 'vehicles.details'
  | 'drivers.view'
  | 'drivers.manage'
  | 'trips.view'
  | 'trips.review'
  | 'expenses.view'
  | 'expenses.review'
  | 'accounts.view'
  | 'accounts.manage'
  | 'reports.view'
  | 'tracking.view'
  | 'sync.view'
  | 'settings.view'
  | 'driver.home'
  | 'driver.trips'
  | 'driver.entry'
  | 'driver.cards'
  | 'driver.expenses'
  | 'driver.sync'
  | 'driver.settings';

/** مجموعة صلاحيات كل دور — دي المصدر الوحيد للقوايم والمسارات. */
export const ROLE_PERMISSIONS: Record<UserRole, Capability[]> = {
  super: [
    'owners.manage',
    'vehicles.view',
    'vehicles.details',
    'drivers.view',
    'trips.view',
    'trips.review',
    'expenses.view',
    'expenses.review',
    'accounts.view',
    'accounts.manage',
    'reports.view',
    'tracking.view',
    'sync.view',
    'settings.view',
  ],
  owner: [
    'vehicles.view',
    'vehicles.details',
    'drivers.view',
    'drivers.manage',
    'trips.view',
    'trips.review',
    'expenses.view',
    'expenses.review',
    'accounts.view',
    'accounts.manage',
    'reports.view',
    'tracking.view',
    'sync.view',
    'settings.view',
  ],
  driver: ['driver.home', 'driver.trips', 'driver.entry', 'driver.cards', 'driver.expenses', 'driver.sync', 'driver.settings'],
};

export function roleCan(role: UserRole, capability: Capability): boolean {
  return ROLE_PERMISSIONS[role].includes(capability);
}
