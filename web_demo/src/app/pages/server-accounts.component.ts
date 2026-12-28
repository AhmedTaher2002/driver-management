import { Component, computed, inject, signal } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { ServerFleetService, LedgerRow, LedgerTotals } from '../data/server-fleet.service';

const TYPE_LABEL: Record<string, string> = {
  commission: 'عمولة',
  payment: 'دفعة',
  advance: 'سلفة',
  deduction: 'خصم',
  bonus: 'حافز',
};

/**
 * الحسابات من السيرفر: رصيد كل سواق من الدفتر الثابت، والحركات اللي عملت الرصيد.
 * الدفتر مايتعدلش، فالشاشة بتقرأه بس — التسجيل نفسه من شاشة السواق والاعتماد.
 */
@Component({
  selector: 'app-server-accounts',
  standalone: true,
  imports: [MatCardModule, MatButtonModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">الحسابات</h1>
          <div class="page-sub">رصيد كل سواق من دفتر الحركات على السيرفر — عمولات ودفعات وسلف وخصومات</div>
        </div>
        <button mat-stroked-button (click)="reload()" [disabled]="loading()">تحديث</button>
      </div>

      @if (error()) { <div class="alert err" role="alert">{{ error() }}</div> }

      @if (loading()) {
        <div class="grid">@for (row of [1, 2, 3]; track row) { <mat-card class="stat"><div class="skeleton"></div></mat-card> }</div>
      } @else {
        <div class="grid" style="margin-bottom:20px">
          @for (driver of fleet.drivers(); track driver.id) {
            <mat-card class="stat clickable" [style.outline]="selected() === driver.id ? '2px solid var(--navy)' : 'none'" (click)="select(driver.id)">
              <div class="label">{{ driver.name }}</div>
              <div class="value money">{{ money(totals()[driver.id]?.net ?? 0) }}</div>
              <div class="muted">عمولات <span class="money">{{ money(totals()[driver.id]?.commission ?? 0) }}</span></div>
            </mat-card>
          } @empty {
            <mat-card class="stat"><div class="label">مفيش سواقين لسه</div></mat-card>
          }
        </div>

        @if (selected()) {
          <mat-card class="card">
            <div style="padding:16px 16px 4px;font-weight:700">حركات {{ fleet.driverName(selected()) }}</div>
            @for (row of rows(); track row.id) {
              <div class="line">
                <div>
                  <div class="name">{{ typeLabel(row.type) }}</div>
                  <div class="muted">{{ row.note || 'بدون ملاحظة' }}</div>
                </div>
                <span class="spacer"></span>
                <div class="muted ltr">{{ dateOf(row.occurredAt) }}</div>
                <span [class]="statusClass(row.status)">{{ statusLabel(row.status) }}</span>
                <div class="amount money">{{ money(row.amountMinor) }}</div>
              </div>
            } @empty {
              <div class="state">
                <div class="state-title">مفيش حركات على السواق ده</div>
                <div class="muted">العمولة بتتكتب أول ما رحلة تتاعمد.</div>
              </div>
            }
          </mat-card>
        }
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
      .state-title { font-weight: 600; margin-bottom: 4px; }
      .skeleton { display: block; height: 32px; border-radius: 8px; background: linear-gradient(90deg, #eee, #f6f6f6, #eee); }
      .clickable { cursor: pointer; }
      @media (max-width: 700px) { .line { flex-wrap: wrap; gap: 6px 12px; } }
    `,
  ],
})
export class ServerAccountsComponent {
  readonly fleet = inject(ServerFleetService);
  readonly loading = this.fleet.loading;
  readonly error = this.fleet.error;

  readonly selected = signal<string>('');
  readonly totals = signal<Record<string, LedgerTotals>>({});
  readonly rows = signal<LedgerRow[]>([]);

  private readonly loadedOnce = computed(() => this.fleet.loaded());

  constructor() {
    // أول ما السواقين يوصلوا، بنجيب رصيد كل واحد من الدفتر.
    queueMicrotask(() => void this.loadTotals());
  }

  async loadTotals(): Promise<void> {
    await this.fleet.load();
    const totals: Record<string, LedgerTotals> = {};
    await Promise.all(
      this.fleet.drivers().map(async (driver) => {
        const ledger = await this.fleet.ledger(driver.id);
        if (ledger) totals[driver.id] = ledger.totals;
      }),
    );
    this.totals.set(totals);
    if (!this.selected() && this.fleet.drivers().length) void this.select(this.fleet.drivers()[0].id);
  }

  async select(driverId: string): Promise<void> {
    this.selected.set(driverId);
    const ledger = await this.fleet.ledger(driverId);
    this.rows.set(ledger?.rows ?? []);
    if (ledger) this.totals.update((current) => ({ ...current, [driverId]: ledger.totals }));
  }

  reload(): void {
    void this.fleet.load(true).then(() => this.loadTotals());
  }

  typeLabel(type: string): string {
    return TYPE_LABEL[type] ?? type;
  }

  statusLabel(status: string): string {
    return status === 'approved' ? 'معتمد' : status === 'rejected' ? 'مرفوض' : 'معلق';
  }

  statusClass(status: string): string {
    return status === 'approved' ? 'chip ok' : status === 'rejected' ? 'chip bad' : 'chip wait';
  }

  money(minor: number): string {
    return `${(minor / 100).toLocaleString('en-US', { maximumFractionDigits: 2 })} ج.م`;
  }

  dateOf(ms: number): string {
    const d = new Date(ms);
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}`;
  }
}
