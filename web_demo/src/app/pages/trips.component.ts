import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { MatSelectModule } from '@angular/material/select';
import { StoreService } from '../data/store.service';
import { TripStatus } from '../data/models';

type Filter = 'all' | TripStatus;

@Component({
  selector: 'app-trips',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">الرحلات</h1>
          <div class="page-sub">إنشاء رحلة يدوية، مراجعة الرحلات المكتشفة أوتوماتيك، واعتمادها</div>
        </div>
      </div>

      <div class="filters">
        @for (option of filters; track option.value) {
          <button mat-stroked-button [class.selected]="filter() === option.value" (click)="filter.set(option.value)">{{ option.label }}</button>
        }
      </div>

      <mat-card class="card" style="margin-bottom:18px">
        <div class="form-row">
          <mat-form-field appearance="outline">
            <mat-label>العربية</mat-label>
            <mat-select [(ngModel)]="vehicleId">
              @for (vehicle of store.visibleVehicles(); track vehicle.id) {
                <mat-option [value]="vehicle.id">{{ vehicle.name }} - {{ vehicle.plate }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>السواق</mat-label>
            <mat-select [(ngModel)]="driverId">
              <mat-option [value]="null">بدون سواق</mat-option>
              @for (driver of store.visibleDrivers(); track driver.id) {
                <mat-option [value]="driver.id">{{ driver.name }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline"><mat-label>سعر الرحلة</mat-label><input matInput type="number" [(ngModel)]="price" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>من</mat-label><input matInput [(ngModel)]="from" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>إلى</mat-label><input matInput [(ngModel)]="to" /></mat-form-field>
          <button mat-flat-button color="primary" [disabled]="!vehicleId" (click)="create()">إضافة رحلة</button>
        </div>
      </mat-card>

      <mat-card class="card">
        @for (trip of visible(); track trip.id) {
          <div class="trip-row">
            <div>
              <div class="trip-num">{{ trip.number }}</div>
              <div class="muted">{{ trip.from }} ← {{ trip.to }} · {{ store.driverName(trip.driverId) }}</div>
            </div>
            <div class="muted"><span class="ltr">{{ trip.date }}</span></div>
            <div class="muted">{{ trip.source === 'auto' ? 'اكتشاف تلقائي' : 'يدوي' }}</div>
            <div>{{ store.fmt(trip.price) }}</div>
            <span [class]="store.statusClass(trip.status)">{{ store.statusLabel(trip.status) }}</span>
            <div class="actions">
              @if (trip.status === 'pending') {
                <button mat-flat-button color="primary" (click)="store.approveTrip(trip.id)">اعتماد</button>
                <button mat-stroked-button (click)="store.rejectTrip(trip.id)">رفض</button>
              }
            </div>
          </div>
        } @empty {
          <div style="padding:24px" class="muted">مفيش رحلات في الفلتر ده</div>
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
      .trip-num { font-weight: 600; }
      .actions { display: flex; gap: 6px; }
      @media (max-width: 860px) {
        .trip-row { display: flex; flex-wrap: wrap; gap: 6px 12px; }
        .trip-row > div:first-child { flex: 1 1 100%; }
        .actions { flex: 1 1 100%; }
      }
    `,
  ],
})
export class TripsComponent {
  readonly store = inject(StoreService);
  readonly filters: { value: Filter; label: string }[] = [
    { value: 'all', label: 'الكل' },
    { value: 'pending', label: 'مستنية مراجعة' },
    { value: 'approved', label: 'معتمدة' },
    { value: 'rejected', label: 'مرفوضة' },
  ];
  readonly filter = signal<Filter>('all');
  readonly visible = computed(() => {
    const current = this.filter();
    const trips = this.store.visibleTrips();
    return current === 'all' ? trips : trips.filter((trip) => trip.status === current);
  });
  vehicleId: string | null = null;
  driverId: string | null = null;
  price = 1000;
  from = 'القاهرة';
  to = 'الإسكندرية';
  create(): void {
    if (!this.vehicleId) return;
    this.store.addTrip({
      vehicleId: this.vehicleId,
      driverId: this.driverId,
      price: Number(this.price) || 0,
      from: this.from,
      to: this.to,
    });
  }
}
