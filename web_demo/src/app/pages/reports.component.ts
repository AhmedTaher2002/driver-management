import { Component, computed, inject } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-reports',
  standalone: true,
  imports: [MatCardModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">التقارير</h1>
          <div class="page-sub">أرقام محسوبة من الرحلات والمصاريف والدفتر — نفس منطق التطبيق الأصلي</div>
        </div>
      </div>

      <div class="grid" style="margin-bottom:22px">
        <mat-card class="stat"><div class="label">إيراد معتمد</div><div class="value">{{ store.fmt(stats().revenue) }}</div></mat-card>
        <mat-card class="stat"><div class="label">عمولات</div><div class="value">{{ store.fmt(stats().commissions) }}</div></mat-card>
        <mat-card class="stat"><div class="label">مصاريف معتمدة</div><div class="value">{{ store.fmt(stats().expenses) }}</div></mat-card>
        <mat-card class="stat"><div class="label">صافي</div><div class="value">{{ store.fmt(stats().revenue - stats().commissions - stats().expenses) }}</div></mat-card>
        <mat-card class="stat"><div class="label">مسافة</div><div class="value">{{ stats().distanceKm.toFixed(1) }} كم</div></mat-card>
      </div>

      <mat-card class="card" style="margin-bottom:18px">
        <div style="padding:16px 16px 4px;font-weight:700">حساب كل سواق</div>
        @for (row of perDriver(); track row.id) {
          <div class="line">
            <div>
              <div class="name">{{ row.name }}</div>
              <div class="muted">{{ row.trips }} رحلة · {{ row.distance.toFixed(1) }} كم</div>
            </div>
            <span class="spacer"></span>
            <div class="muted">عمولات {{ store.fmt(row.commission) }}</div>
            <div class="muted">مصاريف {{ store.fmt(row.expenses) }}</div>
            <div class="amount">{{ store.fmt(store.balances()[row.id].confirmed) }}</div>
          </div>
        }
      </mat-card>

      <mat-card class="card">
        <div style="padding:16px 16px 4px;font-weight:700">المصاريف حسب النوع</div>
        @for (row of byCategory(); track row.category) {
          <div class="line">
            <div class="name">{{ row.category }}</div>
            <span class="spacer"></span>
            <div class="muted">{{ row.count }} حركة</div>
            <div class="amount">{{ store.fmt(row.total) }}</div>
          </div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .line { display: flex; align-items: center; gap: 14px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .line:last-child { border-bottom: none; }
      .name { font-weight: 600; }
      .amount { font-weight: 700; min-width: 120px; text-align: left; direction: ltr; }
    `,
  ],
})
export class ReportsComponent {
  readonly store = inject(StoreService);
  readonly stats = this.store.stats;
  readonly perDriver = computed(() =>
    this.store.visibleDrivers().map((driver) => {
      const trips = this.store.visibleTrips().filter((trip) => trip.driverId === driver.id && trip.status === 'approved');
      const expenses = this.store.visibleExpenses().filter((expense) => expense.driverId === driver.id && expense.status === 'approved');
      return {
        id: driver.id,
        name: driver.name,
        trips: trips.length,
        distance: trips.reduce((sum, trip) => sum + trip.distanceKm, 0),
        commission: trips.reduce((sum, trip) => sum + trip.commission, 0),
        expenses: expenses.reduce((sum, expense) => sum + expense.amount, 0),
      };
    }),
  );
  readonly byCategory = computed(() => {
    const map = new Map<string, { category: string; count: number; total: number }>();
    for (const expense of this.store.visibleExpenses()) {
      if (expense.status !== 'approved') continue;
      const row = map.get(expense.category) ?? { category: expense.category, count: 0, total: 0 };
      row.count += 1;
      row.total += expense.amount;
      map.set(expense.category, row);
    }
    return [...map.values()].sort((a, b) => b.total - a.total);
  });
}
