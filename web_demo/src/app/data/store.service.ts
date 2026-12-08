import { computed, Injectable, signal } from '@angular/core';
import { Capability, ROLE_PERMISSIONS } from './permissions';
import {
  DEMO_DEVICES, DEMO_DRIVERS, DEMO_EXPENSES, DEMO_FUEL, DEMO_LEDGER, DEMO_MAINTENANCE,
  DEMO_OUTBOX, DEMO_OWNERS, DEMO_SESSION, DEMO_TOLL_CARDS, DEMO_TOLLS, DEMO_TRIPS, DEMO_VEHICLES,
} from './demo-data';
import {
  Balance, Driver, EntryPhoto, Expense, FuelEntry, LedgerEntry, LedgerType, MaintenanceEntry, OutboxItem,
  Owner, ReviewStatus, TollCard, TollEntry, TrackingDevice, Trip, TripStatus, UserRole, Vehicle,
} from './models';

export const DEMO_PASSWORD = '1234';

/** حساب السوبر أدمن اللي بيتعمل في أول تشغيل. */
export interface SuperAdminAccount {
  name: string;
  identifier: string;
  password: string;
  createdAt: string;
}

const SUPER_ADMIN_KEY = 'fleet-super-admin';

export interface VehicleSummary {
  vehicle: Vehicle | null;
  driver: Driver | null;
  owner: Owner | null;
  device: TrackingDevice | null;
  trips: Trip[];
  fuel: FuelEntry[];
  maintenance: MaintenanceEntry[];
  expenses: Expense[];
  revenue: number;
  commission: number;
  distanceKm: number;
  fuelTotal: number;
  maintenanceTotal: number;
  expensesTotal: number;
  pendingTrips: number;
}

@Injectable({ providedIn: 'root' })
export class StoreService {
  // البيانات الكاملة لكل الملاك. مفيش شاشة بتعرضها كلها غير للسوبر أدمن.
  readonly owners = signal<Owner[]>(DEMO_OWNERS);
  readonly drivers = signal<Driver[]>(DEMO_DRIVERS);
  readonly vehicles = signal<Vehicle[]>(DEMO_VEHICLES);
  readonly trips = signal<Trip[]>(DEMO_TRIPS);
  readonly expenses = signal<Expense[]>(DEMO_EXPENSES);
  readonly ledger = signal<LedgerEntry[]>(DEMO_LEDGER);
  readonly devices = signal<TrackingDevice[]>(DEMO_DEVICES);
  readonly outboxPending = signal(3);
  readonly pairedDevices = signal([
    { name: 'جهاز المدير (iPhone)', role: 'مدير', pairedAt: '2026-11-28', lastSync: 'قبل 12 دقيقة' },
  ]);

  // ------------------------------------------------------- الدور ونطاق الحساب
  /** مين اللي فاتح النسخة دلوقتي. */
  readonly role = signal<UserRole>('super');
  /** السوبر أدمن: بيتعمل مرة واحدة في أول تشغيل وبعدها الإعداد بيختفي. */
  readonly superAdmin = signal<SuperAdminAccount | null>(readSuperAdmin());
  readonly superAdminExists = computed(() => this.superAdmin() !== null);
  /** داخل ولا لأ — الصفحات كلها ورا تسجيل الدخول. */
  readonly signedIn = signal(false);
  /** الدخول ده اتحقق منه على السيرفر الحقيقي، مش على بيانات العرض. */
  readonly serverAuthed = signal(false);
  /** السواق اللي داخل دلوقتي (لما الدور سواق). */
  readonly sessionDriverId = signal(DEMO_SESSION.driverId);

  readonly session = computed(() => {
    const driverId = this.sessionDriverId();
    const vehicle = this.vehicles().find((item) => item.driverId === driverId) ?? null;
    return { driverId, vehicleId: vehicle?.id ?? DEMO_SESSION.vehicleId };
  });
  /** المالك اللي الحساب واقف عليه لما الدور مالك. */
  readonly currentOwnerId = signal<string | null>('own-1');

  /** صلاحيات الدور الحالي — هي اللي بتبني القايمة وبتحمي المسارات. */
  readonly permissions = computed(() => ROLE_PERMISSIONS[this.role()]);

