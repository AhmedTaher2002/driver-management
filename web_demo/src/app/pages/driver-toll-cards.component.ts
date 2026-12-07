import { Component, inject } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatIconModule } from '@angular/material/icon';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-driver-toll-cards',
  standalone: true,
  imports: [RouterLink, MatCardModule, MatButtonModule, MatIconModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">كروت الطريق</h1>
          <div class="page-sub">الكروت اللي معاك ورصيدها وآخر استخدام</div>
        </div>
        <a mat-flat-button color="primary" routerLink="/driver/entry" [queryParams]="{ kind: 'toll' }">استخدام كارت</a>
      </div>

      <div class="cards">
        @for (card of store.tollCards(); track card.id) {
          <div class="stat">
            <div class="label">{{ card.label }}</div>
            <div class="value">{{ store.fmt(card.balance) }}</div>
            <div class="muted ltr">{{ card.number }}</div>
          </div>
        }
      </div>

      <h2 class="section">آخر استخدامات</h2>
      <mat-card class="card">
        @for (row of store.myTolls(); track row.id) {
          <div class="line">
            <div>
              <div class="strong">{{ row.note }}</div>
              <div class="muted"><span class="ltr">{{ row.date }}</span></div>
            </div>
            <div class="amount">{{ store.fmt(-row.amount) }}</div>
            <span [class]="store.statusClass(row.status)">{{ store.statusLabel(row.status) }}</span>
          </div>
        } @empty {
          <div class="empty muted">مفيش استخدام مسجل</div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .cards { display: grid; grid-template-columns: repeat(auto-fill, minmax(200px, 1fr)); gap: 12px; }
      .section { font-size: 15px; margin: 22px 0 10px; }
      .line { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); }
      .line:last-child { border-bottom: none; }
      .line > div:first-child { flex: 1 1 auto; }
      .strong { font-weight: 600; font-size: 13px; }
      .amount { font-weight: 700; font-size: 13px; white-space: nowrap; }
      .empty { padding: 22px 16px; }
    `,
  ],
})
export class DriverTollCardsComponent {
  readonly store = inject(StoreService);
}
