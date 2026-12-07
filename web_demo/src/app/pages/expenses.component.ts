import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { MatSelectModule } from '@angular/material/select';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-expenses',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">المصاريف</h1>
          <div class="page-sub">وقود، طرق، صيانة، وأي مصروف بيتخصم من حساب السواق بعد المراجعة</div>
        </div>
      </div>

      <mat-card class="card" style="margin-bottom:18px">
        <div class="form-row">
          <mat-form-field appearance="outline">
            <mat-label>السواق</mat-label>
            <mat-select [(ngModel)]="driverId">
              @for (driver of store.visibleDrivers(); track driver.id) {
                <mat-option [value]="driver.id">{{ driver.name }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>النوع</mat-label>
            <mat-select [(ngModel)]="category">
              @for (option of categories; track option) {
                <mat-option [value]="option">{{ option }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline"><mat-label>المبلغ</mat-label><input matInput type="number" [(ngModel)]="amount" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>ملاحظة</mat-label><input matInput [(ngModel)]="note" /></mat-form-field>
          <button mat-flat-button color="primary" [disabled]="!driverId" (click)="save()">إضافة مصروف</button>
        </div>
      </mat-card>

      <div class="grid" style="margin-bottom:18px">
        <mat-card class="stat"><div class="label">إجمالي معتمد</div><div class="value">{{ store.fmt(totals().approved) }}</div></mat-card>
        <mat-card class="stat"><div class="label">مستني مراجعة</div><div class="value">{{ store.fmt(totals().pending) }}</div></mat-card>
        <mat-card class="stat"><div class="label">عدد المصاريف</div><div class="value">{{ store.visibleExpenses().length }}</div></mat-card>
      </div>

      <mat-card class="card">
        @for (expense of store.visibleExpenses(); track expense.id) {
          <div class="expense-row">
            <div>
              <div class="name">{{ expense.category }} · {{ store.fmt(expense.amount) }}</div>
              <div class="muted">{{ store.driverName(expense.driverId) }} · <span class="ltr">{{ expense.date }}</span> · رحلة {{ store.tripLabel(expense.tripId) }}{{ expense.note ? ' · ' + expense.note : '' }}</div>
            </div>
            <span class="spacer"></span>
            <span [class]="store.statusClass(expense.status)">{{ store.statusLabel(expense.status) }}</span>
            @if (expense.status === 'pending') {
              <button mat-flat-button color="primary" (click)="store.reviewExpense(expense.id, true)">اعتماد</button>
              <button mat-stroked-button (click)="store.reviewExpense(expense.id, false)">رفض</button>
            }
          </div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .form-row { display: flex; gap: 12px; flex-wrap: wrap; align-items: center; padding: 14px 16px; }
      .form-row mat-form-field { flex: 1 1 150px; }
      .expense-row { display: flex; align-items: center; gap: 10px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); flex-wrap: wrap; }
      .expense-row:last-child { border-bottom: none; }
      .name { font-weight: 600; font-size: 14px; }
    `,
  ],
})
export class ExpensesComponent {
  readonly store = inject(StoreService);
  readonly categories = ['وقود', 'طرق', 'صيانة', 'طعام', 'أخرى'];
  driverId: string | null = null;
  category = 'وقود';
  amount = 500;
  note = '';
  readonly totals = computed(() => {
    const rows = this.store.visibleExpenses();
    return {
      approved: rows.filter((row) => row.status === 'approved').reduce((sum, row) => sum + row.amount, 0),
      pending: rows.filter((row) => row.status === 'pending').reduce((sum, row) => sum + row.amount, 0),
    };
  });
  save(): void {
    if (!this.driverId) return;
    this.store.addExpense({ driverId: this.driverId, category: this.category, amount: Number(this.amount) || 0, note: this.note });
    this.note = '';
  }
}