  can(capability: Capability): boolean {
    return this.permissions().includes(capability);
  }

  /** نطاق البيانات: null معناها السوبر أدمن بيشوف الكل. */
  readonly scopeOwnerId = computed<string | null>(() => {
    const role = this.role();
    if (role === 'super') return null;
    if (role === 'owner') return this.currentOwnerId();
    return this.drivers().find((driver) => driver.id === this.session().driverId)?.ownerId ?? null;
  });

  readonly scopeOwner = computed(() => this.owners().find((owner) => owner.id === this.scopeOwnerId()) ?? null);

  readonly scopeLabel = computed(() => {
    const role = this.role();
    if (role === 'super') return 'سوبر أدمن — كل الحسابات';
    if (role === 'owner') return `أدمن (صاحب العربية) — ${this.scopeOwner()?.company ?? 'حساب غير معروف'}`;
    return `السواق — ${this.driverName(this.session().driverId)}`;
  });

  constructor() {
    // الريفريش مابيطلعكش من الحساب: الدور اللي دخلت بيه بيتفضل محفوظ.
    const savedRole = localStorage.getItem('fleet-role');
    const savedOwner = localStorage.getItem('fleet-owner');
    if (savedRole === 'super' || savedRole === 'owner' || savedRole === 'driver') {
      this.role.set(savedRole);
    }
    if (savedOwner) this.currentOwnerId.set(savedOwner);
    this.signedIn.set(localStorage.getItem('fleet-signedin') === '1');
  }

  /** إنشاء حساب السوبر أدمن — أول تشغيل بس. */
  createSuperAdmin(input: { name: string; identifier: string; password: string }): void {
    if (this.superAdminExists()) return;
    const account: SuperAdminAccount = {
      name: input.name.trim(),
      identifier: input.identifier.trim().toLowerCase(),
      password: input.password,
      createdAt: this.today(),
    };
    localStorage.setItem(SUPER_ADMIN_KEY, JSON.stringify(account));
    this.superAdmin.set(account);
    this.setRole('super', null);
    this.signedIn.set(true);
    localStorage.setItem('fleet-signedin', '1');
  }

  /**
   * دخول اتحقق منه على السيرفر: الصلاحيات بتفتح، بس الصفحات نفسها لسه بيانات
   * عرض محلية، وده مكتوب في الواجهة عشان ماحدش يفتكره بيانات حقيقية.
   */
  enterFromServer(role: UserRole): void {
    this.serverAuthed.set(true);
    this.setRole(role, null);
    this.signedIn.set(true);
    localStorage.setItem('fleet-signedin', '1');
  }

  /** دور السيرفر (super_admin/owner_admin/driver) بالاسم اللي الواجهة بتفهمه. */
  roleFromServer(role: string): UserRole {
    if (role === 'owner_admin') return 'owner';
    if (role === 'driver') return 'driver';
    return 'super';
  }

  /** الدخول بقى من صفحة واحدة: النظام بيعرف الدور من الحساب نفسه. */
  login(identifier: string, password: string): { ok: boolean; message?: string } {
    const id = normalize(identifier);
    if (!id) return { ok: false, message: 'اكتب اسم المستخدم أو الإيميل' };
    if (password !== DEMO_PASSWORD) return { ok: false, message: 'كلمة المرور غلط' };

    const superAdmin = this.superAdmin();
    if (superAdmin) {
      if (
        (normalize(superAdmin.identifier) === id ||
          normalize(superAdmin.name) === id) &&
        password === superAdmin.password
      ) {
        this.setRole('super', null);
        this.signedIn.set(true);
        localStorage.setItem('fleet-signedin', '1');
        return { ok: true };
      }
    } else if (id === 'admin@fleet.eg' || id === '01000000000') {
      return { ok: false, message: 'لسه مفيش سوبر أدمن — اعمل الإعداد الأول' };
    }

    const owner = this.owners().find((item) => normalize(item.email) === id || normalize(item.phone) === id);
    if (owner) {
      if (!owner.active) return { ok: false, message: 'حساب المالك ده موقوف' };
      this.setRole('owner', owner.id);
      this.signedIn.set(true);
      localStorage.setItem('fleet-signedin', '1');
      return { ok: true };
    }

    const driver = this.drivers().find((item) => normalize(item.phone) === id);
    if (driver) {
      if (!driver.active) return { ok: false, message: 'حساب السواق ده موقوف' };
      this.setRole('driver', driver.ownerId);
      this.sessionDriverId.set(driver.id);
      this.signedIn.set(true);
      localStorage.setItem('fleet-signedin', '1');
      return { ok: true };
    }

    return { ok: false, message: 'مفيش حساب بالبيانات دي' };
  }

