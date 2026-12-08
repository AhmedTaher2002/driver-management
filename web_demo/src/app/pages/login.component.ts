import { Component, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { Router } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { RouterLink } from '@angular/router';
import { ServerService } from '../data/server.service';
import { StoreService } from '../data/store.service';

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
            <mat-label>اسم المستخدم أو الإيميل</mat-label>
            <input matInput [(ngModel)]="identifier" (keyup.enter)="submit()" dir="ltr"
                   placeholder="ahmed.taher أو name@company.eg" autocomplete="username" />
          </mat-form-field>
          <mat-form-field appearance="outline">
            <mat-label>كلمة المرور</mat-label>
            <input matInput type="password" [(ngModel)]="password" (keyup.enter)="submit()"
                   autocomplete="current-password" />
          </mat-form-field>
          @if (error()) {
            <div class="error"><i class="fa-solid fa-circle-exclamation"></i>{{ error() }}</div>
          }
          <button mat-flat-button color="primary" class="submit" (click)="submit()" [disabled]="busy()">
            {{ busy() ? 'بنحاول…' : 'دخول' }}
          </button>
        </div>

        @if (server.apiBase()) {
          <div class="setup-hint">
            <i class="fa-solid fa-server"></i>
            <span>السيرفر: <span class="ltr">{{ server.apiBase() }}</span></span>
            <button mat-button type="button" (click)="checkServer()">اختبار الاتصال</button>
            @if (server.status() !== 'unknown') {
              <span class="server-state">{{ server.message() }}</span>
            }
          </div>
        } @else if (server.configState() === 'failed') {
          <div class="setup-hint">
            <i class="fa-solid fa-plug-circle-xmark"></i>
            <span>مش قادر أوصل للسيرفر — اتأكد من النت وجرّب تحدّث الصفحة.</span>
          </div>
        } @else {
          <div class="setup-hint">
            <i class="fa-solid fa-circle-info"></i>
            <span>نسخة عرض محلية من غير سيرفر: الدخول هنا تجريبي، والحسابات الحقيقية على السيرفر من التطبيق.</span>
          </div>
        }
      </mat-card>
      <p class="foot">نسخة عرض للواجهة: البيانات هنا محلية وتجريبية، والصلاحيات متطبقة على مستوى البيانات نفسها مش على إخفاء اللينكات بس.</p>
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
      .ltr { direction: ltr; unicode-bidi: embed; }
      .server-state { width: 100%; font-size: 12px; color: var(--ink-soft); }
      .foot { margin-top: 14px; font-size: 11.5px; color: var(--muted); text-align: center; max-width: 440px; }
      @media (max-width: 480px) { .login-card { padding: 20px 16px; } }
    `,
  ],
})
export class LoginComponent {
  readonly store = inject(StoreService);
  readonly server = inject(ServerService);
  private readonly router = inject(Router);

  identifier = '';
  password = '';
  readonly error = signal('');
  readonly busy = signal(false);

  constructor() {
    // لو فيه سيرفر متسجل، بنسأله عن حالته بدل ما نفترض إنه شغال.
    if (this.server.apiBase()) void this.server.check();
  }

  checkServer(): void {
    void this.server.check();
  }

  async submit(): Promise<void> {
    this.error.set('');

    // ممكن الصفحة تتفتح قبل ما config.json يوصل (نت بطيء أو أول زيارة). بنستناه
    // هنا بدل ما ندخل نسخة العرض المحلية ونقول «كلمة المرور غلط» على حساب حقيقي.
    if (!this.server.apiBase()) {
      this.busy.set(true);
      await this.server.loadConfig();
      this.busy.set(false);
    }

    // لو فيه سيرفر متسجل، الدخول بيتحقق منه هو - الرقم أو الإيميل زي ما هما.
    if (this.server.apiBase()) {
      this.busy.set(true);
      const result = await this.server.login(this.identifier, this.password);
      this.busy.set(false);
      if (!result.ok) {
        this.error.set(result.message ?? 'مش عارفين ندخلك');
        return;
      }
      this.store.enterFromServer(this.store.roleFromServer(this.server.account()?.role ?? 'super_admin'));
      void this.router.navigate([this.store.homeFor(this.store.role())]);
      return;
    }

    if (this.server.configState() === 'failed') {
      this.error.set('مش قادر أوصل للسيرفر — اتأكد من النت وجرّب تحدّث الصفحة.');
      return;
    }

    const result = this.store.login(this.identifier, this.password);
    if (!result.ok) {
      this.error.set(result.message ?? 'مش عارفين ندخلك');
      return;
    }
    void this.router.navigate([this.store.homeFor(this.store.role())]);
  }
}
