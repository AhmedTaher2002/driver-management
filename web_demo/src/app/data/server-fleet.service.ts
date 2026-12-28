import { Injectable, computed, inject, signal } from '@angular/core';
import { ServerService } from './server.service';

/** رحلة زي ما السيرفر بيرجّعها. */
export interface FleetTrip {
  id: string;
  vehicleId: string;
  driverId: string | null;
  number: string;
  from: string | null;
  to: string | null;
  startTime: number;
  endTime: number | null;
  distanceM: number;
  priceMinor: number;
  commissionMinor: number | null;
  currency: string;
  status: string;
}

export interface FleetExpense {
  id: string;
  tripId: string | null;
  driverId: string | null;
  vehicleId: string | null;
  category: string;
  amountMinor: number;
  description: string | null;
  expenseDate: number;
  approvalStatus: string;
  rejectionReason: string | null;
}

export interface FleetVehicle {
  id: string;
  name: string;
  plate: string;
  driverId: string | null;
  active: boolean;
}

export interface FleetDriver {
  id: string;
  name: string;
  phone: string | null;
  active: boolean;
}

export interface LedgerRow {
  id: string;
  driverId: string;
  tripId: string | null;
  type: string;
  amountMinor: number;
  currency: string;
  note: string | null;
  status: string;
  occurredAt: number;
}

export interface LedgerTotals {
  commission: number;
  bonus: number;
  advance: number;
  deduction: number;
  payment: number;
  net: number;
}

/**
 * أرقام الأسطول من السيرفر في مكان واحد.
 *
 * الصفحات كلها (لوحة التحكم، الحسابات، التقارير، كشف السواق، دخل العربية) كانت
 * بتقرأ من بيانات العرض المحلية. هنا بنقرأ الرحلات والمصاريف والعربيات
 * والسواقين مرة واحدة، وكل صفحة بتشتق أرقامها من نفس المصدر — فمافيش رقمين
 * مختلفين لنفس الحاجة.
 */
@Injectable({ providedIn: 'root' })
export class ServerFleetService {
  private readonly server = inject(ServerService);

  readonly trips = signal<FleetTrip[]>([]);
  readonly expenses = signal<FleetExpense[]>([]);
  readonly vehicles = signal<FleetVehicle[]>([]);
  readonly drivers = signal<FleetDriver[]>([]);
  readonly loading = signal(false);
  readonly error = signal('');
  readonly loaded = signal(false);

  /** رحلة معتمدة هي اللي بتحسب إيراد وعمولة. */
  readonly approvedTrips = computed(() => this.trips().filter((trip) => trip.status === 'approved'));
  readonly approvedExpenses = computed(() =>
    this.expenses().filter((expense) => expense.approvalStatus === 'approved'),
  );

  readonly stats = computed(() => {
    const approved = this.approvedTrips();
    const expenses = this.approvedExpenses();
    const revenue = approved.reduce((sum, trip) => sum + trip.priceMinor, 0);
    const commissions = approved.reduce((sum, trip) => sum + (trip.commissionMinor ?? 0), 0);
    const expenseTotal = expenses.reduce((sum, expense) => sum + expense.amountMinor, 0);
    return {
      revenue,
      commissions,
      expenses: expenseTotal,
      net: revenue - commissions - expenseTotal,
      distanceM: approved.reduce((sum, trip) => sum + trip.distanceM, 0),
      trips: approved.length,
      pendingTrips: this.trips().filter((trip) => trip.status === 'pending_review').length,
      pendingExpenses: this.expenses().filter((expense) => expense.approvalStatus === 'pending').length,
      vehicles: this.vehicles().filter((vehicle) => vehicle.active).length,
      drivers: this.drivers().filter((driver) => driver.active).length,
    };
  });

  constructor() {
    void this.load();
  }

  async load(force = false): Promise<void> {
    if (this.loading()) return;
    if (this.loaded() && !force) return;
    this.loading.set(true);
    this.error.set('');
    const [trips, expenses, vehicles, drivers] = await Promise.all([
      this.server.request<{ trips: FleetTrip[] }>('GET', '/api/trips'),
      this.server.request<{ expenses: FleetExpense[] }>('GET', '/api/expenses'),
      this.server.request<{ vehicles: FleetVehicle[] }>('GET', '/api/vehicles'),
      this.server.request<{ drivers: FleetDriver[] }>('GET', '/api/drivers'),
    ]);
    const failed = [trips, expenses, vehicles, drivers].find((result) => !result.ok);
    if (failed) this.error.set(failed.message ?? 'مش قادرين نقرأ بيانات الأسطول.');
    this.trips.set(trips.data?.trips ?? []);
    this.expenses.set(expenses.data?.expenses ?? []);
    this.vehicles.set(vehicles.data?.vehicles ?? []);
    this.drivers.set(drivers.data?.drivers ?? []);
    this.loaded.set(true);
    this.loading.set(false);
  }

  /** كشف حساب سواق واحد: الدفتر من السيرفر، والرحلات والمصاريف من اللي معانا. */
  async ledger(driverId: string): Promise<{ rows: LedgerRow[]; totals: LedgerTotals } | null> {
    const result = await this.server.request<{ transactions: LedgerRow[]; totals: LedgerTotals }>(
      'GET',
      `/api/drivers/${driverId}/ledger`,
    );
    if (!result.ok || !result.data) return null;
    return { rows: result.data.transactions ?? [], totals: result.data.totals };
  }

  driverName(id: string | null): string {
    if (!id) return 'بدون سواق';
    return this.drivers().find((driver) => driver.id === id)?.name ?? 'سواق';
  }

  vehicleLabel(id: string | null): string {
    if (!id) return 'بدون عربية';
    const vehicle = this.vehicles().find((row) => row.id === id);
    return vehicle ? `${vehicle.name} — ${vehicle.plate}` : 'عربية';
  }

  tripsForDriver(driverId: string): FleetTrip[] {
    return this.trips().filter((trip) => trip.driverId === driverId);
  }

  expensesForDriver(driverId: string): FleetExpense[] {
    return this.expenses().filter((expense) => expense.driverId === driverId);
  }

  tripsForVehicle(vehicleId: string): FleetTrip[] {
    return this.trips().filter((trip) => trip.vehicleId === vehicleId);
  }

  expensesForVehicle(vehicleId: string): FleetExpense[] {
    return this.expenses().filter((expense) => expense.vehicleId === vehicleId);
  }

  /** إجماليات عربية واحدة: إيراد معتمد − عمولات − مصاريف معتمدة. */
  vehicleIncome(vehicleId: string) {
    const trips = this.tripsForVehicle(vehicleId).filter((trip) => trip.status === 'approved');
    const expenses = this.expensesForVehicle(vehicleId).filter(
      (expense) => expense.approvalStatus === 'approved',
    );
    const revenue = trips.reduce((sum, trip) => sum + trip.priceMinor, 0);
    const commissions = trips.reduce((sum, trip) => sum + (trip.commissionMinor ?? 0), 0);
    const spent = expenses.reduce((sum, expense) => sum + expense.amountMinor, 0);
    return {
      revenue,
      commissions,
      expenses: spent,
      net: revenue - commissions - spent,
      distanceM: trips.reduce((sum, trip) => sum + trip.distanceM, 0),
      tripCount: trips.length,
    };
  }
}
