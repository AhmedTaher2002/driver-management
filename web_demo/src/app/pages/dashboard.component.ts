import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { ServerService } from '../data/server.service';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-dashboard',
  standalone: true,
  imports: [MatCardModule, MatButtonModule, RouterLink],
  template: `
    <div class="page">
      <section class="hero">
        <div class="hero-copy">
          <h1 class="hero-title">لوحة التحكم</h1>
          <div class="hero-sub">
            {{ store.scopeLabel() }}
            @if (store.role() === 'owner') {
              — عربياتك وسواقينك بس، مفيش بيانات من حسابات تانية
            }
          </div>
        </div>
        @if (!isSuper()) {
          <button mat-flat-button class="hero-action" routerLink="/trips">مراجعة الرحلات</button>
        }
      </section>

      @if (isSuper()) {
        <div class="grid">
          <mat-card class="stat"><div class="label">الملاك</div><div class="value">{{ admin().owners }}</div></mat-card>
          <mat-card class="stat"><div class="label">حسابات الأدمنز</div><div class="value">{{ admin().admins }}</div></mat-card>
          <mat-card class="stat"><div class="label">السواقين</div><div class="value">{{ admin().drivers }}</div></mat-card>
          <mat-card class="stat"><div class="label">العربيات</div><div class="value">{{ admin().vehicles }}</div></mat-card>
        </div>
        <mat-card class="card" style="margin-top:18px">
          <div style="padding:18px">
            <div class="muted">
              إنت على مستوى المنصة: بتضيف الملاك، وبتحدد لكل مالك كام أدمن وكام سواق، وبتظبط تفاصيل الموقع.
              بيانات التشغيل بتاعة كل مالك (عربياته، سواقينه، رحلاته، مصاريفه) مش بتظهر هنا.
            </div>
            @if (adminError()) {
              <div class="muted" style="margin-top:10px">{{ adminError() }}</div>
            }
            <div style="margin-top:14px">
              <a mat-flat-button color="primary" routerLink="/owners">الملاك والحدود</a>
            </div>
          </div>
        </mat-card>
      } @else {
      <div class="grid">
        <mat-card class="stat"><div class="label">{{ isSuper() ? 'عربيات شغالة' : 'عربياتي الشغالة' }}</div><div class="value">{{ stats().vehicles }}</div></mat-card>
        <mat-card class="stat"><div class="label">{{ isSuper() ? 'سواقين شغالين' : 'سواقيني الشغالين' }}</div><div class="value">{{ stats().drivers }}</div></mat-card>
        <mat-card class="stat"><div class="label">رحلات مستنية مراجعة</div><div class="value">{{ stats().pendingTrips }}</div></mat-card>
        <mat-card class="stat"><div class="label">مصاريف معلقة</div><div class="value">{{ stats().pendingExpenses }}</div></mat-card>
        <mat-card class="stat"><div class="label">إيراد الرحلات</div><div class="value">{{ store.fmt(stats().revenue) }}</div></mat-card>
        <mat-card class="stat"><div class="label">العمولات</div><div class="value">{{ store.fmt(stats().commissions) }}</div></mat-card>
        <mat-card class="stat"><div class="label">المصاريف المعتمدة</div><div class="value">{{ store.fmt(stats().expenses) }}</div></mat-card>
        <mat-card class="stat"><div class="label">مسافة الرحلات</div><div class="value">{{ stats().distanceKm.toFixed(1) }} كم</div></mat-card>
        <mat-card class="stat"><div class="label">أجهزة متصلة</div><div class="value">{{ stats().onlineDevices }} من {{ stats().devices }}</div></mat-card>
      </div>

      <h2 class="page-title" style="font-size:17px;margin:26px 0 12px">آخر الرحلات</h2>
      <mat-card class="card">
        @for (trip of store.visibleTrips().slice(0, 5); track trip.id) {
          <div class="trip-row">
            <div>
              <div class="trip-num">{{ trip.number }}</div>
              <div class="muted">{{ store.vehicleLabel(trip.vehicleId) }} · {{ store.driverName(trip.driverId) }}</div>
            </div>
            <div class="muted"><span class="ltr">{{ trip.date }}</span></div>
            <div class="muted">{{ trip.distanceKm }} كم</div>
            <div>{{ store.fmt(trip.price) }}</div>
            <span [class]="store.statusClass(trip.status)">{{ store.statusLabel(trip.status) }}</span>
          </div>
        } @empty {
          <div style="padding:20px" class="muted">مفيش رحلات على الحساب ده لسه.</div>
        }
      </mat-card>
      }
    </div>
  `,
  styles: [
    `
      .trip-row { display: grid; grid-template-columns: 2fr 1fr 0.8fr 1fr auto; gap: 12px; align-items: center; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .trip-row:last-child { border-bottom: none; }
      .trip-num { font-weight: 600; }
      @media (max-width: 700px) { .trip-row { grid-template-columns: 1fr auto; } }
    `,
  ],
})
export class DashboardComponent implements OnInit {
  readonly store = inject(StoreService);
  private readonly server = inject(ServerService);
  readonly stats = this.store.stats;
  readonly isSuper = computed(() => this.store.role() === 'super');
  readonly admin = signal({ owners: 0, admins: 0, drivers: 0, vehicles: 0 });
  readonly adminError = signal('');

  ngOnInit(): void {
    void this.loadAdmin();
  }

  /** ملخص الإدارة للسوبر أدمن: أعداد بس، من غير أي بيانات تشغيل. */
  async loadAdmin(): Promise<void> {
    if (!this.isSuper() || !this.server.token()) return;
    const result = await this.server.request<{
      owners: { counts: { accounts: number; drivers: number; vehicles: number } }[];
    }>('GET', '/api/owners');
    if (!result.ok || !result.data) {
      this.adminError.set(result.message ?? 'مش قادرين نجيب ملخص الإدارة.');
      return;
    }
    const owners = result.data.owners ?? [];
    this.admin.set({
      owners: owners.length,
      admins: owners.reduce((sum, owner) => sum + (owner.counts?.accounts ?? 0), 0),
      drivers: owners.reduce((sum, owner) => sum + (owner.counts?.drivers ?? 0), 0),
      vehicles: owners.reduce((sum, owner) => sum + (owner.counts?.vehicles ?? 0), 0),
    });
  }
}
