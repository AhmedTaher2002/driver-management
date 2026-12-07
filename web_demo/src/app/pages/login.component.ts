import { Component, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { RouterLink } from '@angular/router';
import { DEMO_PASSWORD, StoreService } from '../data/store.service';

@Component({
  selector: 'app-login',
  standalone: true,
  imports: [FormsModule, RouterLink, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule],
  template: `
    <div class="wrap">
      <mat-card class="login-card">
        <div class="head">
          <i class="fa-solid fa-truck-fast brand-icon"></i>
          <h1>إدارة السواقين</h1>
          <p>دخول واحد لكل الأدوار — النظام بيعرف دورك من حسابك ويفتحلك صفحاتك بس.</p>
        </div>

        <div class="fields">
          <mat-form-field appearance="outline">
            <mat-label>الإيميل أو الموبايل</mat-label>
            <input matInput [(ngModel)]="identifier" (keyup.enter)="submit()" placeholder="name@company.eg" />
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>كلمة المرور</mat-label>
            <input matInput type="password" [(ngModel)]="password" (keyup.enter)="submit()" />
          </mat-form-field>
          @if (error()) {
            <div class="error"><i class="fa-solid fa-circle-exclamation"></i>{{ error() }}</div>
          }
          <button mat-flat-button color="primary" class="submit" (click)="submit()">دخول</button>
        </div>

        @if (!store.superAdminExists()) {
          <div class="setup-hint">
            <i class="fa-solid fa-user-shield"></i>
            <span>لسه مفيش حساب سوبر أدمن على النسخة دي.</span>
            <a mat-flat-button color="primary" routerLink="/setup">إعداد أول مرة</a>
          </div>
        }

        <div class="demo">
          <div class="demo-title">حسابات النسخة التجريبية (كلمة المرور {{ demoPassword }})</div>
          @if (store.superAdminExists()) {
            <div class="demo-row"><span class="role">سوبر أدمن</span><span class="ltr">{{ store.superAdmin()?.identifier }}</span></div>
          }
          @for (owner of store.owners(); track owner.id) {
            <div class="demo-row"><span class="role">أدمن (صاحب العربية)</span><span class="ltr">{{ owner.email }}</span></div>
          }
          <div class="demo-row"><span class="role">السواق</span><span class="ltr">0100 123 4567</span></div>
        </div>
      </mat-card>
      <p class="foot">مفيش سيرفر: البيانات تجريبية، والصلاحيات متطبقة على مستوى البيانات نفسها مش على إخفاء اللينكات بس.</p>
    </div>
  `,
  styles: [
    `
      .wrap { min-height: 100dvh; display: grid; place-items: center; padding: 28px 16px; background: var(--bg); }
      .login-card { width: 100%; max-width: 440px; padding: 26px 24px; border-radius: 20px; }
      .head { text-align: center; }
      .brand-icon { font-size: 26px; color: var(--accent); }
      .head h1 { font-size: 24px; margin: 10px 0 6px; }
      .head p { color: var(--muted); font-size: 13px; margin: 0 0 18px; line-height: 1.6; }
      .fields { display: flex; flex-direction: column; gap: 6px; }
      .fields mat-form-field { width: 100%; }
      .submit { height: 44px; font-size: 15px; }
      .error { display: flex; align-items: center; gap: 8px; padding: 10px 12px; border-radius: 12px; background: var(--bad-bg); color: var(--bad-fg); font-size: 13px; }
      .setup-hint { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; margin-top: 16px; padding: 12px; border-radius: 12px; background: var(--accent-soft); color: var(--ink-soft); font-size: 12.5px; }
      .setup-hint i { color: var(--accent); }
      .demo { margin-top: 20px; padding-top: 16px; border-top: 1px solid var(--line); }
      .demo-title { font-size: 12px; color: var(--muted); margin-bottom: 8px; }
      .demo-row { display: flex; justify-content: space-between; gap: 10px; font-size: 12.5px; padding: 5px 0; }
      .demo-row .role { color: var(--ink-soft); }
      .foot { margin-top: 14px; font-size: 11.5px; color: var(--muted); text-align: center; max-width: 440px; }
      @media (max-width: 480px) { .login-card { padding: 20px 16px; } }
    `,
  ],
})
export class LoginComponent {
  readonly store = inject(StoreService);
  private readonly router = inject(Router);
  readonly demoPassword = DEMO_PASSWORD;

  identifier = '';
  password = '';
  readonly error = signal('');

  submit(): void {
    const result = this.store.login(this.identifier, this.password);
    if (!result.ok) {
      this.error.set(result.message ?? 'مش عارفين ندخلك');
      return;
    }
    this.error.set('');
    void this.router.navigate([this.store.homeFor(this.store.role())]);
  }
}