  logout(): void {
    this.signedIn.set(false);
    localStorage.removeItem('fleet-signedin');
    localStorage.removeItem('fleet-role');
    localStorage.removeItem('fleet-owner');
    this.role.set('super');
    this.currentOwnerId.set('own-1');
    this.sessionDriverId.set(DEMO_SESSION.driverId);
  }

  /** الصفحة الرئيسية لكل دور — أي دور تاني بيتحول عليها. */
  homeFor(role: UserRole): string {
    return role === 'driver' ? '/driver' : '/dashboard';
  }

  setRole(role: UserRole, ownerId?: string | null): void {
    this.role.set(role);
    if (ownerId !== undefined) this.currentOwnerId.set(ownerId);
    localStorage.setItem('fleet-role', role);
    const owner = this.currentOwnerId();
    if (owner) localStorage.setItem('fleet-owner', owner);
  }

  // ------------------------------------------------------ البيانات بعد العزل
  readonly visibleDrivers = computed(() => {
    const scope = this.scopeOwnerId();
    return scope ? this.drivers().filter((driver) => driver.ownerId === scope) : this.drivers();
  });

  readonly visibleVehicles = computed(() => {
    const scope = this.scopeOwnerId();
    return scope ? this.vehicles().filter((vehicle) => vehicle.ownerId === scope) : this.vehicles();
  });

  readonly visibleOwners = computed(() => (this.role() === 'super' ? this.owners() : []));

  private readonly visibleDriverIds = computed(() => new Set(this.visibleDrivers().map((driver) => driver.id)));
  private readonly visibleVehicleIds = computed(() => new Set(this.visibleVehicles().map((vehicle) => vehicle.id)));

  readonly visibleTrips = computed(() => {
    const ids = this.visibleVehicleIds();
    return this.trips().filter((trip) => ids.has(trip.vehicleId));
  });

  readonly visibleExpenses = computed(() => {
    const ids = this.visibleDriverIds();
    return this.expenses().filter((expense) => ids.has(expense.driverId));
  });

  readonly visibleLedger = computed(() => {
    const ids = this.visibleDriverIds();
    return this.ledger().filter((entry) => ids.has(entry.driverId));
  });

  readonly visibleDevices = computed(() => {
    const ids = this.visibleVehicleIds();
    return this.devices().filter((device) => (device.vehicleId ? ids.has(device.vehicleId) : this.scopeOwnerId() === null));
  });

  readonly balances = computed<Record<string, Balance>>(() => {
    const result: Record<string, Balance> = {};
    for (const driver of this.visibleDrivers()) {
      result[driver.id] = { confirmed: 0, pending: 0 };
    }
    for (const entry of this.visibleLedger()) {
      const bucket = result[entry.driverId];
      if (!bucket) continue;
      if (entry.status === 'approved') bucket.confirmed += entry.amount;
      else if (entry.status === 'pending') bucket.pending += entry.amount;
    }
    return result;
  });

  readonly stats = computed(() => {
    const trips = this.visibleTrips();
    const approved = trips.filter((trip) => trip.status === 'approved');
    const revenue = approved.reduce((sum, trip) => sum + trip.price, 0);
    const commissions = approved.reduce((sum, trip) => sum + trip.commission, 0);
    const approvedExpenses = this.visibleExpenses().filter((expense) => expense.status === 'approved');
    const expenses = approvedExpenses.reduce((sum, expense) => sum + expense.amount, 0);
    const distanceKm = approved.reduce((sum, trip) => sum + trip.distanceKm, 0);
    const devices = this.visibleDevices();
    return {
      owners: this.visibleOwners().length,
      vehicles: this.visibleVehicles().filter((vehicle) => vehicle.active).length,
      drivers: this.visibleDrivers().filter((driver) => driver.active).length,
      pendingTrips: trips.filter((trip) => trip.status === 'pending').length,
      pendingExpenses: this.visibleExpenses().filter((expense) => expense.status === 'pending').length,
      revenue,
      commissions,
      expenses,
      distanceKm,
      onlineDevices: devices.filter((device) => device.online).length,
      devices: devices.length,
    };
  });

