import { Component, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-owners',
  standalone: true,
  imports: [FormsModule, RouterLink, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule],
  template: `
    <div class="page">
      <section class="hero">
        <div class="hero-copy">
          <h1 class="hero-title">الملاك</h1>
          <div class="hero-sub">السوبر أدمن بس هو اللي بيضيف الملاك. كل مالك بيدخل «أدمن (صاحب العربية)» على عربياته وسواقينه لوحده.</div>
        </div>
      </section>

      @if (!isSuper()) {
        <mat-card class="card">
          <div style="padding:22px" class="muted">
            الصفحة دي للسوبر أدمن بس. لو انت مالك بتشوف عربياتك وسواقينك من القايمة الجانبية.
          </div>
        </mat-card>
      } @else {
        <mat-card class="card" style="margin-bottom:18px">
          <div class="form-head">
            <i class="fa-solid fa-user-plus"></i>
            <span>إضافة مالك جديد</span>
          </div>
          <div class="form-row">
            <mat-form-field appearance="outline"><mat-label>اسم الشركة أو المؤسسة</mat-label><input matInput [(ngModel)]="company" placeholder="شركة النيل للنقل" /></mat-form-field>
            <mat-form-field appearance="outline"><mat-label>اسم المالك</mat-label><input matInput [(ngModel)]="name" placeholder="أحمد صابر" /></mat-form-field>
            <mat-form-field appearance="outline"><mat-label>الموبايل</mat-label><input matInput [(ngModel)]="phone" placeholder="0100 000 0000" /></mat-form-field>
            <mat-form-field appearance="outline"><mat-label>الإيميل</mat-label><input matInput [(ngModel)]="email" placeholder="owner@company.eg" /></mat-form-field>
            <mat-form-field appearance="outline"><mat-label>المدينة</mat-label><input matInput [(ngModel)]="city" placeholder="القاهرة" /></mat-form-field>
            <button mat-flat-button color="primary" [disabled]="!canSave()" (click)="save()">إضافة مالك</button>
          </div>
          @if (lastAdded()) {
            <div class="saved">
              <i class="fa-solid fa-circle-check"></i>
              <span>تمت إضافة {{ lastAdded() }} — بقى ليه حساب أدمن لوحده</span>
            </div>
          }
        </mat-card>

        <div class="owners">
          @for (owner of store.owners(); track owner.id) {
            <mat-card class="owner-card">
              <div class="owner-top">
                <div class="avatar"><i class="fa-solid fa-building"></i></div>
                <div>
                  <div class="company">{{ owner.company }}</div>
                  <div class="muted">{{ owner.name }} · {{ owner.city }}</div>
                </div>
                <span class="spacer"></span>
                <span [class]="owner.active ? 'chip ok' : 'chip bad'">{{ owner.active ? 'نشط' : 'موقوف' }}</span>
              </div>

              <div class="owner-meta">
                <div><i class="fa-solid fa-phone"></i><span class="ltr">{{ owner.phone }}</span></div>
                <div><i class="fa-solid fa-envelope"></i><span class="ltr">{{ owner.email }}</span></div>
                <div><i class="fa-solid fa-calendar-plus"></i><span>اتضاف {{ owner.createdAt }}</span></div>
              </div>

              <div class="owner-stats">
                <div><span class="num">{{ stats(owner.id).vehicles }}</span><span class="lbl">عربية</span></div>
                <div><span class="num">{{ stats(owner.id).drivers }}</span><span class="lbl">سواق</span></div>
                <div><span class="num">{{ stats(owner.id).trips }}</span><span class="lbl">رحلة</span></div>
                <div><span class="num">{{ store.fmt(stats(owner.id).revenue) }}</span><span class="lbl">إيراد معتمد</span></div>
              </div>

              <div class="owner-actions">
                <button mat-stroked-button (click)="store.toggleOwner(owner.id)">{{ owner.active ? 'إيقاف الحساب' : 'تفعيل الحساب' }}</button>
                <span class="hint"><i class="fa-solid fa-key"></i>بيدخل بإيميله {{ owner.email }}</span>
              </div>
            </mat-card>
          }
        </div>
      }
    </div>
  `,
  styles: [
    `
      .form-head { display: flex; align-items: center; gap: 10px; padding: 16px 16px 0; font-weight: 700; font-size: 15px; }
      .form-head i { color: var(--accent); }
      .form-row { display: flex; gap: 12px; flex-wrap: wrap; align-items: center; padding: 14px 16px; }
      .form-row mat-form-field { flex: 1 1 170px; }
      .saved { display: flex; align-items: center; gap: 8px; margin: 0 16px 16px; padding: 10px 12px; border-radius: 12px; background: var(--ok-bg); color: var(--ok-fg); font-size: 13px; }
      .owners { display: grid; grid-template-columns: repeat(auto-fill, minmax(330px, 1fr)); gap: 16px; }
      .owner-card { padding: 16px; }
      .owner-top { display: flex; align-items: center; gap: 12px; }
      .avatar { width: 42px; height: 42px; border-radius: 12px; background: var(--accent-soft); color: var(--accent); display: grid; place-items: center; font-size: 17px; }
      .company { font-weight: 700; font-size: 15px; }
      .owner-meta { display: flex; flex-direction: column; gap: 6px; margin: 14px 0; font-size: 12.5px; color: var(--muted); }
      .owner-meta i { width: 16px; color: var(--ink-soft); margin-inline-end: 6px; }
      .owner-stats { display: grid; grid-template-columns: repeat(2, 1fr); gap: 10px; padding: 12px; border-radius: 12px; background: var(--surface); }
      .owner-stats .num { display: block; font-weight: 700; font-size: 15px; }
      .owner-stats .lbl { font-size: 11.5px; color: var(--muted); }
      .owner-actions { display: flex; gap: 8px; flex-wrap: wrap; margin-top: 14px; }
      .owner-actions button, .owner-actions a { display: inline-flex; align-items: center; gap: 6px; font-size: 13px; }
      .spacer { flex: 1 1 auto; }
      .hint { display: inline-flex; align-items: center; gap: 6px; font-size: 11.5px; color: var(--muted); }
      .hint i { color: var(--accent); }
    `,
  ],
})
export class OwnersComponent {
  readonly store = inject(StoreService);

  readonly isSuper = computed(() => this.store.role() === 'super');
  readonly lastAdded = signal('');

  company = '';
  name = '';
  phone = '';
  email = '';
  city = '';

  canSave(): boolean {
    return this.company.trim().length > 0 && this.name.trim().length > 0 && this.phone.trim().length > 0;
  }

  stats(ownerId: string) {
    return this.store.ownerStats(ownerId);
  }

  save(): void {
    if (!this.canSave()) return;
    const owner = this.store.addOwner({
      company: this.company,
      name: this.name,
      phone: this.phone,
      email: this.email,
      city: this.city,
    });
    this.lastAdded.set(owner.company);
    this.company = '';
    this.name = '';
    this.phone = '';
    this.email = '';
    this.city = '';
  }

}
