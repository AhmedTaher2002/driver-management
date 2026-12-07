import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatButtonModule } from '@angular/material/button';
import { MatCardModule } from '@angular/material/card';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatIconModule } from '@angular/material/icon';
import { MatInputModule } from '@angular/material/input';
import { MatSelectModule } from '@angular/material/select';
import { StoreService } from '../data/store.service';
import { Expense, LedgerEntry, Trip } from '../data/models';

interface StatementDay {  date: string;
  trips: Trip[];
  expenses: Expense[];
  entries: LedgerEntry[];
  commission: number;
  tripsTotal: number;
  expensesTotal: number;
  bonuses: number;
  advances: number;
  deductions: number;
  payments: number;
  net: number;
}

type Detail =
  | { kind: 'trip'; trip: Trip }
  | { kind: 'expense'; expense: Expense }
  | { kind: 'entry'; entry: LedgerEntry };

/** كشف حساب السواق: رحلات ومصاريف وحركات الدفتر، يوم بيوم، بحساب ظاهر. */
@Component({
  selector: 'app-driver-statement',
  standalone: true,
  imports: [
    FormsModule,
    MatCardModule,
    MatButtonModule,
    MatFormFieldModule,
    MatInputModule,
    MatSelectModule,
    MatIconModule,
  ],
  template: `
    <div class="page statement-page">
      <div class="page-head no-print">
        <div>
          <h1 class="page-title">كشف حساب السواق</h1>
          <div class="page-sub">
            رحلات ومصاريف وحركات الدفتر يوم بيوم، والحساب مكشوف عشان تراجعه قبل التسوية
          </div>
        </div>
        <div class="head-actions">
          <button mat-stroked-button (click)="print()">
            <mat-icon>print</mat-icon> طباعة / PDF
          </button>
        </div>
      </div>

      <mat-card class="card no-print" style="margin-bottom:16px">
        <div class="form-row">
          <mat-form-field appearance="outline">
            <mat-label>السواق</mat-label>
            <mat-select [(ngModel)]="driverId">
              @for (driver of store.visibleDrivers(); track driver.id) {
                <mat-option [value]="driver.id">{{ driver.name }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>العربية</mat-label>
            <mat-select [(ngModel)]="vehicleId">
              <mat-option value="">كل العربيات</mat-option>
              @for (vehicle of store.visibleVehicles(); track vehicle.id) {
                <mat-option [value]="vehicle.id">{{ vehicle.plate }} — {{ vehicle.name }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>من</mat-label>
            <input matInput type="date" [(ngModel)]="from" />
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>إلى</mat-label>
            <input matInput type="date" [(ngModel)]="to" />
          </mat-form-field>
        </div>
      </mat-card>

      <div class="print-head">
        <div class="print-title">كشف حساب السواق</div>
        <div>السواق: {{ driverName() }}</div>
        <div>العربية: {{ vehicleName() }}</div>
        <div>من {{ from() }} إلى {{ to() }}</div>
      </div>

      @if (!driverId()) {
        <mat-card class="card">
          <p>اختار سواق عشان يظهر كشف حسابه.</p>
        </mat-card>
      } @else if (days().length === 0) {
        <mat-card class="card">
          <p>مفيش حركة للسواق ده في الفترة المختارة.</p>
        </mat-card>
      } @else {
        <mat-card class="card">
          <div class="filter-bar">
            <button
              mat-stroked-button
              [class.active]="settlementFilter() === 'all'"
              (click)="settlementFilter.set('all')"
            >
              الكل
            </button>
            <button
              mat-stroked-button
              [class.active]="settlementFilter() === 'settled'"
              (click)="settlementFilter.set('settled')"
            >
              محسوب
            </button>
            <button
              mat-stroked-button
              [class.active]="settlementFilter() === 'open'"
              (click)="settlementFilter.set('open')"
            >
              غير محسوب
            </button>
            <button mat-button (click)="historyOpen.set(true)">سجل الحساب</button>
          </div>
          <div class="total-row">
            <span>تم الحساب ({{ settledTotals().count }})</span>
            <strong>{{ money(settledTotals().total) }}</strong>
          </div>
          <div class="total-row">
            <span>غير محسوب ({{ openTotals().count }})</span>
            <strong>{{ money(openTotals().total) }}</strong>
          </div>
        </mat-card>

        @if (filteredDays().length === 0) {
          <mat-card class="card">
            <p>مفيش بنود مطابقة للفلتر المختار.</p>
          </mat-card>
        }

        @for (day of filteredDays(); track day.date) {
          <mat-card class="card day-card">
            <div class="day-head">
              <strong>{{ day.date }}</strong>
              <span class="day-net">صافي اليوم: {{ money(day.net) }}</span>
            </div>

            @if (day.trips.length) {
              <div class="section-label">الرحلات ({{ day.trips.length }})</div>
              <table class="stmt-table">
                <thead>
                  <tr>
                    <th>الرحلة</th>
                    <th>الوقت</th>
                    <th>سعر الرحلة</th>
                    <th>العمولة</th>
                    <th>الحساب</th>
                  </tr>
                </thead>
                <tbody>
                  @for (trip of day.trips; track trip.id) {
                    <tr class="row-click" (click)="detail.set({ kind: 'trip', trip })">
                      <td>{{ trip.number }}</td>
                      <td>{{ trip.date.slice(11) }}</td>
                      <td>{{ money(trip.price) }}</td>
                      <td class="strong">{{ money(trip.commission) }}</td>
                      <td>
                        <button
                          class="settle-btn"
                          [class.on]="isSettled('trip', trip.id)"
                          (click)="$event.stopPropagation(); toggleSettled('trip', trip.id, 'رحلة ' + trip.number)"
                          [title]="isSettled('trip', trip.id) ? 'تم الحساب على هذا البند' : 'تعليم كتم الحساب'"
                        >
                          {{ isSettled('trip', trip.id) ? '✓ تم الحساب' : '○ تعليم' }}
                        </button>
                      </td>
                    </tr>
                  }
                </tbody>
              </table>
            }

            @if (day.expenses.length) {
              <div class="section-label">المصاريف ({{ day.expenses.length }})</div>
              <table class="stmt-table">
                <thead>
                  <tr>
                    <th>الصورة</th>
                    <th>المصروف</th>
                    <th>المبلغ</th>
                    <th>الحالة</th>
                    <th>الحساب</th>
                  </tr>
                </thead>
                <tbody>
                  @for (expense of day.expenses; track expense.id) {
                    <tr class="row-click" (click)="detail.set({ kind: 'expense', expense })">
                      <td>
                        @if (expense.photo) {
                          <button class="photo-thumb" (click)="openPhoto(expense)">
                            <img src="receipt.svg" alt="صورة المصروف" />
                          </button>
                        } @else {
                          <span class="muted">من غير صورة</span>
                        }
                      </td>
                      <td>{{ expense.note || expense.category }}</td>
                      <td class="strong">{{ money(expense.amount) }}</td>
                      <td>
                        @if (expense.status === 'approved') {
                          معتمد
                        } @else {
                          <span class="pending">بانتظار الموافقة</span>
                        }
                      </td>
                      <td>
                        <button
                          class="settle-btn"
                          [class.on]="isSettled('expense', expense.id)"
                          (click)="$event.stopPropagation(); toggleSettled('expense', expense.id, 'مصروف ' + (expense.note || expense.category))"
                        >
                          {{ isSettled('expense', expense.id) ? '✓ تم الحساب' : '○ تعليم' }}
                        </button>
                      </td>
                    </tr>
                  }
                </tbody>
              </table>
            }

            @if (day.entries.length) {
              <div class="section-label">حركات الدفتر</div>
              <table class="stmt-table">
                <thead>
                  <tr>
                    <th>الحركة</th>
                    <th>المبلغ</th>
                    <th>الحساب</th>
                  </tr>
                </thead>
                <tbody>
                  @for (entry of day.entries; track entry.id) {
                    <tr class="row-click" (click)="detail.set({ kind: 'entry', entry })">
                      <td>{{ ledgerLabel(entry.type) }}</td>
                      <td>{{ money(entry.amount) }}</td>
                      <td>
                        <button
                          class="settle-btn"
                          [class.on]="isSettled('entry', entry.id)"
                          (click)="$event.stopPropagation(); toggleSettled('entry', entry.id, ledgerLabel(entry.type) + ' ' + entry.date)"
                        >
                          {{ isSettled('entry', entry.id) ? '✓ تم الحساب' : '○ تعليم' }}
                        </button>
                      </td>
                    </tr>
                  }
                </tbody>
              </table>
            }
          </mat-card>
        }

        <mat-card class="card totals-card">
          <div class="section-label">إجمالي الفترة</div>
          <div class="total-row"><span>عدد الرحلات</span><strong>{{ totals().tripCount }}</strong></div>
          <div class="total-row"><span>إجمالي سعر الرحلات</span><strong>{{ money(totals().tripsTotal) }}</strong></div>
          <div class="total-row"><span>عمولات الرحلات المعتمدة</span><strong>{{ money(totals().commission) }}</strong></div>
          <div class="total-row"><span>مكافآت</span><strong>{{ money(totals().bonuses) }}</strong></div>
          <div class="total-row"><span>مصاريف دفعها السواق (معتمدة)</span><strong>{{ money(totals().expensesTotal) }}</strong></div>
          @if (totals().expensesPending > 0) {
            <div class="total-row muted"><span>مصاريف بانتظار الموافقة (غير محسوبة)</span><strong>{{ money(totals().expensesPending) }}</strong></div>
          }
          <div class="total-row"><span>سلف</span><strong>− {{ money(totals().advances) }}</strong></div>
          <div class="total-row"><span>خصومات</span><strong>− {{ money(totals().deductions) }}</strong></div>
          <div class="total-row"><span>مدفوعات استلمها</span><strong>− {{ money(totals().payments) }}</strong></div>
          <div class="total-row grand"><span>صافي الفترة</span><strong>{{ money(totals().net) }}</strong></div>
          <div class="owed" [class.owed-owner]="totals().net < 0">
            {{ totals().net >= 0 ? 'المالك مدين للسواق بالمبلغ ده' : 'السواق مدين للمالك بالمبلغ ده' }}
          </div>
          <p class="note">
            الصافي = عمولات الرحلات + مكافآت + مصاريف معتمدة دفعها السواق − سلف − خصومات − مدفوعات.
            المصاريف لسه مش قيود في الدفتر، فالرصيد الدفتري مش شاملها.
          </p>
        </mat-card>
      }
    </div>

    @if (photo(); as current) {
      <div class="lightbox" (click)="photo.set(null)">
        <div class="lightbox-inner" (click)="$event.stopPropagation()">
          <img src="receipt.svg" alt="صورة المصروف" />
          <div class="lightbox-caption">
            {{ current.photo?.name }} — متصورة {{ current.photo?.capturedAt }}
          </div>
          <button mat-flat-button color="primary" (click)="photo.set(null)">إغلاق</button>
        </div>
      </div>
    }

    @if (detail(); as d) {
      <div class="lightbox" (click)="detail.set(null)">
        <div class="lightbox-inner detail-card" (click)="$event.stopPropagation()">
          @switch (d.kind) {
            @case ('trip') {
              <h3>تفاصيل الرحلة {{ d.trip.number }}</h3>
              <div class="detail-grid">
                <span>الخط</span><strong>{{ d.trip.from }} ← {{ d.trip.to }}</strong>
                <span>الوقت</span><strong>{{ d.trip.date }}</strong>
                <span>المسافة</span><strong>{{ d.trip.distanceKm }} كم</strong>
                <span>سعر الرحلة</span><strong>{{ money(d.trip.price) }}</strong>
                <span>العمولة</span><strong>{{ money(d.trip.commission) }}</strong>
                <span>السواق</span><strong>{{ driverNameFor(d.trip.driverId) }}</strong>
                <span>الحالة</span><strong>{{ d.trip.status === 'approved' ? 'معتمدة' : d.trip.status === 'pending' ? 'بانتظار الاعتماد' : 'مرفوضة' }}</strong>
                <span>المصدر</span><strong>{{ d.trip.source }}</strong>
              </div>
            }
            @case ('expense') {
              <h3>تفاصيل المصروف</h3>
              <div class="detail-grid">
                <span>النوع</span><strong>{{ d.expense.category }}</strong>
                <span>المبلغ</span><strong>{{ money(d.expense.amount) }}</strong>
                <span>التاريخ</span><strong>{{ d.expense.date }}</strong>
                <span>الملاحظة</span><strong>{{ d.expense.note || '—' }}</strong>
                <span>الحالة</span><strong>{{ d.expense.status === 'approved' ? 'معتمد' : d.expense.status === 'pending' ? 'بانتظار الموافقة' : 'مرفوض' }}</strong>
                <span>الصورة</span><strong>{{ d.expense.photo ? d.expense.photo.name + ' — متصورة ' + d.expense.photo.capturedAt : 'من غير صورة' }}</strong>
              </div>
              @if (d.expense.photo) {
                <img class="detail-photo" src="receipt.svg" alt="صورة المصروف" />
              }
            }
            @case ('entry') {
              <h3>حركة دفتر</h3>
              <div class="detail-grid">
                <span>النوع</span><strong>{{ ledgerLabel(d.entry.type) }}</strong>
                <span>المبلغ</span><strong>{{ money(d.entry.amount) }}</strong>
                <span>التاريخ</span><strong>{{ d.entry.date }}</strong>
                <span>الملاحظة</span><strong>{{ d.entry.note || '—' }}</strong>
                <span>الحالة</span><strong>{{ d.entry.status === 'approved' ? 'معتمد' : d.entry.status === 'pending' ? 'بانتظار الموافقة' : 'مرفوض' }}</strong>
              </div>
            }
          }
          <button mat-flat-button color="primary" (click)="detail.set(null)">إغلاق</button>
        </div>
      </div>
    }

    @if (historyOpen()) {
      <div class="lightbox" (click)="historyOpen.set(false)">
        <div class="lightbox-inner detail-card" (click)="$event.stopPropagation()">
          <h3>سجل الحساب</h3>
          @if (settlementLog().length === 0) {
            <p>مفيش أي تعليم أو إلغاء تعليم لسه.</p>
          } @else {
            <table class="stmt-table">
              <thead>
                <tr>
                  <th>البند</th>
                  <th>الإجراء</th>
                  <th>الوقت</th>
                </tr>
              </thead>
              <tbody>
                @for (row of settlementLog(); track row.at + row.key + row.action) {
                  <tr>
                    <td>{{ row.label }}</td>
                    <td>{{ row.action === 'settled' ? 'تم الحساب' : 'إلغاء الحساب' }}</td>
                    <td>{{ row.at }}</td>
                  </tr>
                }
              </tbody>
            </table>
          }
          <button mat-flat-button color="primary" (click)="historyOpen.set(false)">إغلاق</button>
        </div>
      </div>
    }
  `,
  styles: [
    `
      .day-card {
        margin-bottom: 14px;
      }
      .filter-bar {
        display: flex;
        flex-wrap: wrap;
        gap: 8px;
        align-items: center;
        margin-bottom: 10px;
      }
      .filter-bar .active {
        background: #e8f0fe;
        border-color: #1a73e8;
      }
      .settle-btn {
        border: 1px solid #bbb;
        background: #fff;
        border-radius: 12px;
        padding: 2px 8px;
        font-size: 11px;
        cursor: pointer;
      }
      .settle-btn.on {
        border-color: #1e8e3e;
        color: #1e8e3e;
        background: #e6f4ea;
      }
      .day-head {
        display: flex;
        justify-content: space-between;
        align-items: center;
        margin-bottom: 8px;
      }
      .day-net {
        font-weight: 700;
      }
      .section-label {
        font-size: 12px;
        color: #666;
        margin: 10px 0 6px;
      }
      .day-card,
      .totals-card {
        display: block;
        width: 100%;
      }
      .stmt-table {
        display: table !important;
        width: 100% !important;
        min-width: 100%;
        table-layout: fixed;
        border-collapse: collapse;
        font-size: 13px;
      }
      .stmt-table th,
      .stmt-table td {
        border: 1px solid #e3e3e3;
        padding: 6px 8px;
        text-align: right;
      }
      .stmt-table th {
        background: #f6f6f6;
        font-weight: 600;
      }
      .strong {
        font-weight: 700;
      }
      .muted {
        color: #888;
        font-size: 12px;
      }
      .pending {
        color: #b3261e;
        font-size: 12px;
      }
      .photo-thumb {
        border: none;
        background: none;
        padding: 0;
        cursor: pointer;
      }
      .photo-thumb img {
        width: 44px;
        height: 44px;
        object-fit: cover;
        border-radius: 6px;
        display: block;
      }
      .row-click {
        cursor: pointer;
      }
      .row-click:hover {
        background: #f3f6fa;
      }
      .detail-card {
        width: min(520px, 92vw) !important;
        max-width: 92vw !important;
        box-sizing: border-box;
      }
      .detail-card h3 {
        margin: 0 0 8px;
        font-size: 16px;
        text-align: center;
      }
      .detail-grid {
        display: grid !important;
        grid-template-columns: 110px 1fr !important;
        gap: 6px 14px;
        width: 100%;
        font-size: 13px;
        text-align: right;
      }
      .detail-grid span {
        color: #666;
      }
      .detail-photo {
        max-width: 220px;
        border-radius: 8px;
        margin-top: 8px;
      }
      .total-row {
        display: flex;
        justify-content: space-between;
        padding: 4px 0;
        font-size: 13px;
      }
      .total-row.grand {
        border-top: 1px solid #ddd;
        margin-top: 6px;
        padding-top: 8px;
        font-size: 15px;
      }
      .owed {
        margin-top: 8px;
        font-weight: 700;
        color: #1b5e20;
      }
      .owed-owner {
        color: #b3261e;
      }
      .note {
        font-size: 11px;
        color: #777;
        margin-top: 8px;
      }
      .print-head {
        display: none;
      }
      .lightbox {
        position: fixed;
        inset: 0;
        background: rgba(0, 0, 0, 0.8);
        display: flex;
        align-items: center;
        justify-content: center;
        z-index: 50;
      }
      .lightbox-inner {
        background: #fff;
        border-radius: 12px;
        padding: 12px;
        max-width: 90vw;
        max-height: 90vh;
        display: flex;
        flex-direction: column;
        gap: 8px;
        align-items: center;
      }
      .lightbox-inner img {
        max-width: 80vw;
        max-height: 70vh;
      }
      .lightbox-caption {
        font-size: 12px;
        color: #555;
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
        .day-card,
        .totals-card {
          box-shadow: none !important;
          border: 1px solid #ccc;
          break-inside: avoid;
        }
      }
    `,
  ],
})
export class DriverStatementComponent {
  readonly store = inject(StoreService);

