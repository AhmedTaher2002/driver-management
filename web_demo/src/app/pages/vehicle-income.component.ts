import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatButtonModule } from '@angular/material/button';
import { MatCardModule } from '@angular/material/card';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatSelectModule } from '@angular/material/select';
import { StoreService } from '../data/store.service';

/** صافي دخل العربية في شهر: إيراد الرحلات المعتمدة − المصاريف − عمولات السواق. */
@Component({
  selector: 'app-vehicle-income',
  standalone: true,
  imports: [
    FormsModule,
    MatCardModule,
    MatButtonModule,
    MatFormFieldModule,
    MatSelectModule,
  ],
  template: `
    <div class="page">
    <div class="page-head print-hide">
      <h2>صافي دخل العربية</h2>
      <button mat-stroked-button color="primary" (click)="print()">
        طباعة / PDF
      </button>
    </div>

    <mat-card class="card print-hide">
      <div class="filters">
        <mat-form-field appearance="outline">
          <mat-label>العربية</mat-label>
          <mat-select
            [ngModel]="vehicleId()"
            (ngModelChange)="vehicleId.set($event)"
          >
            @for (vehicle of store.visibleVehicles(); track vehicle.id) {
              <mat-option [value]="vehicle.id">
                {{ vehicle.plate }} — {{ vehicle.name }}
              </mat-option>
            }
          </mat-select>
        </mat-form-field>

        <mat-form-field appearance="outline">
          <mat-label>الشهر</mat-label>
          <input
            matInput
            type="month"
            [ngModel]="month()"
            (ngModelChange)="month.set($event)"
          />
        </mat-form-field>
      </div>
    </mat-card>

    <mat-card class="card report">
      <div class="report-head">
        <strong>{{ vehicleName() }}</strong>
        <span>شهر {{ month() }}</span>
      </div>

      <div class="total-row">
        <span>إيراد الرحلات المعتمدة ({{ report().tripCount }})</span>
        <strong>{{ money(report().revenue) }}</strong>
      </div>
      <div class="total-row">
        <span>المصاريف المعتمدة ({{ report().expenseCount }})</span>
        <strong>- {{ money(report().expenses) }}</strong>
      </div>
      <div class="total-row">
        <span>عمولات السواق</span>
        <strong>- {{ money(report().commission) }}</strong>
      </div>
      <div class="total-row net">
        <span>صافي دخل العربية</span>
        <strong [class.negative]="report().net < 0">{{ money(report().net) }}</strong>
      </div>

      <p class="arithmetic">
        الحساب: {{ money(report().revenue) }} − {{ money(report().expenses) }} −
        {{ money(report().commission) }} = {{ money(report().net) }}
      </p>

      @if (report().pending > 0) {
        <p class="pending">
          مصاريف بانتظار الموافقة (مش داخلة في الصافي):
          {{ money(report().pending) }}
        </p>
      }

      @if (report().tripCount === 0 && report().expenseCount === 0) {
        <p class="muted">مفيش حركة للعربية دي في الشهر المختار.</p>
      }
    </mat-card>
    </div>
  `,
  styles: [
    `
      :host {
        display: block;
      }
      .page {
        max-width: 100%;
        margin: 0;
        padding-right: 250px;
        padding-left: 40px;
      }
      .total-row span {
        flex: 1 1 auto;
        min-width: 0;
      }
      .total-row strong {
        flex: 0 0 auto;
        white-space: nowrap;
        margin-inline-start: 16px;
      }
      .page-head {
        display: flex;
        justify-content: space-between;
        align-items: center;
        margin-bottom: 12px;
      }
      .page-head h2 {
        margin: 0;
        font-size: 18px;
      }
      .filters {
        display: flex;
        gap: 12px;
        flex-wrap: wrap;
      }
      .report-head {
        display: flex;
        justify-content: space-between;
        margin-bottom: 12px;
      }
      .total-row {
        display: flex;
        justify-content: space-between;
        padding: 5px 0;
        font-size: 13px;
      }
      .total-row.net {
        border-top: 1px solid #ccc;
        margin-top: 6px;
        padding-top: 10px;
        font-weight: 700;
      }
      .negative {
        color: #c5221f;
      }
      .arithmetic {
        font-size: 12px;
        margin-top: 10px;
        white-space: normal;
        overflow-wrap: anywhere;
      }
      .pending {
        font-size: 12px;
        color: #c5221f;
      }
      .muted {
        font-size: 12px;
        color: #666;
      }
      @media print {
        .print-hide {
          display: none !important;
        }
        .card {
          box-shadow: none !important;
          border: 1px solid #ccc;
        }
      }
    `,
  ],
})
export class VehicleIncomeComponent {
  readonly store = inject(StoreService);

  readonly vehicleId = signal(this.store.visibleVehicles()[0]?.id ?? '');
  readonly month = signal(this.currentMonth());

  private currentMonth(): string {
    const now = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
  }

  vehicleName(): string {
    const vehicle = this.store
      .visibleVehicles()
      .find((row) => row.id === this.vehicleId());
    return vehicle ? `${vehicle.plate} — ${vehicle.name}` : '—';
  }

  readonly report = computed(() => {
    const vehicleId = this.vehicleId();
    const month = this.month();
    const inMonth = (date: string): boolean => date.slice(0, 7) === month;

    const trips = this.store
      .visibleTrips()
      .filter(
        (trip) =>
          trip.vehicleId === vehicleId &&
          trip.status === 'approved' &&
          inMonth(trip.date),
      );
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
      );
    const approved = expenses.filter((expense) => expense.status === 'approved');
    const pending = expenses.filter((expense) => expense.status === 'pending');

    const revenue = trips.reduce((sum, trip) => sum + trip.price, 0);
    const commission = trips.reduce((sum, trip) => sum + trip.commission, 0);
    const expenseTotal = approved.reduce((sum, expense) => sum + expense.amount, 0);

    return {
      tripCount: trips.length,
      revenue,
      expenseCount: approved.length,
      expenses: expenseTotal,
      commission,
      pending: pending.reduce((sum, expense) => sum + expense.amount, 0),
      net: revenue - expenseTotal - commission,
    };
  });

  money(value: number): string {
    return `${value.toLocaleString('en-US', {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    })} ج.م`;
  }

  print(): void {
    window.print();
  }
}
