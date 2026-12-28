import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatCardModule } from '@angular/material/card';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatSelectModule } from '@angular/material/select';
import { ServerFleetService } from '../data/server-fleet.service';

/**
 * صافي دخل العربية من السيرفر: إيراد الرحلات المعتمدة ناقص العمولات والمصاريف
 * المعتمدة. الرحلة المستنية مراجعة مش بتزود الإيراد لحد ما تتاعمد.
 */
@Component({
  selector: 'app-server-vehicle-income',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatFormFieldModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">صافي دخل العربية</h1>
          <div class="page-sub">إيراد معتمد − عمولات − مصاريف معتمدة</div>
        </div>
        <mat-form-field appearance="outline" style="width:260px">
          <mat-label>العربية</mat-label>
          <mat-select [ngModel]="vehicleId()" (ngModelChange)="vehicleId.set($event)">
            @for (vehicle of fleet.vehicles(); track vehicle.id) {
              <mat-option [value]="vehicle.id">{{ vehicle.name }} — {{ vehicle.plate }}</mat-option>
            }
          </mat-select>
        </mat-form-field>
      </div>

      @if (!vehicleId()) {
        <mat-card class="card"><div class="state"><div class="state-title">اختار عربية</div></div></mat-card>
      } @else {
        <div class="grid" style="margin-bottom:20px">
          <mat-card class="stat"><div class="label">الإيراد</div><div class="value money">{{ money(income().revenue) }}</div></mat-card>
          <mat-card class="stat"><div class="label">العمولات</div><div class="value money">{{ money(income().commissions) }}</div></mat-card>
          <mat-card class="stat"><div class="label">المصاريف</div><div class="value money">{{ money(income().expenses) }}</div></mat-card>
          <mat-card class="stat"><div class="label">الصافي</div><div class="value money">{{ money(income().net) }}</div></mat-card>
          <mat-card class="stat"><div class="label">رحلات معتمدة</div><div class="value">{{ income().tripCount }}</div></mat-card>
          <mat-card class="stat"><div class="label">مسافة</div><div class="value money">{{ (income().distanceM / 1000).toFixed(1) }} كم</div></mat-card>
        </div>

        <mat-card class="card">
          <div style="padding:16px 16px 4px;font-weight:700">رحلات العربية</div>
          @for (trip of trips(); track trip.id) {
            <div class="line">
              <div>
                <div class="name ltr">{{ trip.number }}</div>
                <div class="muted">{{ trip.from || '—' }} ← {{ trip.to || '—' }} · {{ fleet.driverName(trip.driverId) }}</div>
              </div>
              <span class="spacer"></span>
              <div class="muted ltr">{{ dateOf(trip.startTime) }}</div>
              <span [class]="statusClass(trip.status)">{{ label(trip.status) }}</span>
              <div class="amount money">{{ money(trip.priceMinor) }}</div>
            </div>
          } @empty {
            <div class="state"><div class="state-title">مفيش رحلات على العربية دي</div></div>
          }
        </mat-card>
      }
    </div>
  `,
  styles: [
    `
      .line { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .line:last-child { border-bottom: none; }
      .name { font-weight: 600; }
      .spacer { flex: 1; }
      .amount { font-weight: 600; }
      .state { padding: 24px 16px; text-align: center; }
      .state-title { font-weight: 600; }
      @media (max-width: 760px) { .line { flex-wrap: wrap; gap: 6px 12px; } .line > div:first-child { flex: 1 1 100%; } }
    `,
  ],
})
export class ServerVehicleIncomeComponent {
  readonly fleet = inject(ServerFleetService);
  readonly vehicleId = signal<string>('');

  readonly income = computed(() => {
    const id = this.vehicleId();
    return id ? this.fleet.vehicleIncome(id) : { revenue: 0, commissions: 0, expenses: 0, net: 0, distanceM: 0, tripCount: 0 };
  });

  readonly trips = computed(() => {
    const id = this.vehicleId();
    return id ? this.fleet.tripsForVehicle(id) : [];
  });

  constructor() {
    void this.fleet.load().then(() => {
      const first = this.fleet.vehicles()[0];
      if (first) this.vehicleId.set(first.id);
    });
  }

  money(minor: number): string {
    return `${(minor / 100).toLocaleString('en-US', { maximumFractionDigits: 2 })} ج.م`;
  }

  dateOf(ms: number): string {
    const d = new Date(ms);
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}`;
  }

  label(status: string): string {
    const labels: Record<string, string> = {
      draft: 'مسودة',
      pending_review: 'مستنية مراجعة',
      approved: 'معتمدة',
      rejected: 'مرفوضة',
      cancelled: 'ملغية',
    };
    return labels[status] ?? status;
  }

  statusClass(status: string): string {
    if (status === 'approved') return 'chip ok';
    if (status === 'rejected') return 'chip bad';
    if (status === 'cancelled') return 'chip off';
    return 'chip wait';
  }
}