  readonly driverId = signal(this.store.visibleDrivers()[0]?.id ?? '');
  readonly vehicleId = signal('');
  readonly from = signal(this.monthStart());
  readonly to = signal(this.monthEnd());
  readonly photo = signal<Expense | null>(null);
  readonly detail = signal<Detail | null>(null);

  /** Which lines the statement shows: everything, marked, or still open. */
  readonly settlementFilter = signal<'all' | 'settled' | 'open'>('all');
  readonly historyOpen = signal(false);

  /**
   * Lines marked as accounted for ("تم الحساب على هذا البند"), keyed by
   * driver + line, kept in browser storage so the mark survives a reload.
   */
  readonly settled = signal<Set<string>>(this.loadSettled());

  /** Every mark and un-mark, newest first. */
  readonly settlementLog = signal<
    { key: string; label: string; action: 'settled' | 'unsettled'; at: string }[]
  >(this.loadLog());

  private lineKey(kind: 'trip' | 'expense' | 'entry', id: string): string {
    return `${this.driverId()}:${kind}:${id}`;
  }

  isSettled(kind: 'trip' | 'expense' | 'entry', id: string): boolean {
    return this.settled().has(this.lineKey(kind, id));
  }

  toggleSettled(
    kind: 'trip' | 'expense' | 'entry',
    id: string,
    label: string,
  ): void {
    const key = this.lineKey(kind, id);
    const next = new Set(this.settled());
    const action: 'settled' | 'unsettled' = next.has(key)
      ? 'unsettled'
      : 'settled';
    if (action === 'settled') {
      next.add(key);
    } else {
      next.delete(key);
    }
    this.settled.set(next);
    const log = [
      { key, label, action, at: new Date().toLocaleString('en-GB') },
      ...this.settlementLog(),
    ].slice(0, 200);
    this.settlementLog.set(log);
    this.persist();
  }

