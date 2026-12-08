import { Component, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-setup',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule],
  template: `
    <div class="wrap">
      <mat-card class="card-box">
        <div class="head">
          <i class="fa-solid fa-user-shield brand-icon"></i>
          <h1>إعداد أول مرة</h1>
          <p>أنشئ حساب السوبر أدمن. ده الحساب الوحيد اللي بيضيف أصحاب العربيات.</p>
        </div>

        <div class="fields">
          <mat-form-field appearance="outline"><mat-label>الاسم بالكامل</mat-label><input matInput [(ngModel)]="name" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>اسم المستخدم أو الإيميل</mat-label><input matInput [(ngModel)]="identifier" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>كلمة المرور</mat-label><input matInput type="password" [(ngModel)]="password" /></mat-form-field>
          <mat-form-field appearance="outline"><mat-label>تأكيد كلمة المرور</mat-label><input matInput type="password" [(ngModel)]="confirm" /></mat-form-field>
          @if (error()) {
            <div class="error"><i class="fa-solid fa-circle-exclamation"></i>{{ error() }}</div>
          }
          <button mat-flat-button color="primary" class="submit" (click)="create()">إنشاء السوبر أدمن</button>
        </div>

        <p class="note">
          الشاشة دي بتظهر مرة واحدة. بعد ما الحساب يتعمل بتختفي وميفضلش غير تسجيل الدخول العادي.
        </p>
      </mat-card>
    </div>
  `,
  styles: [
    `
      .wrap { min-height: 100dvh; display: grid; place-items: center; padding: 28px 16px; background: var(--bg); }
      .card-box { width: 100%; max-width: 440px; padding: 26px 24px; border-radius: 20px; }
      .head { text-align: center; }
      .brand-icon { font-size: 26px; color: var(--accent); }
      .head h1 { font-size: 23px; margin: 10px 0 6px; }
      .head p { color: var(--muted); font-size: 13px; margin: 0 0 18px; line-height: 1.6; }
      .fields { display: flex; flex-direction: column; gap: 4px; }
      .fields mat-form-field { width: 100%; }
      .submit { height: 44px; font-size: 15px; margin-top: 4px; }
      .error { display: flex; align-items: center; gap: 8px; padding: 10px 12px; border-radius: 12px; background: var(--bad-bg); color: var(--bad-fg); font-size: 13px; }
      .note { margin: 18px 0 0; font-size: 11.5px; color: var(--muted); text-align: center; line-height: 1.7; }
    `,
  ],
})
export class SetupComponent {
  private readonly store = inject(StoreService);
  private readonly router = inject(Router);

  name = '';
  identifier = '';
  password = '';
  confirm = '';
  readonly error = signal('');

  create(): void {
    if (!this.name.trim() || !this.identifier.trim()) {
      this.error.set('الاسم واسم المستخدم والإيميل مطلوبين');
      return;
    }
    if (this.password.length < 6) {
      this.error.set('كلمة المرور ٦ حروف على الأقل');
      return;
    }
    if (this.password !== this.confirm) {
      this.error.set('كلمتين المرور مش زي بعض');
      return;
    }
    this.store.createSuperAdmin({ name: this.name, identifier: this.identifier, password: this.password });
    void this.router.navigate(['/owners']);
  }
}