  driverName(id: string | null): string {
    if (!id) return 'بدون سواق';
    return this.drivers().find((driver) => driver.id === id)?.name ?? 'غير معروف';
  }

  vehicleLabel(id: string): string {
    const vehicle = this.vehicles().find((item) => item.id === id);
    return vehicle ? `${vehicle.name} - ${vehicle.plate}` : 'غير معروف';
  }

  tripLabel(id: string | null): string {
    if (!id) return '-';
    return this.trips().find((trip) => trip.id === id)?.number ?? '-';
  }

  fmt(value: number): string {
    const formatted = Math.abs(value).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    return `${value < 0 ? '-' : ''}${formatted} ج.م`;
  }

  statusLabel(status: TripStatus | ReviewStatus): string {
    if (status === 'approved') return 'معتمد';
    if (status === 'rejected') return 'مرفوض';
    return 'مستني مراجعة';
  }

  statusClass(status: TripStatus | ReviewStatus): string {
    if (status === 'approved') return 'chip ok';
    if (status === 'rejected') return 'chip bad';
    return 'chip warn';
  }

  /** إحصائيات مالك واحد — بتتعرض للسوبر أدمن في صفحة الملاك. */
  ownerStats(ownerId: string): { vehicles: number; drivers: number; trips: number; revenue: number; pending: number } {
    const vehicles = this.vehicles().filter((vehicle) => vehicle.ownerId === ownerId);
    const drivers = this.drivers().filter((driver) => driver.ownerId === ownerId);
    const ids = new Set(vehicles.map((vehicle) => vehicle.id));
    const trips = this.trips().filter((trip) => ids.has(trip.vehicleId));
    const approved = trips.filter((trip) => trip.status === 'approved');
    return {
      vehicles: vehicles.length,
      drivers: drivers.length,
      trips: trips.length,
      revenue: approved.reduce((sum, trip) => sum + trip.price, 0),
      pending: trips.filter((trip) => trip.status === 'pending').length,
    };
  }

  /** ملف العربية الكامل: السواق، الرحلات، التموين، الصيانة، المصاريف، الجهاز، والأرقام. */
  vehicleSummary(vehicleId: string): VehicleSummary {
    const vehicle = this.vehicles().find((item) => item.id === vehicleId) ?? null;
    const driver = vehicle?.driverId ? this.drivers().find((item) => item.id === vehicle.driverId) ?? null : null;
    const owner = vehicle ? this.owners().find((item) => item.id === vehicle.ownerId) ?? null : null;
    const trips = this.trips().filter((trip) => trip.vehicleId === vehicleId);
    const approved = trips.filter((trip) => trip.status === 'approved');
    const fuel = this.fuel().filter((row) => row.vehicleId === vehicleId);
    const maintenance = this.maintenance().filter((row) => row.vehicleId === vehicleId);
    const related = new Set<string>();
    for (const trip of trips) if (trip.driverId) related.add(trip.driverId);
    if (vehicle?.driverId) related.add(vehicle.driverId);
    for (const row of fuel) related.add(row.driverId);
    for (const row of maintenance) related.add(row.driverId);
    const expenses = this.expenses().filter((expense) => related.has(expense.driverId));
    return {
      vehicle,
      driver,
      owner,
      device: this.devices().find((device) => device.vehicleId === vehicleId) ?? null,
      trips,
      fuel,
      maintenance,
      expenses,
      revenue: approved.reduce((sum, trip) => sum + trip.price, 0),
      commission: approved.reduce((sum, trip) => sum + trip.commission, 0),
      distanceKm: approved.reduce((sum, trip) => sum + trip.distanceKm, 0),
      fuelTotal: fuel.reduce((sum, row) => sum + row.total, 0),
      maintenanceTotal: maintenance.reduce((sum, row) => sum + row.cost, 0),
      expensesTotal: expenses.filter((row) => row.status === 'approved').reduce((sum, row) => sum + row.amount, 0),
      pendingTrips: trips.filter((trip) => trip.status === 'pending').length,
    };
  }