  private loadSettled(): Set<string> {
    try {
      const raw = localStorage.getItem('fleet.statement.settled');
      return new Set<string>(raw ? (JSON.parse(raw) as string[]) : []);
    } catch {
      return new Set<string>();
    }
  }

  private loadLog(): { key: string; label: string; action: 'settled' | 'unsettled'; at: string }[] {
    try {
      const raw = localStorage.getItem('fleet.statement.log');
      return raw ? JSON.parse(raw) : [];
    } catch {
      return [];
    }
  }

  private persist(): void {
    try {
      localStorage.setItem(
        'fleet.statement.settled',
        JSON.stringify([...this.settled()]),
      );
      localStorage.setItem('fleet.statement.log', JSON.stringify(this.settlementLog()));
    } catch {
      // Private mode: the marks still work for this session.
    }
  }

  /** The statement days with the lines the current filter keeps. */
  readonly filteredDays = computed<StatementDay[]>(() => {
    const filter = this.settlementFilter();
    const marked = this.settled();
    const driver = this.driverId();
    const keep = (kind: 'trip' | 'expense' | 'entry', id: string): boolean => {
      const on = marked.has(`${driver}:${kind}:${id}`);
      if (filter === 'settled') return on;
      if (filter === 'open') return !on;
      return true;
    };
    return this.days()
      .map((day) => ({
        ...day,
        trips: day.trips.filter((trip) => keep('trip', trip.id)),
        expenses: day.expenses.filter((expense) => keep('expense', expense.id)),
        entries: day.entries.filter((entry) => keep('entry', entry.id)),
      }))
      .filter(
        (day) => day.trips.length + day.expenses.length + day.entries.length > 0,
      );
  });

