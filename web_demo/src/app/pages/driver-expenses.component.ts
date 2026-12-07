import { Component, computed, inject, signal } from '@angular/core';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { StoreService } from '../data/store.service';

type Filter = 'all' | 'fuel' | 'toll' | 'maintenance' | 'expense';

@Component({
  selector: 'app-driver-expenses',
  standalone: true,
  imports: [RouterLink, MatCardModule, MatButtonModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">مصاريفي</h1>
          <div class="page-sub">التموين والصيانة والكروت والمصاريف، بحالتها</div>
        </div>
        <a mat-flat-button color="primary" routerLink="/driver/entry">تسجيل جديد</a>
      </div>

      <div class="grid">
        <div class="stat"><div class="label">إجمالي التموين</div><div class="value">{{ store.fmt(store.myStats().fuel) }}</div></div>
        <div class="stat"><div class="label">مستني اعتماد</div><div class="value">{{ store.myStats().waitingExpenses }}</div></div>
      </div>

      <div class="filters">
        @for (option of filters; track option.value) {
          <button mat-stroked-button [class.selected]="filter() === option.value" (click)="filter.set(option.value)">{{ option.label }}</button>
        }
      </div>

      <mat-card class="card">
        @for (row of visible(); track row.id) {
          <div class="line">
            <div>
              <div class="strong">{{ row.title }}</div>
              <div class="muted">{{ row.sub }} · <span class="ltr">{{ row.at }}</span></div>
            </div>
            <div class="amount">{{ store.fmt(row.amount) }}</div>
            <span [class]="store.statusClass(row.status)">{{ store.statusLabel(row.status) }}</span>
          </div>
        } @empty {
          <div class="empty muted">مفيش حاجة في الفلتر ده</div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .filters { display: flex; gap: 8px; margin: 16px 0 14px; flex-wrap: wrap; }
      .filters .selected { border-color: var(--navy); color: var(--navy); font-weight: 700; }
      .line { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); }
      .line:last-child { border-bottom: none; }
      .line > div:first-child { flex: 1 1 auto; min-width: 0; }
      .strong { font-weight: 600; font-size: 13px; }
      .amount { font-weight: 700; font-size: 13px; white-space: nowrap; }
      .empty { padding: 22px 16px; }
    `,
  ],
})
export class DriverExpensesComponent {
  readonly store = inject(StoreService);
  readonly filters: { value: Filter; label: string }[] = [
    { value: 'all', label: 'الكل' },
    { value: 'fuel', label: 'تموين' },
    { value: 'toll', label: 'كروت' },
    { value: 'maintenance', label: 'صيانة' },
    { value: 'expense', label: 'مصاريف' },
  ];
  readonly filter = signal<Filter>('all');

  private readonly rows = computed(() => [
    ...this.store.myFuel().map((row) => ({ id: row.id, kind: 'fuel' as Filter, at: row.date, title: `تموين ${row.liters} لتر`, sub: row.station, amount: -row.total, status: row.status })),
    ...this.store.myTolls().map((row) => ({ id: row.id, kind: 'toll' as Filter, at: row.date, title: 'كارت طريق', sub: row.note, amount: -row.amount, status: row.status })),
    ...this.store.myMaintenance().map((row) => ({ id: row.id, kind: 'maintenance' as Filter, at: row.date, title: row.type, sub: row.note, amount: -row.cost, status: row.status })),
    ...this.store.myExpenses().map((row) => ({ id: row.id, kind: 'expense' as Filter, at: row.date, title: row.category, sub: row.note || 'مصروف', amount: -row.amount, status: row.status })),
  ].sort((a, b) => b.at.localeCompare(a.at)));

  readonly visible = computed(() => {
    const current = this.filter();
    return current === 'all' ? this.rows() : this.rows().filter((row) => row.kind === current);
  });
}
