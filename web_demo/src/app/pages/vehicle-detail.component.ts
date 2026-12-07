import { Component, computed, inject } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { map } from 'rxjs';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-vehicle-detail',
  standalone: true,
  imports: [RouterLink, MatCardModule, MatButtonModule],
  template: `
    <div class="page">
      @if (!allowed()) {
        <mat-card class="card">
          <div style="padding:22px">
            <div class="name">العربية دي مش في حسابك</div>
            <div class="muted" style="margin:6px 0 14px">كل مالك بيشوف عربياته وسواقينه بس.</div>
            <a mat-stroked-button color="primary" routerLink="/vehicle-income">صافي دخل العربية</a>
            <a mat-flat-button color="primary" routerLink="/vehicles">رجوع لعربياتي</a>
          </div>
        </mat-card>
      } @else {
        <section class="hero">
          <div class="hero-copy">
            <h1 class="hero-title">{{ summary().vehicle?.name }} — {{ summary().vehicle?.plate }}</h1>
            <div class="hero-sub">
              {{ summary().vehicle?.brand }} {{ summary().vehicle?.model }}
              · السواق: {{ summary().driver?.name ?? 'بدون سواق' }}
              @if (store.role() === 'super') {
                · المالك: {{ summary().owner?.company }}
              }
            </div>
          </div>
          <span [class]="summary().vehicle?.active ? 'chip ok hero-chip' : 'chip bad hero-chip'">
            {{ summary().vehicle?.active ? 'شغالة' : 'موقوفة' }}
          </span>
        </section>

        <div class="grid">
          <mat-card class="stat"><div class="label">رحلات العربية</div><div class="value">{{ summary().trips.length }}</div></mat-card>
          <mat-card class="stat"><div class="label">مستنية مراجعة</div><div class="value">{{ summary().pendingTrips }}</div></mat-card>
          <mat-card class="stat"><div class="label">إيراد معتمد</div><div class="value">{{ store.fmt(summary().revenue) }}</div></mat-card>
          <mat-card class="stat"><div class="label">عمولات</div><div class="value">{{ store.fmt(summary().commission) }}</div></mat-card>
          <mat-card class="stat"><div class="label">مسافة معتمدة</div><div class="value">{{ summary().distanceKm.toFixed(1) }} كم</div></mat-card>
          <mat-card class="stat"><div class="label">تموين</div><div class="value">{{ store.fmt(summary().fuelTotal) }}</div></mat-card>
          <mat-card class="stat"><div class="label">صيانة</div><div class="value">{{ store.fmt(summary().maintenanceTotal) }}</div></mat-card>
          <mat-card class="stat"><div class="label">مصاريف معتمدة</div><div class="value">{{ store.fmt(summary().expensesTotal) }}</div></mat-card>
        </div>

        <div class="two">
          <mat-card class="card">
            <div class="sec-head"><i class="fa-solid fa-truck"></i><span>بيانات العربية</span></div>
            <div class="lines">
              <div class="line"><span class="muted">اللوحة</span><span class="ltr">{{ summary().vehicle?.plate }}</span></div>
              <div class="line"><span class="muted">الماركة والموديل</span><span>{{ summary().vehicle?.brand }} {{ summary().vehicle?.model }}</span></div>
              <div class="line"><span class="muted">السواق المسؤول</span><span>{{ summary().driver?.name ?? 'بدون سواق' }}</span></div>
              <div class="line"><span class="muted">موبايل السواق</span><span class="ltr">{{ summary().driver?.phone ?? '-' }}</span></div>
              <div class="line"><span class="muted">رقم الرخصة</span><span class="ltr">{{ summary().driver?.licence ?? '-' }}</span></div>
              @if (store.role() === 'super') {
                <div class="line"><span class="muted">المالك</span><span>{{ summary().owner?.company }} — {{ summary().owner?.name }}</span></div>
              }
            </div>
          </mat-card>

          <mat-card class="card">
            <div class="sec-head"><i class="fa-solid fa-satellite-dish"></i><span>جهاز التتبع</span></div>
            @if (summary().device; as device) {
              <div class="lines">
                <div class="line"><span class="muted">الحالة</span><span [class]="device.online ? 'chip ok' : 'chip bad'">{{ device.online ? 'متصل' : 'غير متصل' }}</span></div>
                <div class="line"><span class="muted">IMEI</span><span class="ltr">{{ device.imei }}</span></div>
                <div class="line"><span class="muted">آخر ظهور</span><span>{{ device.lastSeen }}</span></div>
                <div class="line"><span class="muted">السرعة</span><span>{{ device.speedKph }} كم/س</span></div>
                <div class="line"><span class="muted">الكونتاكت</span><span>{{ device.accOn ? 'مفتوح' : 'مقفول' }}</span></div>
              </div>
            } @else {
              <div style="padding:18px" class="muted">مفيش جهاز متسجل على العربية دي.</div>
            }
          </mat-card>
        </div>

        <mat-card class="card" style="margin-top:18px">
          <div class="sec-head"><i class="fa-solid fa-route"></i><span>آخر الرحلات</span></div>
          @for (trip of summary().trips; track trip.id) {
            <div class="row-line">
              <div>
                <div class="name">{{ trip.number }}</div>
                <div class="muted">{{ trip.from }} ← {{ trip.to }} · {{ store.driverName(trip.driverId) }}</div>
              </div>
              <span class="spacer"></span>
              <div class="muted"><span class="ltr">{{ trip.date }}</span></div>
              <div class="muted">{{ trip.distanceKm }} كم</div>
              <div>{{ store.fmt(trip.price) }}</div>
              <span [class]="store.statusClass(trip.status)">{{ store.statusLabel(trip.status) }}</span>
            </div>
          } @empty {
            <div style="padding:20px" class="muted">مفيش رحلات على العربية دي</div>
          }
        </mat-card>

        <div class="two" style="margin-top:18px">
          <mat-card class="card">
            <div class="sec-head"><i class="fa-solid fa-gas-pump"></i><span>التموين</span></div>
            @for (row of summary().fuel; track row.id) {
              <div class="row-line">
                <div>
                  <div class="name">{{ row.liters }} لتر — {{ store.fmt(row.total) }}</div>
                  <div class="muted">{{ row.station }} · <span class="ltr">{{ row.date }}</span></div>
                </div>
                <span class="spacer"></span>
                <span class="photo-flag"><i class="fa-solid" [class.fa-camera]="row.photo" [class.fa-camera-slash]="!row.photo"></i>{{ row.photo ? 'صورة مرفقة' : 'مفيش صورة' }}</span>
                <span [class]="store.statusClass(row.status)">{{ store.statusLabel(row.status) }}</span>
              </div>
            } @empty {
              <div style="padding:20px" class="muted">مفيش تموين متسجل</div>
            }
          </mat-card>

          <mat-card class="card">
            <div class="sec-head"><i class="fa-solid fa-screwdriver-wrench"></i><span>الصيانة</span></div>
            @for (row of summary().maintenance; track row.id) {
              <div class="row-line">
                <div>
                  <div class="name">{{ row.type }} — {{ store.fmt(row.cost) }}</div>
                  <div class="muted">{{ row.note }} · <span class="ltr">{{ row.date }}</span></div>
                </div>
                <span class="spacer"></span>
                <span class="photo-flag"><i class="fa-solid" [class.fa-camera]="row.photo" [class.fa-camera-slash]="!row.photo"></i>{{ row.photo ? 'صورة مرفقة' : 'مفيش صورة' }}</span>
                <span [class]="store.statusClass(row.status)">{{ store.statusLabel(row.status) }}</span>
              </div>
            } @empty {
              <div style="padding:20px" class="muted">مفيش صيانة متسجلة</div>
            }
          </mat-card>
        </div>

        <mat-card class="card" style="margin-top:18px">
          <div class="sec-head"><i class="fa-solid fa-receipt"></i><span>المصاريف</span></div>
          @for (row of summary().expenses; track row.id) {
            <div class="row-line">
              <div>
                <div class="name">{{ row.category }} — {{ store.fmt(row.amount) }}</div>
                <div class="muted">{{ store.driverName(row.driverId) }} · <span class="ltr">{{ row.date }}</span>{{ row.note ? ' · ' + row.note : '' }}</div>
              </div>
              <span class="spacer"></span>
              <span class="photo-flag"><i class="fa-solid" [class.fa-camera]="row.photo" [class.fa-camera-slash]="!row.photo"></i>{{ row.photo ? 'صورة مرفقة' : 'مفيش صورة' }}</span>
              <span [class]="store.statusClass(row.status)">{{ store.statusLabel(row.status) }}</span>
            </div>
          } @empty {
            <div style="padding:20px" class="muted">مفيش مصاريف</div>
          }
        </mat-card>
      }
    </div>
  `,
  styles: [
    `
      .hero-chip { align-self: center; }
      .two { display: grid; grid-template-columns: repeat(auto-fit, minmax(320px, 1fr)); gap: 16px; }
      .sec-head { display: flex; align-items: center; gap: 10px; padding: 15px 16px 10px; font-weight: 700; font-size: 14.5px; }
      .sec-head i { color: var(--accent); }
      .lines { display: flex; flex-direction: column; }
      .line { display: flex; justify-content: space-between; gap: 12px; padding: 10px 16px; border-top: 1px solid var(--soft-2); font-size: 13px; }
      .row-line { display: flex; align-items: center; gap: 12px; padding: 11px 16px; border-top: 1px solid var(--soft-2); font-size: 13px; flex-wrap: wrap; }
      .name { font-weight: 600; }
      .photo-flag { display: inline-flex; align-items: center; gap: 6px; font-size: 11.5px; color: var(--muted); }
      .spacer { flex: 1 1 auto; }
      @media (max-width: 640px) {
        .row-line { align-items: flex-start; }
      }
    `,
  ],
})
export class VehicleDetailComponent {
  readonly store = inject(StoreService);
  private readonly route = inject(ActivatedRoute);

  readonly id = toSignal(this.route.paramMap.pipe(map((params) => params.get('id') ?? '')), { initialValue: '' });
  readonly allowed = computed(() => this.store.inScope(this.id()));
  readonly summary = computed(() => this.store.vehicleSummary(this.id()));
}