  private settlementSplit(): { settled: { count: number; total: number }; open: { count: number; total: number } } {
    const marked = this.settled();
    const driver = this.driverId();
    const settled = { count: 0, total: 0 };
    const open = { count: 0, total: 0 };
    const add = (kind: 'trip' | 'expense' | 'entry', id: string, amount: number): void => {
      const bucket = marked.has(`${driver}:${kind}:${id}`) ? settled : open;
      bucket.count += 1;
      bucket.total += amount;
    };
    for (const day of this.days()) {
      for (const trip of day.trips) add('trip', trip.id, trip.commission);
      for (const expense of day.expenses) add('expense', expense.id, expense.amount);
      for (const entry of day.entries) add('entry', entry.id, entry.amount);
    }
    return { settled, open };
  }

  readonly settledTotals = computed(() => this.settlementSplit().settled);
  readonly openTotals = computed(() => this.settlementSplit().open);

  driverNameFor(id: string | null): string {
    if (!id) return '—';
    return this.store.drivers().find((row) => row.id === id)?.name ?? id;
  }

  private monthStart(): string {
    const now = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-01`;
  }

  private monthEnd(): string {
    const now = new Date();
    const last = new Date(now.getFullYear(), now.getMonth() + 1, 0);
    return `${last.getFullYear()}-${String(last.getMonth() + 1).padStart(2, '0')}-${String(last.getDate()).padStart(2, '0')}`;
  }

  driverName(): string {
    return this.store.visibleDrivers().find((row) => row.id === this.driverId())?.name ?? '—';
  }

  vehicleName(): string {
    const id = this.vehicleId();
    if (!id) return 'كل العربيات';
    const vehicle = this.store.visibleVehicles().find((row) => row.id === id);
    return vehicle ? `${vehicle.plate} — ${vehicle.name}` : '—';
  }

  private inPeriod(date: string): boolean {
    const day = date.slice(0, 10);
    return day >= this.from() && day <= this.to();
  }

  private vehicleMatches(vehicleId: string | null): boolean {
    const chosen = this.vehicleId();
    return !chosen || vehicleId === chosen;
  }

  readonly days = computed<StatementDay[]>(() => {
    const driverId = this.driverId();
    if (!driverId) return [];
    const trips = this.store
      .visibleTrips()
      .filter(
        (trip) =>
          trip.driverId === driverId &&
          trip.status === 'approved' &&
          this.inPeriod(trip.date) &&
          this.vehicleMatches(trip.vehicleId),
      );
    const expenses = this.store
      .visibleExpenses()
      .filter(
        (expense) =>
          expense.driverId === driverId &&
          this.inPeriod(expense.date) &&
          this.vehicleMatches(expense.tripId ? this.tripVehicle(expense.tripId) : null),
      );
    const entries = this.store
      .ledger()
      .filter(
        (entry) =>
          entry.driverId === driverId &&
          entry.status !== 'rejected' &&
          entry.type !== 'commission' &&
          this.inPeriod(entry.date),
      );

    const byDay = new Map<string, StatementDay>();
    const dayOf = (date: string): StatementDay => {
      const key = date.slice(0, 10);
      let day = byDay.get(key);
      if (!day) {
        day = {
          date: key,
          trips: [],
          expenses: [],
          entries: [],
          commission: 0,
          tripsTotal: 0,
          expensesTotal: 0,
          bonuses: 0,
          advances: 0,
          deductions: 0,
          payments: 0,
          net: 0,
        };
        byDay.set(key, day);
      }
      return day;
    };

    for (const trip of trips) {
      const day = dayOf(trip.date);
      day.trips.push(trip);
      day.tripsTotal += trip.price;
      day.commission += trip.commission;
    }
    for (const expense of expenses) {
      const day = dayOf(expense.date);
      day.expenses.push(expense);
      if (expense.status === 'approved') day.expensesTotal += expense.amount;
    }
    for (const entry of entries) {
      const day = dayOf(entry.date);
      day.entries.push(entry);
      const amount = Math.abs(entry.amount);
      if (entry.type === 'bonus') day.bonuses += amount;
      if (entry.type === 'advance') day.advances += amount;
      if (entry.type === 'deduction') day.deductions += amount;
      if (entry.type === 'payment') day.payments += amount;
    }
    for (const day of byDay.values()) {
      day.net = day.commission + day.bonuses + day.expensesTotal - day.advances - day.deductions - day.payments;
      day.trips.sort((a, b) => a.date.localeCompare(b.date));
    }
    return [...byDay.values()].sort((a, b) => a.date.localeCompare(b.date));
  });

  readonly totals = computed(() => {
    const days = this.days();
    const expensesPending = this.store
      .visibleExpenses()
      .filter(
        (expense) =>
          expense.driverId === this.driverId() &&
          expense.status === 'pending' &&
          this.inPeriod(expense.date) &&
          this.vehicleMatches(expense.tripId ? this.tripVehicle(expense.tripId) : null),
      )
      .reduce((sum, expense) => sum + expense.amount, 0);
    const sum = (pick: (day: StatementDay) => number) => days.reduce((total, day) => total + pick(day), 0);
    const commission = sum((day) => day.commission);
    const bonuses = sum((day) => day.bonuses);
    const expensesTotal = sum((day) => day.expensesTotal);
    const advances = sum((day) => day.advances);
    const deductions = sum((day) => day.deductions);
    const payments = sum((day) => day.payments);
    return {
      tripCount: days.reduce((total, day) => total + day.trips.length, 0),
      tripsTotal: sum((day) => day.tripsTotal),
      commission,
      bonuses,
      expensesTotal,
      expensesPending,
      advances,
      deductions,
      payments,
      net: commission + bonuses + expensesTotal - advances - deductions - payments,
    };
  });

  private tripVehicle(tripId: string): string | null {
    return this.store.visibleTrips().find((trip) => trip.id === tripId)?.vehicleId ?? null;
  }

  ledgerLabel(type: LedgerEntry['type']): string {
    switch (type) {
      case 'commission':
        return 'عمولة';
      case 'payment':
        return 'سداد';
      case 'advance':
        return 'سلفة';
      case 'deduction':
        return 'خصم';
      case 'bonus':
        return 'مكافأة';
      default:
        return type;
    }
  }

  money(value: number): string {
    return `${value.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 })} ج.م`;
  }

  openPhoto(expense: Expense): void {
    this.photo.set(expense);
  }

  print(): void {
    window.print();
  }
}
