import { Component, computed, inject, signal } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatSelectModule } from '@angular/material/select';
import { FormsModule } from '@angular/forms';
import { ServerFleetService, LedgerTotals } from '../data/server-fleet.service';

/**
 * كشف حساب السواق من السيرفر: رحلاته ومصاريفه بحالتها، ورصيده من الدفتر.
 * المصروف المرفوض بيظهر بسببه، والرحلة المستنية مراجعة مش بتحسب عمولة.
 */
@Component({
  selector: 'app-server-statement',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">كشف حساب السواق</h1>
          <div class="page-sub">كل رحلة وكل مصروف بحالته، والرصيد من دفتر الحركات</div>
        </div>
        <mat-form-field appearance="outline" style="width:220px">
          <mat-label>السواق</mat-label>
          <mat-select [ngModel]="driverId()" (ngModelChange)="pick($event)">
            @for (driver of fleet.drivers(); track driver.id) {
              <mat-option [value]="driver.id">{{ driver.name }}</mat-option>
            }
          </mat-select>
        </mat-form-field>
      </div>

      @if (error()) { <div class="alert err" role="alert">{{ error() }}</div> }

      @if (!driverId()) {
        <mat-card class="card"><div class="state"><div class="state-title">اختار سواق</div></div></mat-card>
      } @else {
        <div class="grid" style="margin-bottom:20px">
          <mat-card class="stat"><div class="label">الرصيد</div><div class="value money">{{ money(totals()?.net ?? 0) }}</div></mat-card>
          <mat-card class="stat"><div class="label">عمولات</div><div class="value money">{{ money(totals()?.commission ?? 0) }}</div></mat-card>
          <mat-card class="stat"><div class="label">دفعات</div><div class="value money">{{ money(totals()?.payment ?? 0) }}</div></mat-card>
          <mat-card class="stat"><div class="label">سلف وخصومات</div><div class="value money">{{ money((totals()?.advance ?? 0) + (totals()?.deduction ?? 0)) }}</div></mat-card>
        </div>

        <mat-card class="card" style="margin-bottom:18px">
          <div style="padding:16px 16px 4px;font-weight:700">الرحلات</div>
          @for (trip of trips(); track trip.id) {
            <div class="line">
              <div>
                <div class="name ltr">{{ trip.number }}</div>
                <div class="muted">{{ trip.from || '—' }} ← {{ trip.to || '—' }}</div>
              </div>
              <span class="spacer"></span>
              <div class="muted ltr">{{ dateOf(trip.startTime) }}</div>
              <span [class]="statusClass(trip.status)">{{ tripLabel(trip.status) }}</span>
              <div class="muted money">{{ money(trip.priceMinor) }}</div>
              <div class="amount money">{{ money(trip.commissionMinor ?? 0) }}</div>
            </div>
          } @empty {
            <div class="state"><div class="state-title">مفيش رحلات للسواق ده</div></div>
          }
        </mat-card>

        <mat-card class="card">
          <div style="padding:16px 16px 4px;font-weight:700">المصاريف</div>
          @for (expense of expenses(); track expense.id) {
            <div class="line">
              <div>
                <div class="name">{{ categoryLabel(expense.category) }}</div>
                <div class="muted">{{ expense.description || 'بدون وصف' }}</div>
                @if (expense.rejectionReason) { <div class="reason">سبب الرفض: {{ expense.rejectionReason }}</div> }
              </div>
              <span class="spacer"></span>
              <div class="muted ltr">{{ dateOf(expense.expenseDate) }}</div>
              <span [class]="statusClass(expense.approvalStatus)">{{ expenseLabel(expense.approvalStatus) }}</span>
              <div class="amount money">{{ money(expense.amountMinor) }}</div>
            </div>
          } @empty {
            <div class="state"><div class="state-title">مفيش مصاريف للسواق ده</div></div>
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
      .reason { margin-top: 4px; font-size: 12px; color: #8a1f1f; }
      .alert { margin: 0 0 12px; padding: 10px 12px; border-radius: 8px; font-size: 13px; background: #fdecec; color: #8a1f1f; }
      .state { padding: 24px 16px; text-align: center; }
      .state-title { font-weight: 600; }
      @media (max-width: 760px) { .line { flex-wrap: wrap; gap: 6px 12px; } .line > div:first-child { flex: 1 1 100%; } }
    `,
  ],
})
export class ServerStatementComponent {
  readonly fleet = inject(ServerFleetService);

  readonly driverId = signal<string>('');
  readonly totals = signal<LedgerTotals | null>(null);
  readonly error = signal('');

  readonly trips = computed(() => {
    const id = this.driverId();
    return id ? this.fleet.tripsForDriver(id) : [];
  });

  readonly expenses = computed(() => {
    const id = this.driverId();
    return id ? this.fleet.expensesForDriver(id) : [];
  });

  constructor() {
    void this.fleet.load().then(() => {
      const first = this.fleet.drivers()[0];
      if (first) void this.pick(first.id);
    });
  }

  async pick(driverId: string): Promise<void> {
    this.driverId.set(driverId);
    this.error.set('');
    const ledger = await this.fleet.ledger(driverId);
    if (!ledger) {
      this.error.set('مش قادرين نقرأ كشف الحساب.');
      this.totals.set(null);
      return;
    }
    this.totals.set(ledger.totals);
  }

  money(minor: number): string {
    return `${(minor / 100).toLocaleString('en-US', { maximumFractionDigits: 2 })} ج.م`;
  }

  dateOf(ms: number): string {
    const d = new Date(ms);
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}`;
  }

  tripLabel(status: string): string {
    const labels: Record<string, string> = {
      draft: 'مسودة',
      pending_review: 'مستنية مراجعة',
      approved: 'معتمدة',
      rejected: 'مرفوضة',
      cancelled: 'ملغية',
    };
    return labels[status] ?? status;
  }

  expenseLabel(status: string): string {
    return status === 'approved' ? 'معتمد' : status === 'rejected' ? 'مرفوض' : 'مستني مراجعة';
  }

  categoryLabel(category: string): string {
    const labels: Record<string, string> = {
      fuel: 'سولار',
      road_card: 'كارت طريق',
      tolls: 'رسوم طريق',
      maintenance: 'صيانة',
      food: 'أكل',
      accommodation: 'مبيت',
      other: 'أخرى',
    };
    return labels[category] ?? category;
  }

  statusClass(status: string): string {
    if (status === 'approved') return 'chip ok';
    if (status === 'rejected') return 'chip bad';
    if (status === 'cancelled') return 'chip off';
    return 'chip wait';
  }
}
