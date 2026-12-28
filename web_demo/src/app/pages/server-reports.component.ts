import { Component, computed, inject } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { ServerFleetService } from '../data/server-fleet.service';

const CATEGORY_LABEL: Record<string, string> = {
  fuel: 'سولار',
  road_card: 'كارت طريق',
  tolls: 'رسوم طريق',
  maintenance: 'صيانة',
  food: 'أكل',
  accommodation: 'مبيت',
  other: 'أخرى',
};

/** التقارير من السيرفر: نفس أرقام لوحة التحكم، بس مفصّلة على السواقين والنوع. */
@Component({
  selector: 'app-server-reports',
  standalone: true,
  imports: [MatCardModule, MatButtonModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">التقارير</h1>
          <div class="page-sub">محسوبة من الرحلات المعتمدة والمصاريف المعتمدة على السيرفر</div>
        </div>
        <button mat-stroked-button (click)="reload()" [disabled]="loading()">تحديث</button>
      </div>

      @if (error()) {
        <div class="alert err" role="alert">{{ error() }}</div>
      }

      @if (loading()) {
        <div class="grid">@for (row of [1, 2, 3, 4]; track row) { <mat-card class="stat"><div class="skeleton"></div></mat-card> }</div>
      } @else {
        <div class="grid" style="margin-bottom:22px">
          <mat-card class="stat"><div class="label">إيراد معتمد</div><div class="value money">{{ money(stats().revenue) }}</div></mat-card>
          <mat-card class="stat"><div class="label">عمولات</div><div class="value money">{{ money(stats().commissions) }}</div></mat-card>
          <mat-card class="stat"><div class="label">مصاريف معتمدة</div><div class="value money">{{ money(stats().expenses) }}</div></mat-card>
          <mat-card class="stat"><div class="label">صافي</div><div class="value money">{{ money(stats().net) }}</div></mat-card>
          <mat-card class="stat"><div class="label">رحلات معتمدة</div><div class="value">{{ stats().trips }}</div></mat-card>
          <mat-card class="stat"><div class="label">مسافة</div><div class="value money">{{ (stats().distanceM / 1000).toFixed(1) }} كم</div></mat-card>
        </div>

        <mat-card class="card" style="margin-bottom:18px">
          <div style="padding:16px 16px 4px;font-weight:700">حساب كل سواق</div>
          @for (row of perDriver(); track row.id) {
            <div class="line">
              <div>
                <div class="name">{{ row.name }}</div>
                <div class="muted">{{ row.trips }} رحلة معتمدة · {{ (row.distanceM / 1000).toFixed(1) }} كم</div>
              </div>
              <span class="spacer"></span>
              <div class="muted">عمولات <span class="money">{{ money(row.commission) }}</span></div>
              <div class="muted">مصاريف <span class="money">{{ money(row.expenses) }}</span></div>
            </div>
          } @empty {
            <div class="state"><div class="state-title">مفيش سواقين لسه</div></div>
          }
        </mat-card>

        <mat-card class="card">
          <div style="padding:16px 16px 4px;font-weight:700">المصاريف حسب النوع</div>
          @for (row of byCategory(); track row.category) {
            <div class="line">
              <div class="name">{{ row.label }}</div>
              <span class="spacer"></span>
              <div class="muted">{{ row.count }} حركة</div>
              <div class="amount money">{{ money(row.total) }}</div>
            </div>
          } @empty {
            <div class="state"><div class="state-title">مفيش مصاريف معتمدة لسه</div></div>
          }
        </mat-card>
      }
    </div>
  `,
  styles: [
    `
      .line { display: flex; align-items: center; gap: 14px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .line:last-child { border-bottom: none; }
      .name { font-weight: 600; }
      .spacer { flex: 1; }
      .amount { font-weight: 600; }
      .alert { margin: 0 0 12px; padding: 10px 12px; border-radius: 8px; font-size: 13px; background: #fdecec; color: #8a1f1f; }
      .state { padding: 24px 16px; text-align: center; }
      .state-title { font-weight: 600; }
      .skeleton { display: block; height: 32px; border-radius: 8px; background: linear-gradient(90deg, #eee, #f6f6f6, #eee); }
      @media (max-width: 700px) { .line { flex-wrap: wrap; gap: 6px 12px; } }
    `,
  ],
})
export class ServerReportsComponent {
  readonly fleet = inject(ServerFleetService);
  readonly stats = this.fleet.stats;
  readonly loading = this.fleet.loading;
  readonly error = this.fleet.error;

  readonly perDriver = computed(() =>
    this.fleet.drivers().map((driver) => {
      const trips = this.fleet.tripsForDriver(driver.id).filter((trip) => trip.status === 'approved');
      const expenses = this.fleet
        .expensesForDriver(driver.id)
        .filter((expense) => expense.approvalStatus === 'approved');
      return {
        id: driver.id,
        name: driver.name,
        trips: trips.length,
        distanceM: trips.reduce((sum, trip) => sum + trip.distanceM, 0),
        commission: trips.reduce((sum, trip) => sum + (trip.commissionMinor ?? 0), 0),
        expenses: expenses.reduce((sum, expense) => sum + expense.amountMinor, 0),
      };
    }),
  );

  readonly byCategory = computed(() => {
    const totals = new Map<string, { count: number; total: number }>();
    for (const expense of this.fleet.approvedExpenses()) {
      const row = totals.get(expense.category) ?? { count: 0, total: 0 };
      row.count += 1;
      row.total += expense.amountMinor;
      totals.set(expense.category, row);
    }
    return [...totals.entries()]
      .map(([category, row]) => ({ category, label: CATEGORY_LABEL[category] ?? category, ...row }))
      .sort((a, b) => b.total - a.total);
  });

  reload(): void {
    void this.fleet.load(true);
  }

  money(minor: number): string {
    return `${(minor / 100).toLocaleString('en-US', { maximumFractionDigits: 2 })} ج.م`;
  }
}
