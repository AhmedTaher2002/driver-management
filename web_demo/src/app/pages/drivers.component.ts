import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-drivers',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">{{ isOwner() ? 'سواقيني' : 'السواقين' }}</h1>
          <div class="page-sub">
            @if (isOwner()) {
              السواقين اللي بتضيفهم انت بس — كل مالك بيدير سواقينه لوحده
            } @else {
              كل سواقين الملاك — الإضافة بتبقى من حساب المالك
            }
          </div>
        </div>
      </div>

      @if (isOwner()) {
        <mat-card class="card" style="margin-bottom:18px">
          <div class="form-row">
            <mat-form-field appearance="outline"><mat-label>الاسم بالكامل</mat-label><input matInput [(ngModel)]="name" /></mat-form-field>
            <mat-form-field appearance="outline"><mat-label>رقم الموبايل</mat-label><input matInput [(ngModel)]="phone" /></mat-form-field>
            <mat-form-field appearance="outline"><mat-label>رقم الرخصة</mat-label><input matInput [(ngModel)]="licence" /></mat-form-field>
            <button mat-flat-button color="primary" [disabled]="name.trim().length === 0" (click)="save()">إضافة سواق</button>
          </div>
          @if (lastAdded()) {
            <div class="saved">
              <i class="fa-solid fa-circle-check"></i>
              <span>تمت إضافة {{ lastAdded() }} على حساب {{ store.scopeOwner()?.company }}</span>
            </div>
          }
        </mat-card>
      } @else {
        <mat-card class="card" style="margin-bottom:18px">
          <div style="padding:16px" class="muted">
            السوبر أدمن بيضيف الملاك بس. السواقين بيتضافوا من حساب المالك نفسه عشان يفضل كل حساب معزول.
          </div>
        </mat-card>
      }

      <mat-card class="card">
        @for (driver of store.visibleDrivers(); track driver.id) {
          <div class="driver-row">
            <div class="avatar">{{ driver.name.charAt(0) }}</div>
            <div>
              <div class="name">{{ driver.name }}</div>
              <div class="muted">{{ driver.phone }} · رخصة {{ driver.licence }}</div>
              @if (!isOwner()) {
                <div class="owner-line"><i class="fa-solid fa-building"></i>{{ ownerLabel(driver.ownerId) }}</div>
              }
            </div>
            <span class="spacer"></span>
            <span [class]="driver.active ? 'chip ok' : 'chip bad'">{{ driver.active ? 'شغال' : 'موقوف' }}</span>
            <button mat-stroked-button (click)="store.toggleDriver(driver.id)">{{ driver.active ? 'إيقاف' : 'تفعيل' }}</button>
          </div>
        } @empty {
          <div style="padding:20px" class="muted">مفيش سواقين على الحساب ده لسه.</div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .form-row { display: flex; gap: 12px; flex-wrap: wrap; align-items: center; padding: 14px 16px; }
      .form-row mat-form-field { flex: 1 1 180px; }
      .saved { display: flex; align-items: center; gap: 8px; margin: 0 16px 16px; padding: 10px 12px; border-radius: 12px; background: var(--ok-bg); color: var(--ok-fg); font-size: 13px; }
      .driver-row { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); }
      .driver-row:last-child { border-bottom: none; }
      .avatar { width: 38px; height: 38px; border-radius: 50%; background: var(--accent-soft); color: var(--accent); display: grid; place-items: center; font-weight: 700; }
      .name { font-weight: 600; font-size: 14px; }
      .owner-line { display: flex; align-items: center; gap: 6px; margin-top: 4px; font-size: 11.5px; color: var(--muted); }
      .owner-line i { color: var(--accent); }
      .spacer { flex: 1 1 auto; }
    `,
  ],
})
export class DriversComponent {
  readonly store = inject(StoreService);
  readonly isOwner = computed(() => this.store.role() === 'owner');
  readonly lastAdded = signal('');
  name = '';
  phone = '';
  licence = '';

  ownerLabel(ownerId: string): string {
    return this.store.owners().find((owner) => owner.id === ownerId)?.company ?? 'غير معروف';
  }

  save(): void {
    const ownerId = this.store.currentOwnerId();
    if (!ownerId) return;
    this.store.addDriver({ name: this.name, phone: this.phone, licence: this.licence, ownerId });
    this.lastAdded.set(this.name);
    this.name = '';
    this.phone = '';
    this.licence = '';
  }
}
