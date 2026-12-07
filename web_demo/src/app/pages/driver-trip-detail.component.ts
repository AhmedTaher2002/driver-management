import { Component, computed, inject } from '@angular/core';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatIconModule } from '@angular/material/icon';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-driver-trip-detail',
  standalone: true,
  imports: [RouterLink, MatCardModule, MatIconModule],
  template: `
    <div class="page">
      @if (trip(); as item) {
        <div class="page-head">
          <div>
            <a class="back muted" routerLink="/driver/trips">→ رجوع لرحلاتي</a>
            <h1 class="page-title">{{ item.number }}</h1>
            <div class="page-sub">{{ item.from }} ← {{ item.to }}</div>
          </div>
          <span [class]="store.statusClass(item.status)">{{ store.statusLabel(item.status) }}</span>
        </div>

        <div class="grid">
          <div class="stat"><div class="label">سعر الرحلة</div><div class="value">{{ store.fmt(item.price) }}</div></div>
          <div class="stat"><div class="label">عمولتي</div><div class="value">{{ store.fmt(item.commission) }}</div></div>
          <div class="stat"><div class="label">المسافة</div><div class="value">{{ item.distanceKm }} كم</div></div>
          <div class="stat"><div class="label">التاريخ</div><div class="value small"><span class="ltr">{{ item.date }}</span></div></div>
        </div>

        <mat-card class="card block">
          <div class="line"><span class="muted">العربية</span><span>{{ store.vehicleLabel(item.vehicleId) }}</span></div>
          <div class="line"><span class="muted">طريقة التسجيل</span><span>{{ item.source === 'auto' ? 'اكتشاف تلقائي من التتبع' : 'إدخال يدوي' }}</span></div>
          <div class="line"><span class="muted">الحالة</span><span>{{ store.statusLabel(item.status) }}</span></div>
        </mat-card>

        @if (item.status === 'pending') {
          <div class="notice">
            <i class="fa-solid fa-clock"></i>
            <span>الرحلة مستنية اعتماد المدير. العمولة بتتحسب بعد الاعتماد بس.</span>
          </div>
        }

        <h2 class="section">مصاريف على الرحلة</h2>
        <mat-card class="card">
          @for (row of related(); track row.id) {
            <div class="line"><span>{{ row.category }} · {{ row.note }}</span><span class="amount">{{ store.fmt(-row.amount) }}</span></div>
          } @empty {
            <div class="line muted">مفيش مصاريف مسجلة على الرحلة دي</div>
          }
        </mat-card>
      } @else {
        <div class="muted">الرحلة مش موجودة</div>
      }
    </div>
  `,
  styles: [
    `
      .back { text-decoration: none; font-size: 12px; }
      .value.small { font-size: 15px; }
      .block { margin-top: 16px; padding: 4px 16px; }
      .line { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 12px 0; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .line:last-child { border-bottom: none; }
      .amount { font-weight: 700; white-space: nowrap; }
      .section { font-size: 15px; margin: 22px 0 10px; }
      .notice { display: flex; align-items: center; gap: 8px; margin-top: 14px; }
    `,
  ],
})
export class DriverTripDetailComponent {
  readonly store = inject(StoreService);
  private readonly route = inject(ActivatedRoute);
  readonly trip = computed(() => this.store.myTrips().find((item) => item.id === this.route.snapshot.paramMap.get('id')) ?? null);
  readonly related = computed(() => {
    const id = this.route.snapshot.paramMap.get('id');
    return this.store.myExpenses().filter((row) => row.tripId === id);
  });
}
