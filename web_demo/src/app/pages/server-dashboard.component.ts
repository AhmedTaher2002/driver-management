import { Component, computed, inject } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { ServerService } from '../data/server.service';
import { ServerFleetService } from '../data/server-fleet.service';

/**
 * لوحة التحكم من السيرفر. الأرقام كلها من رحلات ومصاريف معتمدة فعلاً، مفيش
 * أرقام عرض. السوبر أدمن بيشوف باب الإدارة بس، لأن بيانات التشغيل مش بتاعته.
 */
@Component({
  selector: 'app-server-dashboard',
  standalone: true,
  imports: [MatCardModule, MatButtonModule, RouterLink],
  template: `
    <div class="page">
      <section class="hero">
        <div class="hero-copy">
          <h1 class="hero-title">لوحة التحكم</h1>
          <div class="hero-sub">
            @if (isSuper()) {
              إنت على مستوى المنصة: الملاك وحدودهم وإعدادات الموقع. بيانات التشغيل مش بتظهر هنا.
            } @else {
              أرقامك من السيرفر: الرحلات والمصاريف المعتمدة بس هي اللي بتتحسب.
            }
          </div>
        </div>
        @if (!isSuper()) {
          <button mat-flat-button class="hero-action" routerLink="/trips">مراجعة الرحلات</button>
        }
      </section>

      @if (error()) {
        <div class="alert err" role="alert">
          {{ error() }}
          <button mat-button (click)="reload()">حاول تاني</button>
        </div>
      }

      @if (isSuper()) {
        <mat-card class="card">
          <div style="padding:18px">
            <div class="muted">إضافة الملاك، حدود كل مالك، وإعدادات الموقع.</div>
            <div style="margin-top:14px"><a mat-flat-button color="primary" routerLink="/owners">الملاك والحدود</a></div>
          </div>
        </mat-card>
      } @else if (loading()) {
        <div class="grid">
          @for (row of [1, 2, 3, 4]; track row) {
            <mat-card class="stat"><div class="skeleton"></div></mat-card>
          }
        </div>
      } @else {
        <div class="grid">
          <mat-card class="stat"><div class="label">عربيات شغالة</div><div class="value">{{ stats().vehicles }}</div></mat-card>
          <mat-card class="stat"><div class="label">سواقين شغالين</div><div class="value">{{ stats().drivers }}</div></mat-card>
          <mat-card class="stat"><div class="label">رحلات مستنية مراجعة</div><div class="value">{{ stats().pendingTrips }}</div></mat-card>
          <mat-card class="stat"><div class="label">مصاريف معلقة</div><div class="value">{{ stats().pendingExpenses }}</div></mat-card>
          <mat-card class="stat"><div class="label">إيراد معتمد</div><div class="value money">{{ money(stats().revenue) }}</div></mat-card>
          <mat-card class="stat"><div class="label">عمولات</div><div class="value money">{{ money(stats().commissions) }}</div></mat-card>
          <mat-card class="stat"><div class="label">مصاريف معتمدة</div><div class="value money">{{ money(stats().expenses) }}</div></mat-card>
          <mat-card class="stat"><div class="label">صافي</div><div class="value money">{{ money(stats().net) }}</div></mat-card>
        </div>

        <h2 class="page-title" style="font-size:17px;margin:26px 0 12px">آخر الرحلات</h2>
        <mat-card class="card">
          @for (trip of recent(); track trip.id) {
            <div class="trip-row">
              <div>
                <div class="trip-num">{{ trip.number }}</div>
                <div class="muted">{{ fleet.vehicleLabel(trip.vehicleId) }} · {{ fleet.driverName(trip.driverId) }}</div>
              </div>
              <div class="muted ltr">{{ dateOf(trip.startTime) }}</div>
              <div class="money">{{ money(trip.priceMinor) }}</div>
              <span [class]="statusClass(trip.status)">{{ statusLabel(trip.status) }}</span>
            </div>
          } @empty {
            <div class="state">
              <div class="state-title">مفيش رحلات على السيرفر لسه</div>
              <div class="muted">أول رحلة تتسجل هتظهر هنا.</div>
            </div>
          }
        </mat-card>
      }
    </div>
  `,
  styles: [
    `
      .trip-row { display: grid; grid-template-columns: 2fr 1fr 1fr auto; gap: 12px; align-items: center; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .trip-row:last-child { border-bottom: none; }
      .trip-num { font-weight: 600; direction: ltr; unicode-bidi: isolate; text-align: right; }
      .alert { margin: 0 0 12px; padding: 10px 12px; border-radius: 8px; font-size: 13px; }
      .alert.err { background: #fdecec; color: #8a1f1f; }
      .state { padding: 26px 16px; text-align: center; }
      .state-title { font-weight: 600; margin-bottom: 4px; }
      .skeleton { display: block; height: 32px; border-radius: 8px; background: linear-gradient(90deg, #eee, #f6f6f6, #eee); }
    `,
  ],
})
export class ServerDashboardComponent {
  readonly fleet = inject(ServerFleetService);
  private readonly server = inject(ServerService);

  readonly stats = this.fleet.stats;
  readonly loading = this.fleet.loading;
  readonly error = this.fleet.error;
  readonly isSuper = computed(() => this.server.account()?.role === 'super_admin');
  readonly recent = computed(() => this.fleet.trips().slice(0, 5));

  reload(): void {
    void this.fleet.load(true);
  }

  money(minor: number): string {
    return `${(minor / 100).toLocaleString('en-US', { maximumFractionDigits: 2 })} ج.م`;
  }

  dateOf(ms: number): string {
    const d = new Date(ms);
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${pad(d.getDate())}/${pad(d.getMonth() + 1)}/${d.getFullYear()}`;
  }

  statusLabel(status: string): string {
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
