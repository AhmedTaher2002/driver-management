import { Component, inject } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatIconModule } from '@angular/material/icon';
import { StoreService } from '../data/store.service';
import { EntryPhoto } from '../data/models';

@Component({
  selector: 'app-driver-dashboard',
  standalone: true,
  imports: [RouterLink, MatCardModule, MatButtonModule, MatIconModule],
  template: `
    <div class="page">
      <section class="hero">
        <div class="hero-copy">
          <h1 class="hero-title">أهلاً {{ store.me()?.name }}</h1>
          <div class="hero-sub">{{ store.myVehicle()?.name }} · {{ store.myVehicle()?.plate }}</div>
        </div>
        <a mat-flat-button class="hero-action" routerLink="/driver/entry">تسجيل جديد</a>
      </section>

      @if (store.pendingOutbox().length) {
        <a class="notice link" routerLink="/driver/sync">
          <i class="fa-solid fa-cloud-arrow-up"></i>
          <span>{{ store.pendingOutbox().length }} عملية مستنية مزامنة — اضغط للمراجعة</span>
        </a>
      }

      <div class="grid">
        <div class="stat"><div class="label">رحلاتي</div><div class="value">{{ store.myStats().trips }}</div></div>
        <div class="stat"><div class="label">مسافة معتمدة</div><div class="value">{{ store.myStats().distanceKm }} كم</div></div>
        <div class="stat"><div class="label">عمولتي</div><div class="value">{{ store.fmt(store.myStats().commission) }}</div></div>
        <div class="stat"><div class="label">مستحق ليا</div><div class="value">{{ store.fmt(store.myBalance().confirmed) }}</div></div>
      </div>

      <h2 class="section">تسجيل سريع</h2>
      <div class="quick">
        <a mat-stroked-button routerLink="/driver/entry" [queryParams]="{ kind: 'fuel' }"><i class="fa-solid fa-gas-pump"></i> تموين</a>
        <a mat-stroked-button routerLink="/driver/entry" [queryParams]="{ kind: 'expense' }"><i class="fa-solid fa-receipt"></i> مصروف</a>
        <a mat-stroked-button routerLink="/driver/entry" [queryParams]="{ kind: 'maintenance' }"><i class="fa-solid fa-wrench"></i> صيانة</a>
        <a mat-stroked-button routerLink="/driver/entry" [queryParams]="{ kind: 'toll' }"><i class="fa-solid fa-road"></i> كارت طريق</a>
      </div>

      <h2 class="section">آخر نشاط</h2>
      <mat-card class="card">
        @for (row of store.myActivity().slice(0, 5); track row.id) {
          <div class="row-line">
            <div>
              <div class="strong">{{ row.title }}</div>
              <div class="muted">{{ row.sub }} · <span class="ltr">{{ row.at }}</span></div>
              <div class="photo-line" [class.has]="!!row.photo">
                <i class="fa-solid" [class.fa-image]="!!row.photo" [class.fa-image-slash]="!row.photo"></i>
                {{ row.photo ? 'صورة مرفقة · ' + photoTime(row.photo) : 'مفيش صورة' }}
              </div>
            </div>
            <div class="amount">{{ store.fmt(row.amount) }}</div>
            <span [class]="store.statusClass(row.status)">{{ store.statusLabel(row.status) }}</span>
          </div>
        } @empty {
          <div class="empty muted">مفيش حركة لسه</div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .section { font-size: 15px; margin: 22px 0 10px; }
      .photo-line { font-size: 12px; color: var(--muted); margin-top: 3px; display: flex; align-items: center; gap: 6px; }
      .photo-line.has { color: var(--ok-fg); }
      .quick { display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 10px; }
      .quick a { display: flex; align-items: center; gap: 8px; }
      .row-line { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); }
      .row-line:last-child { border-bottom: none; }
      .row-line > div:first-child { flex: 1 1 auto; min-width: 0; }
      .strong { font-weight: 600; font-size: 13px; }
      .amount { font-weight: 700; font-size: 13px; color: var(--navy-deep); white-space: nowrap; }
      .empty { padding: 22px 16px; }
      .notice.link { display: flex; align-items: center; gap: 8px; margin-bottom: 14px; text-decoration: none; }
      @media (max-width: 480px) { .row-line { flex-wrap: wrap; } }
    `,
  ],
})
export class DriverDashboardComponent {
  photoTime(photo: EntryPhoto): string {
    const date = new Date(photo.capturedAt);
    const pad = (value: number) => value.toString().padStart(2, '0');
    return `${pad(date.getHours())}:${pad(date.getMinutes())}`;
  }

  readonly store = inject(StoreService);
}
