import { Component, inject } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatButtonModule } from '@angular/material/button';
import { MatCardModule } from '@angular/material/card';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatIconModule } from '@angular/material/icon';
import { MatSelectModule } from '@angular/material/select';
import { StoreService } from '../data/store.service';
import { Expense, Trip, Vehicle } from '../data/models';

/** أسماء الشهور بالعربي، عشان الشهر يبان زي باقي الواجهة مش زي بيكر المتصفح. */
const ARABIC_MONTHS = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

interface MonthReport {
  trips: Trip[];
  expenses: Expense[];
  tripCount: number;
  revenue: number;
  commission: number;
  expenseCount: number;
  approvedTotal: number;
  pendingCount: number;
  pendingTotal: number;
  driverCount: number;
  net: number;
}

/** صافي دخل العربية في شهر: إيراد الرحلات المعتمدة − المصاريف − عمولات السواق. */
@Component({
  selector: 'app-vehicle-income',
  standalone: true,
  imports: [
    FormsModule,
    MatCardModule,
    MatButtonModule,
    MatFormFieldModule,
    MatIconModule,
    MatSelectModule,
  ],
  template: `
    <div class="page">
      <div class="page-head no-print">
        <div>
          <h1 class="page-title">صافي دخل العربية</h1>
          <div class="page-sub">
            إيراد الرحلات المعتمدة ناقص المصاريف المعتمدة ناقص عمولات
            السواق، شهر بشهر
          </div>
        </div>
        <div class="head-actions">
          <button mat-stroked-button (click)="print()">
            <mat-icon>print</mat-icon> طباعة / PDF
          </button>
        </div>
      </div>

      <mat-card class="card filters-card no-print">
        <div class="filters">
          <div class="field">
            <div class="field-label">العربية</div>
            <mat-form-field
              appearance="outline"
              class="car-field"
              subscriptSizing="dynamic"
            >
              <mat-select [(ngModel)]="vehicleId">
                @for (vehicle of store.visibleVehicles(); track vehicle.id) {
                  <mat-option [value]="vehicle.id">
                    {{ vehicle.name }} — {{ vehicle.plate }}
                  </mat-option>
                }
              </mat-select>
            </mat-form-field>
            @if (vehicle(); as car) {
              <div class="picked-car">
                <i class="fa-solid fa-truck"></i>
                <span class="plate">{{ car.plate }}</span>
                <span class="muted">{{ car.brand }} {{ car.model }}</span>
              </div>
            }

          </div>

          <div class="field">
            <div class="field-label">الشهر</div>
            <div class="month-control">
              <button
                mat-icon-button
                type="button"
                (click)="shiftMonth(-1)"
                aria-label="الشهر السابق"
                title="الشهر السابق"
              >
                <mat-icon>chevron_right</mat-icon>
              </button>
              <span class="month-value">{{ monthLabel() }}</span>
              <button
                mat-icon-button
                type="button"
                (click)="shiftMonth(1)"
                aria-label="الشهر التالي"
                title="الشهر التالي"
              >
                <mat-icon>chevron_left</mat-icon>
              </button>
            </div>
          </div>

          <div class="counts">
            <div class="count">
              <span class="count-num">{{ report().tripCount }}</span>
              <span class="count-label">رحلة معتمدة</span>
            </div>
            <div class="count">
              <span class="count-num">{{ report().expenseCount }}</span>
              <span class="count-label">مصروف معتمد</span>
            </div>
            <div class="count" [class.warn]="report().pendingCount > 0">
              <span class="count-num">{{ report().pendingCount }}</span>
              <span class="count-label">مصروف غير محسوب</span>
            </div>
          </div>
        </div>
      </mat-card>

      <div class="print-head">
        <div class="print-title">صافي دخل العربية</div>
        <div>العربية: {{ vehicleLabel() }}</div>
        <div>الشهر: {{ monthLabel() }}</div>
      </div>

      @if (!vehicle()) {
        <mat-card class="card">
          <p class="muted">مفيش عربيات متاحة للحساب.</p>
        </mat-card>
      } @else {
        <mat-card class="card summary-card">
          <div class="summary-head">
            <div class="summary-title">
              <strong>{{ vehicleLabel() }}</strong>
              <span class="chip info">{{ monthLabel() }}</span>
            </div>
            <span class="muted">الرحلات المعتمدة بس اللي بتتحسب</span>
          </div>

          <div class="kpis">
            <div class="kpi">
              <div class="kpi-label">
                <i class="fa-solid fa-route"></i> إيراد الرحلات
              </div>
              <div class="kpi-value money">
                {{ money(report().revenue) }}
              </div>
              <div class="kpi-sub">{{ report().tripCount }} رحلة معتمدة</div>
            </div>

            <div class="kpi">
              <div class="kpi-label">
                <i class="fa-solid fa-receipt"></i> المصاريف
              </div>
              <div class="kpi-value money">
                {{ money(report().approvedTotal) }}
              </div>
              <div class="kpi-sub">
                {{ report().expenseCount }} مصروف معتمد
              </div>
            </div>

            <div class="kpi">
              <div class="kpi-label">
                <i class="fa-solid fa-hand-holding-dollar"></i> عمولات السواق
              </div>
              <div class="kpi-value money">
                {{ money(report().commission) }}
              </div>
              <div class="kpi-sub">{{ report().driverCount }} سواق</div>
            </div>

            <div class="kpi net" [class.negative]="report().net < 0">
              <div class="kpi-label">
                <i class="fa-solid fa-coins"></i> صافي دخل العربية
              </div>
              <div class="kpi-value money">{{ money(report().net) }}</div>
              <div class="kpi-sub">
                {{
                  report().net < 0
                    ? 'خسارة الشهر ده'
                    : 'اللي فاضل لصاحب العربية'
                }}
              </div>
            </div>
          </div>

          <p class="arithmetic">
            الحساب:
            <span class="money">{{ money(report().revenue) }}</span> −
            <span class="money">{{ money(report().approvedTotal) }}</span> −
            <span class="money">{{ money(report().commission) }}</span> =
            <strong class="money">{{ money(report().net) }}</strong>
          </p>

          @if (report().pendingCount > 0) {
            <p class="pending">
              مصاريف بانتظار الموافقة (مش داخلة في الصافي):
              <span class="money">{{ money(report().pendingTotal) }}</span>
              · {{ report().pendingCount }} بند
            </p>
          }
        </mat-card>

        <div class="breakdown">
          <mat-card class="card">
            <div class="card-head">
              <strong>رحلات الشهر</strong>
              <span class="muted">
                {{ report().tripCount }} رحلة معتمدة ·
                <span class="money">{{ money(report().revenue) }}</span>
              </span>
            </div>

            @if (!report().trips.length) {
              <p class="muted empty">
                مفيش رحلات معتمدة للعربية دي في الشهر المختار.
              </p>
            } @else {
              <table class="mini-table">
                <thead>
                  <tr>
                    <th>الرحلة</th>
                    <th>التاريخ</th>
                    <th>المسار</th>
                    <th>السعر</th>
                    <th>العمولة</th>
                  </tr>
                </thead>
                <tbody>
                  @for (trip of report().trips; track trip.id) {
                    <tr>
                      <td class="num">{{ trip.number }}</td>
                      <td>{{ trip.date.slice(5, 10) }}</td>
                      <td class="route">{{ trip.from }} ← {{ trip.to }}</td>
                      <td class="money">{{ money(trip.price) }}</td>
                      <td class="money">{{ money(trip.commission) }}</td>
                    </tr>
                  }
                </tbody>
              </table>
            }
          </mat-card>

          <mat-card class="card">
            <div class="card-head">
              <strong>مصاريف الشهر</strong>
              <span class="muted">
                {{ report().expenseCount }} معتمد ·
                {{ report().pendingCount }} بانتظار الموافقة
              </span>
            </div>

            @if (!report().expenses.length) {
              <p class="muted empty">
                مفيش مصاريف على العربية دي في الشهر المختار.
              </p>
            } @else {
              <table class="mini-table">
                <thead>
                  <tr>
                    <th>التاريخ</th>
                    <th>النوع</th>
                    <th>المبلغ</th>
                    <th>الحالة</th>
                  </tr>
                </thead>
                <tbody>
                  @for (expense of report().expenses; track expense.id) {
                    <tr>
                      <td>{{ expense.date.slice(5, 10) }}</td>
                      <td>{{ expense.category }}</td>
                      <td class="money">{{ money(expense.amount) }}</td>
                      <td>
                        <span
                          class="chip"
                          [class.ok]="expense.status === 'approved'"
                          [class.warn]="expense.status === 'pending'"
                          [class.bad]="expense.status === 'rejected'"
                        >
                          {{ statusLabel(expense.status) }}
                        </span>
                      </td>
                    </tr>
                  }
                </tbody>
              </table>
            }
          </mat-card>
        </div>
      }
    </div>
  `,
  styles: [
    `
      :host {
        display: block;
      }
      .head-actions button {
        display: inline-flex;
        align-items: center;
        gap: 6px;
      }
      .filters-card {
        padding: 14px 16px 16px;
        margin-bottom: 14px;
      }
      .filters {
        display: flex;
        gap: 16px;
        flex-wrap: wrap;
        align-items: flex-start;
        justify-content: space-between;
      }
      .counts {
        display: flex;
        gap: 10px;
        flex-wrap: wrap;
        align-items: stretch;
      }
      .count {
        min-width: 92px;
        border: 1px solid var(--line);
        border-radius: var(--radius-field);
        padding: 6px 10px;
        background: var(--surface);
        text-align: center;
      }
      .count-num {
        display: block;
        font-size: 18px;
        font-weight: 700;
        font-variant-numeric: tabular-nums;
      }
      .count-label {
        display: block;
        font-size: 11px;
        color: var(--muted);
        margin-top: 2px;
        white-space: nowrap;
      }
      .count.warn {
        background: var(--warn-bg);
        border-color: var(--warn-fg);
      }
      .count.warn .count-num,
      .count.warn .count-label {
        color: var(--warn-fg);
      }
      .field-label {
        font-size: 12px;
        font-weight: 700;
        color: var(--muted);
        margin-bottom: 6px;
      }
      .car-field {
        width: 260px;
        max-width: 100%;
      }
      .picked-car {
        display: flex;
        align-items: center;
        gap: 8px;
        margin-top: 8px;
        font-size: 13px;
        flex-wrap: wrap;
      }
      .picked-car i {
        color: var(--accent);
      }
      .picked-name {
        font-weight: 700;
      }
      .plate {
        border: 1px solid var(--line);
        border-radius: 8px;
        padding: 1px 8px;
        font-size: 12px;
        background: var(--soft);
        color: var(--ink);
        white-space: nowrap;
      }
      .month-control {
        display: flex;
        align-items: center;
        gap: 4px;
        border: 1px solid var(--line);
        border-radius: var(--radius-field);
        background: var(--field-bg);
        padding: 2px 6px;
        height: 44px;
      }
      .month-value {
        min-width: 112px;
        text-align: center;
        font-weight: 700;
        font-size: 14px;
      }
      .summary-card {
        padding: 16px;
        margin-bottom: 14px;
      }
      .summary-head {
        display: flex;
        justify-content: space-between;
        align-items: center;
        gap: 12px;
        flex-wrap: wrap;
        margin-bottom: 14px;
      }
      .summary-title {
        display: flex;
        align-items: center;
        gap: 10px;
        font-size: 15px;
      }
      .kpis {
        display: grid;
        grid-template-columns: repeat(auto-fit, minmax(190px, 1fr));
        gap: 12px;
      }
      .kpi {
        border: 1px solid var(--line);
        border-radius: var(--radius-card);
        padding: 12px 14px;
        background: var(--surface);
      }
      .kpi-label {
        display: flex;
        align-items: center;
        gap: 6px;
        font-size: 12px;
        color: var(--muted);
        font-weight: 600;
      }
      .kpi-label i {
        color: var(--accent);
      }
      .kpi-value {
        font-size: 22px;
        font-weight: 700;
        margin-top: 8px;
        font-variant-numeric: tabular-nums;
        white-space: nowrap;
      }
      .kpi-sub {
        font-size: 11px;
        color: var(--muted);
        margin-top: 4px;
      }
      .kpi.net {
        background: var(--ok-bg);
        border-color: var(--ok-fg);
      }
      .kpi.net .kpi-value {
        color: var(--ok-fg);
      }
      .kpi.net .kpi-label,
      .kpi.net .kpi-label i,
      .kpi.net .kpi-sub {
        color: var(--ok-fg);
      }
      .kpi.net.negative {
        background: var(--bad-bg);
        border-color: var(--bad-fg);
      }
      .kpi.net.negative .kpi-value,
      .kpi.net.negative .kpi-label,
      .kpi.net.negative .kpi-label i,
      .kpi.net.negative .kpi-sub {
        color: var(--bad-fg);
      }
      .arithmetic {
        font-size: 12px;
        color: var(--ink-soft);
        margin: 12px 0 0;
        white-space: normal;
        overflow-wrap: anywhere;
      }
      .pending {
        font-size: 12px;
        color: var(--bad-fg);
        margin: 6px 0 0;
      }
      .breakdown {
        display: grid;
        gap: 14px;
        grid-template-columns: repeat(auto-fit, minmax(340px, 1fr));
      }
      .breakdown .card {
        padding: 14px 16px;
      }
      .card-head {
        display: flex;
        justify-content: space-between;
        align-items: baseline;
        gap: 10px;
        flex-wrap: wrap;
        margin-bottom: 8px;
      }
      .card-head strong {
        font-size: 14px;
      }
      .mini-table {
        display: table !important;
        width: 100% !important;
        table-layout: fixed;
        font-size: 12px;
      }
      .mini-table th,
      .mini-table td {
        padding: 6px 6px;
        text-align: right;
      }
      .mini-table td.num {
        font-size: 11px;
        color: var(--muted);
      }
      .mini-table td.route {
        white-space: normal;
      }
      .money {
        font-variant-numeric: tabular-nums;
      }
      .empty {
        margin: 6px 0 0;
      }
      .print-head {
        display: none;
      }
      @media print {
        .no-print {
          display: none !important;
        }
        .print-head {
          display: block;
          margin-bottom: 12px;
          font-size: 12px;
        }
        .print-title {
          font-size: 18px;
          font-weight: 700;
        }
        .card {
          box-shadow: none !important;
          border: 1px solid #ccc;
        }
        .breakdown {
          grid-template-columns: 1fr;
        }
        .kpi {
          break-inside: avoid;
        }
      }
    `,
  ],
})
export class VehicleIncomeComponent {
  readonly store = inject(StoreService);