  inScope(vehicleId: string): boolean {
    return this.visibleVehicleIds().has(vehicleId);
  }

  // ---------------------------------------------------------------- mutations
  addOwner(input: { company: string; name: string; phone: string; email: string; city: string }): Owner {
    const next = this.owners().length + 1;
    const owner: Owner = {
      id: `own-${next}`,
      company: input.company.trim() || 'بدون اسم',
      name: input.name.trim() || 'بدون اسم',
      phone: input.phone.trim(),
      email: input.email.trim(),
      city: input.city.trim() || 'القاهرة',
      active: true,
      createdAt: this.today(),
    };
    this.owners.update((rows) => [...rows, owner]);
    return owner;
  }

  toggleOwner(id: string): void {
    this.owners.update((rows) => rows.map((owner) => (owner.id === id ? { ...owner, active: !owner.active } : owner)));
  }

  approveTrip(id: string): void {
    this.trips.update((trips) => trips.map((trip) => (trip.id === id ? { ...trip, status: 'approved' as TripStatus } : trip)));
  }

  rejectTrip(id: string): void {
    this.trips.update((trips) => trips.map((trip) => (trip.id === id ? { ...trip, status: 'rejected' as TripStatus } : trip)));
  }

  addTrip(input: { vehicleId: string; driverId: string | null; price: number; from: string; to: string }): void {
    const commission = Math.round(input.price * 10) / 100;
    const next = this.trips().length + 1;
    const trip: Trip = {
      id: `trp-${next + 10}`,
      number: `TRP-20261205-${String(next).padStart(4, '0')}`,
      vehicleId: input.vehicleId,
      driverId: input.driverId,
      date: this.stamp(),
      distanceKm: 0,
      price: input.price,
      commission,
      status: 'pending',
      source: 'manual',
      from: input.from || 'القاهرة',
      to: input.to || 'الإسكندرية',
    };
    this.trips.update((trips) => [trip, ...trips]);
  }

  /** السواق بيتضاف على حساب المالك اللي فاتح دلوقتي — السوبر أدمن بيضيف ملاك بس. */
  addDriver(input: { name: string; phone: string; licence: string; ownerId?: string }): void {
    const ownerId = input.ownerId ?? this.currentOwnerId();
    if (!ownerId) return;
    const next = this.drivers().length + 1;
    const driver: Driver = {
      id: `drv-${next + 10}`,
      ownerId,
      name: input.name,
      phone: input.phone,
      licence: input.licence,
      active: true,
    };
    this.drivers.update((drivers) => [...drivers, driver]);
  }

  toggleDriver(id: string): void {
    this.drivers.update((drivers) => drivers.map((driver) => (driver.id === id ? { ...driver, active: !driver.active } : driver)));
  }

  assignDriver(vehicleId: string, driverId: string | null): void {
    this.vehicles.update((vehicles) => vehicles.map((vehicle) => (vehicle.id === vehicleId ? { ...vehicle, driverId } : vehicle)));
  }

  reviewExpense(id: string, approve: boolean): void {
    this.expenses.update((expenses) =>
      expenses.map((expense) => (expense.id === id ? { ...expense, status: approve ? ('approved' as ReviewStatus) : ('rejected' as ReviewStatus) } : expense)),
    );
  }

  addExpense(input: { driverId: string; category: string; amount: number; note: string; photo?: EntryPhoto | null }): void {
    const next = this.expenses().length + 1;
    const expense: Expense = {
      id: `exp-${next + 10}`,
      driverId: input.driverId,
      tripId: null,
      category: input.category,
      amount: input.amount,
      date: this.stamp(),
      status: 'pending',
      note: input.note,
      photo: input.photo ?? null,
    };
    this.expenses.update((expenses) => [expense, ...expenses]);
  }

  addLedgerEntry(input: { driverId: string; type: LedgerType; amount: number; note: string }): void {
    const next = this.ledger().length + 1;
    const signed = input.type === 'commission' || input.type === 'bonus' ? Math.abs(input.amount) : -Math.abs(input.amount);
    const entry: LedgerEntry = {
      id: `fin-${next + 10}`,
      driverId: input.driverId,
      type: input.type,
      amount: signed,
      date: this.today(),
      note: input.note,
      status: 'approved',
    };
    this.ledger.update((rows) => [entry, ...rows]);
  }

