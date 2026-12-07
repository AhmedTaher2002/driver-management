import { Component, inject, signal } from '@angular/core';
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
export class SettingsComponent {
  readonly store = inject(StoreService);
  readonly server = inject(ServerService);
  readonly draft = signal(this.server.apiBase());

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