  vehicleId = this.store.visibleVehicles()[0]?.id ?? '';

  /** 'YYYY-MM'، والتنقل بين الشهور بالسهمين. */
  month = this.monthKey(new Date());

  private monthKey(date: Date): string {
    return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}`;
  }

  shiftMonth(delta: number): void {
    const [year, month] = this.month.split('-').map((part) => Number(part));
    const shifted = new Date(year, month - 1 + delta, 1);
    this.month = this.monthKey(shifted);
  }

  /** «ديسمبر 2026» بدل الصيغة الإنجليزية بتاعة المتصفح. */
  monthLabel(): string {
    const [year, month] = this.month.split('-').map((part) => Number(part));
    return `${ARABIC_MONTHS[month - 1]} ${year}`;
  }

  vehicle(): Vehicle | undefined {
    return this.store
      .visibleVehicles()
      .find((row) => row.id === this.vehicleId);
  }

  vehicleLabel(): string {
    const car = this.vehicle();
    return car ? `${car.name} — ${car.plate}` : '—';
  }

  readonly report = (): MonthReport => {
    const vehicleId = this.vehicleId;
    const month = this.month;
    const inMonth = (date: string): boolean => date.slice(0, 7) === month;

    const trips = this.store
      .visibleTrips()
      .filter(
        (trip) =>
          trip.vehicleId === vehicleId &&
          trip.status === 'approved' &&
          inMonth(trip.date),
      )
      .sort((a, b) => a.date.localeCompare(b.date));

    // An expense belongs to a car through its trip: the model has no car column.
    const tripsById = new Map(
      this.store.visibleTrips().map((trip) => [trip.id, trip.vehicleId]),
    );
    const expenses = this.store
      .visibleExpenses()
      .filter(
        (expense) =>
          !!expense.tripId &&
          tripsById.get(expense.tripId) === vehicleId &&
          inMonth(expense.date),
      )
      .sort((a, b) => a.date.localeCompare(b.date));

    const approved = expenses.filter((expense) => expense.status === 'approved');
    const pending = expenses.filter((expense) => expense.status === 'pending');
    const revenue = trips.reduce((sum, trip) => sum + trip.price, 0);
    const commission = trips.reduce((sum, trip) => sum + trip.commission, 0);
    const approvedTotal = approved.reduce(
      (sum, expense) => sum + expense.amount,
      0,
    );

    return {
      trips,
      expenses,
      tripCount: trips.length,
      revenue,
      commission,
      expenseCount: approved.length,
      approvedTotal,
      pendingCount: pending.length,
      pendingTotal: pending.reduce((sum, expense) => sum + expense.amount, 0),
      driverCount: new Set(trips.map((trip) => trip.driverId)).size,
      net: revenue - approvedTotal - commission,
    };
  };

  statusLabel(status: Expense['status']): string {
    switch (status) {
      case 'approved':
        return 'معتمد';
      case 'pending':
        return 'بانتظار الموافقة';
      case 'rejected':
        return 'مرفوض';
      default:
        return status;
    }
  }

  /** المبلغ بالنص اللاتيني معزول LTR، والجنيه وراه في سياق عربي سليم. */
  money(value: number): string {
    const amount = value.toLocaleString('en-US', {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    });
    return `\u2066${amount}\u2069 ج.م`;
  }

  print(): void {
    window.print();
  }
}
