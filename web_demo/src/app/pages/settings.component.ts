import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { StoreService } from '../data/store.service';
import { ServerService } from '../data/server.service';

@Component({
  selector: 'app-settings',
  standalone: true,
  imports: [MatCardModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">الإعدادات</h1>
          <div class="page-sub">بيانات الجهاز والنسخة والصلاحيات</div>
        </div>
      </div>

      @if (isSuper()) {
        <mat-card class="card" style="margin-bottom:18px">
          <div class="server-head">
            <div>
              <div class="name">تفاصيل الموقع</div>
              <div class="muted small">
                اسم النظام والشعار وبيانات التواصل اللي بتظهر لكل اللي بيدخل. السوبر أدمن بس هو اللي بيعدلها.
              </div>
            </div>
          </div>
          <div class="platform-form" style="display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:12px;padding:14px 18px 18px">
            <label>اسم النظام
              <input class="input" [value]="siteName()" (input)="siteName.set($any($event.target).value)" placeholder="إدارة السواقين" />
            </label>
            <label>الشعار (إيموجي أو رابط صورة)
              <input class="input" dir="ltr" [value]="siteLogo()" (input)="siteLogo.set($any($event.target).value)" placeholder="🚚" />
            </label>
            <label>تليفون التواصل
              <input class="input" dir="ltr" [value]="sitePhone()" (input)="sitePhone.set($any($event.target).value)" placeholder="01000000000" />
            </label>
            <label>العنوان
              <input class="input" [value]="siteAddress()" (input)="siteAddress.set($any($event.target).value)" placeholder="القاهرة" />
            </label>
            <label>ملاحظة عامة
              <input class="input" [value]="siteNote()" (input)="siteNote.set($any($event.target).value)" placeholder="شغالين من 8 لـ 6" />
            </label>
            <button class="btn primary" type="button" [disabled]="busy()" (click)="savePlatform()">حفظ تفاصيل الموقع</button>
          </div>
          @if (platformMessage()) {
            <div class="server-note small" [style.color]="platformFailed() ? 'var(--bad-fg)' : 'var(--ok-fg)'">
              {{ platformMessage() }}
            </div>
          }
        </mat-card>
      }

      <mat-card class="card" style="margin-bottom:18px">
        <div class="line"><div class="name">الدور الحالي</div><span class="spacer"></span><span class="muted">مدير</span></div>
        <div class="line"><div class="name">اللغة</div><span class="spacer"></span><span class="muted">العربية (RTL)</span></div>
        <div class="line"><div class="name">العملة</div><span class="spacer"></span><span class="muted">جنيه مصري (ج.م)</span></div>
        <div class="line"><div class="name">معرّف الجهاز</div><span class="spacer"></span><span class="muted" style="direction:ltr">dev-preview-001</span></div>
        <div class="line"><div class="name">نسخة العرض</div><span class="spacer"></span><span class="muted">Angular preview 1.0</span></div>
      </mat-card>

      <mat-card class="card" style="margin-bottom:18px">
        <div class="server-head">
          <div>
            <div class="name">عنوان السيرفر</div>
            <div class="muted small">عنوان الـAPI اللي الواجهة بتكلمه. سايبه فاضي = نسخة عرض محلية من غير سيرفر.</div>
          </div>
          <span class="badge" [class.ok]="server.status() === 'online'" [class.bad]="server.status() === 'offline'">
            {{ statusLabel() }}
          </span>
        </div>
        <div class="server-form">
          <input
            class="input"
            dir="ltr"
            type="url"
            placeholder="https://fleet-api.example.workers.dev"
            [value]="draft()"
            (input)="draft.set($any($event.target).value)"
          />
          <button class="btn primary" type="button" (click)="save()">حفظ</button>
          <button class="btn" type="button" (click)="check()" [disabled]="server.status() === 'checking'">
            {{ server.status() === 'checking' ? 'بيتحقق…' : 'اختبار الاتصال' }}
          </button>
        </div>
        @if (server.message()) {
          <div class="server-note muted small">{{ server.message() }}</div>
        }
        @if (server.lastCheck()) {
          <div class="server-note muted small">آخر اختبار: {{ server.lastCheck() }}</div>
        }
      </mat-card>

      <mat-card class="card" style="margin-bottom:18px">
        <div class="line"><div class="name">السواقين</div><span class="spacer"></span><span class="muted">{{ store.visibleDrivers().length }}</span></div>
        <div class="line"><div class="name">العربيات</div><span class="spacer"></span><span class="muted">{{ store.visibleVehicles().length }}</span></div>
        <div class="line"><div class="name">الرحلات</div><span class="spacer"></span><span class="muted">{{ store.visibleTrips().length }}</span></div>
        <div class="line"><div class="name">حركات الحسابات</div><span class="spacer"></span><span class="muted">{{ store.visibleLedger().length }}</span></div>
      </mat-card>

      <div class="notice">
        دي نسخة عرض للواجهة بس: البيانات اللي على الشاشة ثابتة في الملفات، ومفيش قاعدة بيانات ولا مزامنة حقيقية هنا.
        التطبيق الفعلي للموبايل مكتوب بـFlutter وفيه قاعدة بيانات على الجهاز، وهو اللي بيسجّل ويزامن.
        عنوان السيرفر فوق بيقول الواجهة توصل للـAPI ولا لأ، مش بيحوّل بيانات العرض لبيانات حقيقية.
      </div>
    </div>
  `,
  styles: [
    `
      .line { display: flex; align-items: center; gap: 12px; padding: 14px 16px; border-bottom: 1px solid var(--soft-2); }
      .line:last-child { border-bottom: none; }
      .name { font-weight: 600; font-size: 14px; }
      .small { font-size: 12px; }
      .server-head { display: flex; align-items: flex-start; gap: 12px; padding: 14px 16px 6px; }
      .server-form { display: flex; gap: 8px; padding: 6px 16px 12px; flex-wrap: wrap; }
      .input { flex: 1 1 260px; min-width: 200px; padding: 10px 12px; border: 1px solid var(--soft-2); border-radius: 8px; background: transparent; color: inherit; font: inherit; }
      .btn { padding: 10px 16px; border-radius: 8px; border: 1px solid var(--soft-2); background: transparent; color: inherit; font: inherit; cursor: pointer; }
      .btn.primary { border-color: transparent; background: var(--brand, #1f6feb); color: #fff; }
      .btn:disabled { opacity: 0.6; cursor: default; }
      .badge { padding: 4px 10px; border-radius: 999px; font-size: 12px; border: 1px solid var(--soft-2); white-space: nowrap; }
      .badge.ok { border-color: #2e7d32; color: #2e7d32; }
      .badge.bad { border-color: #c62828; color: #c62828; }
      .server-note { padding: 0 16px 10px; }
    `,
  ],
})
export class SettingsComponent implements OnInit {
  readonly store = inject(StoreService);
  readonly server = inject(ServerService);
  readonly draft = signal(this.server.apiBase());

  // تفاصيل الموقع: السوبر أدمن بس هو اللي بيعدلها.
  readonly isSuper = computed(() => this.store.role() === 'super');
  readonly siteName = signal('');
  readonly siteLogo = signal('');
  readonly sitePhone = signal('');
  readonly siteAddress = signal('');
  readonly siteNote = signal('');
  readonly platformMessage = signal('');
  readonly platformFailed = signal(false);
  readonly busy = signal(false);

  ngOnInit(): void {
    void this.loadPlatform();
  }

  async loadPlatform(): Promise<void> {
    if (!this.isSuper() || !this.server.token()) return;
    const result = await this.server.request<{
      settings: {
        site_name: string;
        site_logo: string;
        site_phone: string;
        site_address: string;
        site_note: string;
      };
    }>('GET', '/api/settings');
    if (!result.ok || !result.data) {
      this.platformFailed.set(true);
      this.platformMessage.set(result.message ?? 'مش قادرين نجيب تفاصيل الموقع.');
      return;
    }
    const settings = result.data.settings;
    this.siteName.set(settings.site_name ?? '');
    this.siteLogo.set(settings.site_logo ?? '');
    this.sitePhone.set(settings.site_phone ?? '');
    this.siteAddress.set(settings.site_address ?? '');
    this.siteNote.set(settings.site_note ?? '');
  }

  async savePlatform(): Promise<void> {
    if (this.busy()) return;
    this.busy.set(true);
    const result = await this.server.request('PUT', '/api/settings', {
      site_name: this.siteName(),
      site_logo: this.siteLogo(),
      site_phone: this.sitePhone(),
      site_address: this.siteAddress(),
      site_note: this.siteNote(),
    });
    this.busy.set(false);
    this.platformFailed.set(!result.ok);
    this.platformMessage.set(result.ok ? 'اتحفظت تفاصيل الموقع' : result.message ?? 'مش عارفين نحفظ.');
  }

  save(): void {
    this.server.setApiBase(this.draft());
    void this.server.check();
  }

  check(): void {
    void this.server.check();
  }

  statusLabel(): string {
    switch (this.server.status()) {
      case 'online':
        return 'متصل';
      case 'offline':
        return 'غير متصل';
      case 'checking':
        return 'بيتحقق';
      default:
        return 'مش متحقق';
    }
  }
}
