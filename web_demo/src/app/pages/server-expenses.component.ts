import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { MatSelectModule } from '@angular/material/select';
import { ServerService } from '../data/server.service';

interface ServerExpense {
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

interface ServerDriver {
  id: string;
  name: string;
}

interface ServerVehicle {
  id: string;
  name: string;
  plate: string;
}

type Filter = 'all' | 'pending' | 'approved' | 'rejected';

const CATEGORY_LABEL: Record<string, string> = {
  fuel: 'سولار',
  road_card: 'كارت طريق',
  tolls: 'رسوم طريق',
  maintenance: 'صيانة',
  food: 'أكل',
  accommodation: 'مبيت',
  other: 'أخرى',
};

const STATUS_LABEL: Record<string, string> = {
  pending: 'مستني مراجعة',
  approved: 'معتمد',
  rejected: 'مرفوض',
};

/**
 * المصاريف على السيرفر. نفس قاعدة الرحلات: القرار على السيرفر، والشاشة بتقرأ
 * الصف بعديه، ورفض المصروف مش بينفع من غير سبب.
 */
@Component({
  selector: 'app-server-expenses',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">المصاريف</h1>
          <div class="page-sub">كل مصروف على السيرفر: المعتمد بيحسب على صاحب العربية، والمرفوض بيفضل بسببه</div>
        </div>
        <button mat-stroked-button (click)="load()" [disabled]="loading()">تحديث</button>
      </div>

      <div class="filters">
        @for (option of filters; track option.value) {
          <button mat-stroked-button [class.selected]="filter() === option.value" (click)="filter.set(option.value)">
            {{ option.label }}
          </button>
        }
      </div>

      @if (error()) {
        <div class="alert err" role="alert">
          {{ error() }}
          <button mat-button (click)="load()">حاول تاني</button>
        </div>
      }

      <mat-card class="card" style="margin-bottom:18px">
        <div class="form-row">
          <mat-form-field appearance="outline">
            <mat-label>النوع</mat-label>
            <mat-select [(ngModel)]="category">
              @for (item of categories; track item.value) {
                <mat-option [value]="item.value">{{ item.label }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>العربية</mat-label>
            <mat-select [(ngModel)]="vehicleId">
              @for (vehicle of vehicles(); track vehicle.id) {
                <mat-option [value]="vehicle.id">{{ vehicle.name }} — {{ vehicle.plate }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>السواق</mat-label>
            <mat-select [(ngModel)]="driverId">
              <mat-option [value]="null">بدون سواق</mat-option>
              @for (driver of drivers(); track driver.id) {
                <mat-option [value]="driver.id">{{ driver.name }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline"><mat-label>المبلغ (جنيه)</mat-label><input matInput type="number" [(ngModel)]="amount" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>الوصف</mat-label><input matInput [(ngModel)]="description" /></mat-form-field>
          <button mat-flat-button color="primary" [disabled]="saving()" (click)="create()">
            {{ saving() ? 'بنحفظ…' : 'إضافة مصروف' }}
          </button>
        </div>
        @if (notice()) { <div class="alert ok" role="status">{{ notice() }}</div> }
      </mat-card>

      <mat-card class="card">
        @if (loading()) {
          @for (row of [1, 2, 3]; track row) {
            <div class="skeleton-row"><span class="skeleton"></span></div>
          }
        } @else {
          @for (expense of visible(); track expense.id) {
            <div class="expense-row">
              <div>
                <div class="expense-title">{{ categoryLabel(expense.category) }} · <span class="money">{{ money(expense.amountMinor) }}</span></div>
                <div class="muted">{{ expense.description || 'بدون وصف' }} · {{ driverName(expense.driverId) }}</div>
                @if (expense.rejectionReason) {
                  <div class="reason">سبب الرفض: {{ expense.rejectionReason }}</div>
                }
              </div>
              <div class="muted ltr">{{ dateOf(expense.expenseDate) }}</div>
              <span [class]="statusClass(expense.approvalStatus)">{{ statusLabel(expense.approvalStatus) }}</span>
              <div class="actions">
                @if (expense.approvalStatus !== 'approved') {
                  <button mat-flat-button color="primary" [disabled]="busy() === expense.id" (click)="review(expense, 'approve')">اعتماد</button>
                }
                @if (expense.approvalStatus !== 'rejected') {
                  <button mat-stroked-button [disabled]="busy() === expense.id" (click)="review(expense, 'reject')">رفض</button>
                }
              </div>
            </div>
          } @empty {
            <div class="state">
              <div class="state-title">مفيش مصاريف في الفلتر ده</div>
              <div class="muted">أضف مصروف من الفورم فوق، أو غيّر الفلتر.</div>
            </div>
          }
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .filters { display: flex; gap: 8px; margin-bottom: 14px; flex-wrap: wrap; }
      .filters .selected { border-color: var(--navy); color: var(--navy); font-weight: 700; }
      .form-row { display: flex; gap: 12px; flex-wrap: wrap; align-items: center; padding: 14px 16px; }
      .form-row mat-form-field { flex: 1 1 140px; }
      .expense-row { display: grid; grid-template-columns: 2fr 1fr auto auto; gap: 12px; align-items: center; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .expense-row:last-child { border-bottom: none; }
      .expense-title { font-weight: 600; }
      .reason { margin-top: 4px; font-size: 12px; color: #8a1f1f; }
      .actions { display: flex; gap: 6px; }
      .alert { margin: 0 16px 12px; padding: 10px 12px; border-radius: 8px; font-size: 13px; }
      .alert.err { background: #fdecec; color: #8a1f1f; }
      .alert.ok { background: #eaf7ee; color: #1c6b35; }
      .state { padding: 28px 16px; text-align: center; }
      .state-title { font-weight: 600; margin-bottom: 4px; }
      .skeleton-row { padding: 16px; }
      .skeleton { display: block; height: 14px; border-radius: 7px; background: linear-gradient(90deg, #eee, #f6f6f6, #eee); }
      @media (max-width: 860px) {
        .expense-row { display: flex; flex-wrap: wrap; gap: 6px 12px; }
        .expense-row > div:first-child { flex: 1 1 100%; }
        .actions { flex: 1 1 100%; }
      }
    `,
  ],
})
export class ServerExpensesComponent {
  private readonly server = inject(ServerService);

  readonly categories = Object.entries(CATEGORY_LABEL).map(([value, label]) => ({ value, label }));
  readonly filters: { value: Filter; label: string }[] = [
    { value: 'all', label: 'الكل' },
    { value: 'pending', label: 'مستنية مراجعة' },
    { value: 'approved', label: 'معتمدة' },
    { value: 'rejected', label: 'مرفوضة' },
  ];

  readonly filter = signal<Filter>('all');
  readonly expenses = signal<ServerExpense[]>([]);
  readonly drivers = signal<ServerDriver[]>([]);
  readonly vehicles = signal<ServerVehicle[]>([]);
  readonly loading = signal(false);
  readonly saving = signal(false);
  readonly busy = signal<string>('');
  readonly error = signal('');
  readonly notice = signal('');

  readonly visible = computed(() => {
    const current = this.filter();
    const rows = this.expenses();
    return current === 'all' ? rows : rows.filter((row) => row.approvalStatus === current);
  });

  category = 'fuel';
  vehicleId: string | null = null;
  driverId: string | null = null;
  amount = 350;
  description = '';

  constructor() {
    void this.load();
  }

  async load(): Promise<void> {
    this.loading.set(true);
    this.error.set('');
    const [expenses, drivers, vehicles] = await Promise.all([
      this.server.request<{ expenses: ServerExpense[] }>('GET', '/api/expenses'),
      this.server.request<{ drivers: ServerDriver[] }>('GET', '/api/drivers'),
      this.server.request<{ vehicles: ServerVehicle[] }>('GET', '/api/vehicles'),
    ]);
    if (!expenses.ok) this.error.set(expenses.message ?? 'مش قادرين نقرأ المصاريف.');
    else this.expenses.set(expenses.data?.expenses ?? []);
    if (drivers.ok) this.drivers.set(drivers.data?.drivers ?? []);
    if (vehicles.ok) this.vehicles.set(vehicles.data?.vehicles ?? []);
    this.loading.set(false);
  }

  async create(): Promise<void> {
    this.saving.set(true);
    this.error.set('');
    this.notice.set('');
    const result = await this.server.request<{ results: { status: string; error?: string }[] }>(
      'POST',
      '/api/sync/push',
      {
        deviceId: 'web-admin',
        entries: [
          {
            entity: 'expense',
            clientId: `web-${Date.now()}`,
            payload: {
              category: this.category,
              amountMinor: Math.round((Number(this.amount) || 0) * 100),
              vehicleId: this.vehicleId,
              driverId: this.driverId,
              description: this.description,
              expenseDate: Date.now(),
            },
          },
        ],
      },
    );
    this.saving.set(false);
    if (!result.ok) {
      this.error.set(result.message ?? 'المصروف ماتحفظش.');
      return;
    }
    const outcome = result.data?.results?.[0];
    if (outcome?.status === 'rejected') {
      this.error.set(outcome.error ?? 'السيرفر رفض المصروف.');
      return;
    }
    this.notice.set('المصروف اتحفظ على السيرفر ومستني المراجعة.');
    await this.load();
  }

  async review(expense: ServerExpense, decision: 'approve' | 'reject'): Promise<void> {
    this.busy.set(expense.id);
    this.error.set('');
    this.notice.set('');
    const body: { decision: string; reason?: string } = { decision };
    if (decision === 'reject') {
      const reason = window.prompt('سبب الرفض؟', '');
      if (!reason || !reason.trim()) {
        this.busy.set('');
        return;
      }
      body.reason = reason.trim();
    }
    const result = await this.server.request<{ expense: ServerExpense }>(
      'POST',
      `/api/expenses/${expense.id}/review`,
      body,
    );
    this.busy.set('');
    if (!result.ok || !result.data?.expense) {
      this.error.set(result.message ?? 'القرار ماتسجلش.');
      return;
    }
    const updated = result.data.expense;
    this.expenses.update((rows) => rows.map((row) => (row.id === updated.id ? updated : row)));
    this.notice.set(decision === 'approve' ? 'المصروف اتعمد.' : 'المصروف اترفض بسبب مسجل.');
  }

  driverName(id: string | null): string {
    if (!id) return 'بدون سواق';
    return this.drivers().find((driver) => driver.id === id)?.name ?? 'سواق';
  }

  categoryLabel(category: string): string {
    return CATEGORY_LABEL[category] ?? category;
  }

  statusLabel(status: string): string {
    return STATUS_LABEL[status] ?? status;
  }

  statusClass(status: string): string {
    const base = 'chip';
    if (status === 'approved') return `${base} ok`;
    if (status === 'rejected') return `${base} bad`;
    return `${base} wait`;
  }

  /** الأرقام بأرقام لاتينية: الأرقام العربية بتتقلب جوه سطر عربي. */
  money(minor: number): string {
    return `${(minor / 100).toLocaleString('en-US', { maximumFractionDigits: 2 })} ج.م`;
  }

  dateOf(ms: number): string {
    const d = new Date(ms);
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}`;
  }
}