  ledgerFor(driverId: string): LedgerEntry[] {
    return this.visibleLedger().filter((entry) => entry.driverId === driverId);
  }

  // ---------------------------------------------------------------- theme
  readonly theme = signal<'light' | 'dark'>('light');

  toggleTheme(): void {
    this.theme.update((theme) => (theme === 'light' ? 'dark' : 'light'));
    this.applyTheme();
  }

  applyTheme(): void {
    const theme = this.theme();
    document.documentElement.dataset['theme'] = theme;
    document.documentElement.style.colorScheme = theme;
    localStorage.setItem('fleet-theme', theme);
  }

  // ------------------------------------------------------------- driver data
  readonly fuel = signal<FuelEntry[]>(DEMO_FUEL);
  readonly tolls = signal<TollEntry[]>(DEMO_TOLLS);
  readonly tollCards = signal<TollCard[]>(DEMO_TOLL_CARDS);
  readonly maintenance = signal<MaintenanceEntry[]>(DEMO_MAINTENANCE);
  readonly outbox = signal<OutboxItem[]>(DEMO_OUTBOX);

  readonly me = computed(() => this.drivers().find((driver) => driver.id === this.session().driverId) ?? null);
  readonly myOwner = computed(() => this.owners().find((owner) => owner.id === this.me()?.ownerId) ?? null);
  readonly myVehicle = computed(() => this.vehicles().find((vehicle) => vehicle.id === this.session().vehicleId) ?? null);
  readonly myTrips = computed(() => this.trips().filter((trip) => trip.driverId === this.session().driverId));
  readonly myFuel = computed(() => this.fuel().filter((row) => row.driverId === this.session().driverId));
  readonly myTolls = computed(() => this.tolls().filter((row) => row.driverId === this.session().driverId));
  readonly myMaintenance = computed(() => this.maintenance().filter((row) => row.driverId === this.session().driverId));
  readonly myExpenses = computed(() => this.expenses().filter((row) => row.driverId === this.session().driverId));
  readonly myBalance = computed<Balance>(() => this.balances()[this.session().driverId] ?? { confirmed: 0, pending: 0 });
  readonly pendingOutbox = computed(() => this.outbox().filter((item) => item.status === 'pending'));

  readonly myStats = computed(() => {
    const trips = this.myTrips();
    const approved = trips.filter((trip) => trip.status === 'approved');
    const commission = approved.reduce((sum, trip) => sum + trip.commission, 0);
    const distanceKm = approved.reduce((sum, trip) => sum + trip.distanceKm, 0);
    const fuel = this.myFuel().reduce((sum, row) => sum + row.total, 0);
    const waiting = trips.filter((trip) => trip.status === 'pending').length;
    const waitingExpenses =
      this.myFuel().filter((row) => row.status === 'pending').length +
      this.myTolls().filter((row) => row.status === 'pending').length +
      this.myMaintenance().filter((row) => row.status === 'pending').length +
      this.myExpenses().filter((row) => row.status === 'pending').length;
    return { trips: trips.length, approved: approved.length, waiting, commission, distanceKm, fuel, waitingExpenses };
  });

  /** أحدث حركة على الطريق: تموين وكروت ومصاريف وصيانة في قايمة واحدة. */
  readonly myActivity = computed(() => {
    const rows = [
      ...this.myFuel().map((row) => ({ id: row.id, at: row.date, title: `تموين ${row.liters} لتر`, sub: row.station, amount: -row.total, status: row.status, photo: row.photo ?? null })),
      ...this.myTolls().map((row) => ({ id: row.id, at: row.date, title: 'كارت طريق', sub: row.note, amount: -row.amount, status: row.status, photo: row.photo ?? null })),
      ...this.myMaintenance().map((row) => ({ id: row.id, at: row.date, title: row.type, sub: row.note, amount: -row.cost, status: row.status, photo: row.photo ?? null })),
      ...this.myExpenses().map((row) => ({ id: row.id, at: row.date, title: row.category, sub: row.note || 'مصروف', amount: -row.amount, status: row.status, photo: row.photo ?? null })),
    ];
    return rows.sort((a, b) => b.at.localeCompare(a.at));
  });

