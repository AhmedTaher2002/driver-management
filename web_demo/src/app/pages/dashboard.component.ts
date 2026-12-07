import { Component, computed, inject } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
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
        <button mat-flat-button class="hero-action" routerLink="/trips">مراجعة الرحلات</button>
      </section>

      <div class="grid">
        @if (isSuper()) {
          <mat-card class="stat"><div class="label">الملاك</div><div class="value">{{ stats().owners }}</div></mat-card>
        }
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
export class DashboardComponent {
  readonly store = inject(StoreService);
  readonly stats = this.store.stats;
  readonly isSuper = computed(() => this.store.role() === 'super');
}
