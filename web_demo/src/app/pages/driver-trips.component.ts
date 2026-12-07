import { Component, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { StoreService } from '../data/store.service';
import { TripStatus } from '../data/models';

type Filter = 'all' | TripStatus;

@Component({
  selector: 'app-driver-trips',
  standalone: true,
  imports: [RouterLink, MatCardModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">رحلاتي</h1>
          <div class="page-sub">كل الرحلات المسجلة عليّا، بحالتها</div>
        </div>
      </div>

      <div class="filters">
        @for (option of filters; track option.value) {
          <button mat-stroked-button [class.selected]="filter() === option.value" (click)="filter.set(option.value)">{{ option.label }}</button>
        }
      </div>

      <mat-card class="card">
        @for (trip of visible(); track trip.id) {
          <a class="trip-row" [routerLink]="['/driver/trips', trip.id]">
            <div>
              <div class="strong">{{ trip.number }}</div>
              <div class="muted">{{ trip.from }} ← {{ trip.to }}</div>
            </div>
            <div class="muted"><span class="ltr">{{ trip.date }}</span></div>
            <div class="muted">{{ trip.distanceKm }} كم</div>
            <div class="amount">{{ store.fmt(trip.price) }}</div>
            <span [class]="store.statusClass(trip.status)">{{ store.statusLabel(trip.status) }}</span>
          </a>
        } @empty {
          <div class="empty muted">مفيش رحلات في الفلتر ده</div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .filters { display: flex; gap: 8px; margin-bottom: 14px; flex-wrap: wrap; }
      .filters .selected { border-color: var(--navy); color: var(--navy); font-weight: 700; }
      .trip-row { display: grid; grid-template-columns: 2fr 1fr 0.7fr 1fr auto; gap: 12px; align-items: center; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); text-decoration: none; color: inherit; }
      .trip-row:last-child { border-bottom: none; }
      .trip-row:hover { background: var(--hover); }
      .strong { font-weight: 600; font-size: 13px; }
      .amount { font-weight: 700; font-size: 13px; white-space: nowrap; }
      .empty { padding: 22px 16px; }
      @media (max-width: 720px) {
        .trip-row { grid-template-columns: 1fr auto; gap: 6px 12px; }
        .trip-row > div:nth-child(2), .trip-row > div:nth-child(3) { display: none; }
      }
    `,
  ],
})
export class DriverTripsComponent {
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
    const trips = this.store.myTrips();
    return current === 'all' ? trips : trips.filter((trip) => trip.status === current);
  });
}