  /** 'YYYY-MM-DD HH:mm' بالوقت المحلي — تاريخ الإنشاء الفعلي للحركة. */
  private stamp(date = new Date()): string {
    const pad = (value: number) => value.toString().padStart(2, '0');
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
  }

  private today(date = new Date()): string {
    const pad = (value: number) => value.toString().padStart(2, '0');
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
  }

  private queue(kind: OutboxItem['kind'], label: string): void {
    const now = this.stamp();
    const item: OutboxItem = { id: `ob-${this.outbox().length + 10}`, kind, label, at: now, status: 'pending' };
    this.outbox.update((rows) => [item, ...rows]);
    this.outboxPending.update((count) => count + 1);
  }

  addFuel(input: { liters: number; pricePerLiter: number; odometer: number; station: string; photo?: EntryPhoto | null }): void {
    const total = Math.round(input.liters * input.pricePerLiter * 100) / 100;
    const row: FuelEntry = {
      id: `fuel-${this.fuel().length + 10}`,
      driverId: this.session().driverId,
      vehicleId: this.session().vehicleId,
      date: this.stamp(),
      liters: input.liters,
      pricePerLiter: input.pricePerLiter,
      total,
      odometer: input.odometer,
      station: input.station || 'محطة غير محددة',
      status: 'pending',
      photos: input.photo ? 1 : 0,
      photo: input.photo ?? null,
    };
    this.fuel.update((rows) => [row, ...rows]);
    this.queue('fuel', `تموين: ${input.liters} لتر - ${row.station}`);
  }

  addTollEntry(input: { cardId: string; amount: number; note: string; photo?: EntryPhoto | null }): void {
    const row: TollEntry = {
      id: `toll-${this.tolls().length + 10}`,
      driverId: this.session().driverId,
      cardId: input.cardId,
      date: this.stamp(),
      amount: input.amount,
      note: input.note || 'بوابة طريق',
      status: 'pending',
      photo: input.photo ?? null,
    };
    this.tolls.update((rows) => [row, ...rows]);
    this.tollCards.update((cards) => cards.map((card) => (card.id === input.cardId ? { ...card, balance: card.balance - input.amount } : card)));
    this.queue('toll', `كارت طريق: ${input.amount} ج.م`);
  }

  addMaintenanceEntry(input: { type: string; cost: number; odometer: number; note: string; photo?: EntryPhoto | null }): void {
    const row: MaintenanceEntry = {
      id: `mnt-${this.maintenance().length + 10}`,
      driverId: this.session().driverId,
      vehicleId: this.session().vehicleId,
      type: input.type,
      date: this.stamp(),
      cost: input.cost,
      odometer: input.odometer,
      note: input.note,
      status: 'pending',
      photos: input.photo ? 1 : 0,
      photo: input.photo ?? null,
    };
    this.maintenance.update((rows) => [row, ...rows]);
    this.queue('maintenance', `صيانة: ${input.type}`);
  }

  addDriverExpense(input: { category: string; amount: number; note: string; photo?: EntryPhoto | null }): void {
    this.addExpense({ driverId: this.session().driverId, category: input.category, amount: input.amount, note: input.note, photo: input.photo });
    this.queue('expense', `مصروف: ${input.category} ${input.amount} ج.م`);
  }

  /** مزامنة تجريبية: بتفضّي الطابور من غير أي سيرفر. */
  syncNow(): number {
    const count = this.pendingOutbox().length;
    this.outbox.update((rows) => rows.map((row) => ({ ...row, status: 'sent' as const })));
    this.outboxPending.set(0);
    return count;
  }
}

/** توحيد شكل الإيميل/الموبايل للمقارنة. */
function normalize(value: string): string {
  return (value || '').toLowerCase().replace(/[\s\-()]/g, '');
}

function readSuperAdmin(): SuperAdminAccount | null {
  try {
    const raw = localStorage.getItem(SUPER_ADMIN_KEY);
    return raw ? (JSON.parse(raw) as SuperAdminAccount) : null;
  } catch {
    return null;
  }
}
