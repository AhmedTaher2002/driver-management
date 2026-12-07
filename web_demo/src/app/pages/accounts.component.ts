import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { MatSelectModule } from '@angular/material/select';
import { StoreService } from '../data/store.service';
import { LedgerType } from '../data/models';

@Component({
  selector: 'app-accounts',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">الحسابات</h1>
          <div class="page-sub">حساب كل سواق: عمولات، دفعات، سلف، وخصومات — دفتر ثابت مايتعدلش</div>
        </div>
      </div>

      <div class="grid" style="margin-bottom:20px">
        @for (driver of store.visibleDrivers(); track driver.id) {
          <mat-card class="stat clickable" [style.outline]="selected() === driver.id ? '2px solid var(--navy)' : 'none'" (click)="selected.set(driver.id)">
            <div class="label">{{ driver.name }}</div>
            <div class="value">{{ store.fmt(store.balances()[driver.id].confirmed) }}</div>
            <div class="muted">معلق: {{ store.fmt(store.balances()[driver.id].pending) }}</div>
          </mat-card>
        }
      </div>

      <mat-card class="card" style="margin-bottom:18px">
        <div class="form-row">
          <mat-form-field appearance="outline">
            <mat-label>السواق</mat-label>
            <mat-select [ngModel]="selected()" (ngModelChange)="selected.set($event)">
              @for (driver of store.visibleDrivers(); track driver.id) {
                <mat-option [value]="driver.id">{{ driver.name }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>نوع الحركة</mat-label>
            <mat-select [(ngModel)]="type">
              @for (option of types; track option.value) {
                <mat-option [value]="option.value">{{ option.label }}</mat-option>
              }
            </mat-select>
          </mat-form-field>
          <mat-form-field appearance="outline"><mat-label>المبلغ</mat-label><input matInput type="number" [(ngModel)]="amount" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>ملاحظة</mat-label><input matInput [(ngModel)]="note" /></mat-form-field>
          <button mat-flat-button color="primary" (click)="save()">تسجيل حركة</button>
        </div>
      </mat-card>

      <mat-card class="card">
        @for (entry of entries(); track entry.id) {
          <div class="ledger-row">
            <div>
              <div class="name">{{ typeLabel(entry.type) }}</div>
              <div class="muted"><span class="ltr">{{ entry.date }}</span>{{ entry.note ? ' · ' + entry.note : '' }}</div>
            </div>
            <span class="spacer"></span>
            <span [class]="store.statusClass(entry.status)">{{ store.statusLabel(entry.status) }}</span>
            <div class="amount" [class.neg]="entry.amount < 0">{{ store.fmt(entry.amount) }}</div>
          </div>
        } @empty {
          <div style="padding:24px" class="muted">مفيش حركات على الحساب ده</div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .clickable { cursor: pointer; }
      .form-row { display: flex; gap: 12px; flex-wrap: wrap; align-items: center; padding: 14px 16px; }
      .form-row mat-form-field { flex: 1 1 150px; }
      .ledger-row { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); }
      .ledger-row:last-child { border-bottom: none; }
      .name { font-weight: 600; font-size: 14px; }
      .amount { font-weight: 700; min-width: 120px; text-align: left; direction: ltr; }
      .amount.neg { color: var(--bad-fg); }
    `,
  ],
})
export class AccountsComponent {
  readonly store = inject(StoreService);
  readonly selected = signal('drv-1');
  readonly types: { value: LedgerType; label: string }[] = [
    { value: 'commission', label: 'عمولة' },
    { value: 'payment', label: 'دفعة' },
    { value: 'advance', label: 'سلفة' },
    { value: 'deduction', label: 'خصم' },
    { value: 'bonus', label: 'مكافأة' },
  ];
  type: LedgerType = 'payment';
  amount = 500;
  note = '';
  readonly entries = computed(() => this.store.ledgerFor(this.selected()));
  typeLabel(type: LedgerType): string {
    return this.types.find((option) => option.value === type)?.label ?? type;
  }
  save(): void {
    this.store.addLedgerEntry({ driverId: this.selected(), type: this.type, amount: Number(this.amount) || 0, note: this.note });
    this.note = '';
  }
}
