import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { MatSelectModule } from '@angular/material/select';
import { ServerService } from '../data/server.service';

/** رحلة زي ما السيرفر بيرجّعها. */
interface ServerTrip {
  id: string;
  vehicleId: string;
  driverId: string | null;
  number: string;
  source: string;
  from: string | null;
  to: string | null;
  startTime: number;
  priceMinor: number;
  commissionMinor: number | null;
  currency: string;
  status: string;
}

interface ServerVehicle {
  id: string;
  name: string;
  plate: string;
  driverId: string | null;
}

interface ServerDriver {
  id: string;
  name: string;
}

type Filter = 'all' | 'pending_review' | 'approved' | 'rejected';

const STATUS_LABEL: Record<string, string> = {
  draft: 'مسودة',
  pending_review: 'مستنية مراجعة',
  approved: 'معتمدة',
  rejected: 'مرفوضة',
  cancelled: 'ملغية',
};

/**
 * الرحلات على السيرفر: القراءة والإنشاء والاعتماد.
 *
 * الاعتماد هنا هو نفس النداء اللي بيكتب عمولة السواق في الدفتر، فالشاشة مش
 * بتغيّر الحالة في مكانها بس، لكن بتعيد قراءة الصف من السيرفر بعد كل قرار.
 */
@Component({
  selector: 'app-server-trips',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">الرحلات</h1>
          <div class="page-sub">كل رحلة على السيرفر: اعتمادها بيكتب عمولة السواق، ورفضها بيمنعها</div>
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
          <mat-form-field appearance="outline"><mat-label>سعر الرحلة (جنيه)</mat-label><input matInput type="number" [(ngModel)]="price" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>من</mat-label><input matInput [(ngModel)]="from" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>إلى</mat-label><input matInput [(ngModel)]="to" /></mat-form-field>
          <button mat-flat-button color="primary" [disabled]="!vehicleId || saving()" (click)="create()">
            {{ saving() ? 'بنحفظ…' : 'إضافة رحلة' }}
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
          @for (trip of visible(); track trip.id) {
            <div class="trip-row">
              <div>
                <div class="trip-num">{{ trip.number }}</div>
                <div class="muted">{{ trip.from || '—' }} ← {{ trip.to || '—' }} · {{ driverName(trip.driverId) }}</div>
              </div>
              <div class="muted ltr">{{ dateOf(trip.startTime) }}</div>
              <div class="money">{{ money(trip.priceMinor) }}</div>
              <div class="muted">
                @if (trip.commissionMinor !== null) { عمولة <span class="money">{{ money(trip.commissionMinor) }}</span> } @else { — }
              </div>
              <span [class]="statusClass(trip.status)">{{ statusLabel(trip.status) }}</span>
              <div class="actions">
                @if (trip.status === 'pending_review' || trip.status === 'rejected') {
                  <button mat-flat-button color="primary" [disabled]="busy() === trip.id" (click)="review(trip, 'approve')">اعتماد</button>
                }
                @if (trip.status === 'pending_review' || trip.status === 'approved') {
                  <button mat-stroked-button [disabled]="busy() === trip.id" (click)="review(trip, 'reject')">رفض</button>
                }
              </div>
            </div>
          } @empty {
            <div class="state">
              <div class="state-title">مفيش رحلات في الفلتر ده</div>
              <div class="muted">أضف رحلة من الفورم فوق، أو غيّر الفلتر.</div>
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
      .trip-row { display: grid; grid-template-columns: 2fr 1fr 1fr 1fr auto auto; gap: 12px; align-items: center; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .trip-row:last-child { border-bottom: none; }
      .trip-num { font-weight: 600; direction: ltr; unicode-bidi: isolate; text-align: right; }
      .actions { display: flex; gap: 6px; }
      .alert { margin: 0 16px 12px; padding: 10px 12px; border-radius: 8px; font-size: 13px; }
      .alert.err { background: #fdecec; color: #8a1f1f; }
      .alert.ok { background: #eaf7ee; color: #1c6b35; }
      .state { padding: 28px 16px; text-align: center; }
      .state-title { font-weight: 600; margin-bottom: 4px; }
      .skeleton-row { padding: 16px; }
      .skeleton { display: block; height: 14px; border-radius: 7px; background: linear-gradient(90deg, #eee, #f6f6f6, #eee); }
      @media (max-width: 860px) {
        .trip-row { display: flex; flex-wrap: wrap; gap: 6px 12px; }
        .trip-row > div:first-child { flex: 1 1 100%; }
        .actions { flex: 1 1 100%; }
      }
    `,
  ],
})
export class ServerTripsComponent {
  private readonly server = inject(ServerService);

  readonly filters: { value: Filter; label: string }[] = [
    { value: 'all', label: 'الكل' },
    { value: 'pending_review', label: 'مستنية مراجعة' },
    { value: 'approved', label: 'معتمدة' },
    { value: 'rejected', label: 'مرفوضة' },
  ];

  readonly filter = signal<Filter>('all');
  readonly trips = signal<ServerTrip[]>([]);
  readonly vehicles = signal<ServerVehicle[]>([]);
  readonly drivers = signal<ServerDriver[]>([]);
  readonly loading = signal(false);
  readonly saving = signal(false);
  readonly busy = signal<string>('');
  readonly error = signal('');
  readonly notice = signal('');

  readonly visible = computed(() => {
    const current = this.filter();
    const rows = this.trips();
    return current === 'all' ? rows : rows.filter((trip) => trip.status === current);
  });

  vehicleId: string | null = null;
  driverId: string | null = null;
  price = 1000;
  from = 'القاهرة';
  to = 'الإسكندرية';

  constructor() {
    void this.load();
  }

  async load(): Promise<void> {
    this.loading.set(true);
    this.error.set('');
    const [trips, vehicles, drivers] = await Promise.all([
      this.server.request<{ trips: ServerTrip[] }>('GET', '/api/trips'),
      this.server.request<{ vehicles: ServerVehicle[] }>('GET', '/api/vehicles'),
      this.server.request<{ drivers: ServerDriver[] }>('GET', '/api/drivers'),
    ]);
    if (!trips.ok) this.error.set(trips.message ?? 'مش قادرين نقرأ الرحلات.');
    else this.trips.set(trips.data?.trips ?? []);
    if (vehicles.ok) this.vehicles.set(vehicles.data?.vehicles ?? []);
    if (drivers.ok) this.drivers.set(drivers.data?.drivers ?? []);
    this.loading.set(false);
  }

  async create(): Promise<void> {
    if (!this.vehicleId) return;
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
            entity: 'trip',
            clientId: `web-${Date.now()}`,
            payload: {
              vehicleId: this.vehicleId,
              driverId: this.driverId,
              from: this.from,
              to: this.to,
              startTime: Date.now(),
              priceMinor: Math.round((Number(this.price) || 0) * 100),
              source: 'admin_manual',
              status: 'pending_review',
            },
          },
        ],
      },
    );
    this.saving.set(false);
    if (!result.ok) {
      this.error.set(result.message ?? 'الرحلة ماتحفظتش.');
      return;
    }
    const outcome = result.data?.results?.[0];
    if (outcome?.status === 'rejected') {
      this.error.set(outcome.error ?? 'السيرفر رفض الرحلة.');
      return;
    }
    this.notice.set('الرحلة اتحفظت على السيرفر ومستنية المراجعة.');
    await this.load();
  }

  /** الاعتماد أو الرفض: القرار على السيرفر، والشاشة بتقرأ الصف من جديد. */
  async review(trip: ServerTrip, decision: 'approve' | 'reject'): Promise<void> {
    this.busy.set(trip.id);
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
    const result = await this.server.request<{ trip: ServerTrip }>(
      'POST',
      `/api/trips/${trip.id}/review`,
      body,
    );
    this.busy.set('');
    if (!result.ok || !result.data?.trip) {
      this.error.set(result.message ?? 'القرار ماتسجلش.');
      return;
    }
    const updated = result.data.trip;
    this.trips.update((rows) => rows.map((row) => (row.id === updated.id ? updated : row)));
    this.notice.set(
      decision === 'approve'
        ? `الرحلة اتعمدت، وعمولة السواق ${this.money(updated.commissionMinor ?? 0)} اتحسبت.`
        : 'الرحلة اترفضت.',
    );
  }

  driverName(id: string | null): string {
    if (!id) return 'بدون سواق';
    return this.drivers().find((driver) => driver.id === id)?.name ?? 'سواق';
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

  statusLabel(status: string): string {
    return STATUS_LABEL[status] ?? status;
  }

  statusClass(status: string): string {
    const base = 'chip';
    if (status === 'approved') return `${base} ok`;
    if (status === 'rejected') return `${base} bad`;
    if (status === 'cancelled') return `${base} off`;
    return `${base} wait`;
  }
}
