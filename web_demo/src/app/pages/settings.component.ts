import { Component, inject } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { StoreService } from '../data/store.service';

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
        <div class="line"><div class="name">السواقين</div><span class="spacer"></span><span class="muted">{{ store.visibleDrivers().length }}</span></div>
        <div class="line"><div class="name">العربيات</div><span class="spacer"></span><span class="muted">{{ store.visibleVehicles().length }}</span></div>
        <div class="line"><div class="name">الرحلات</div><span class="spacer"></span><span class="muted">{{ store.visibleTrips().length }}</span></div>
        <div class="line"><div class="name">حركات الحسابات</div><span class="spacer"></span><span class="muted">{{ store.visibleLedger().length }}</span></div>
      </mat-card>

      <div class="notice">
        دي نسخة عرض للواجهة بس: البيانات ثابتة في الملفات ومفيش قاعدة بيانات ولا مزامنة حقيقية. التطبيق الفعلي للموبايل مكتوب بـFlutter وفيه قاعدة بيانات مشفرة على الجهاز.
      </div>
    </div>
  `,
  styles: [
    `
      .line { display: flex; align-items: center; gap: 12px; padding: 14px 16px; border-bottom: 1px solid var(--soft-2); }
      .line:last-child { border-bottom: none; }
      .name { font-weight: 600; font-size: 14px; }
    `,
  ],
})
export class SettingsComponent {
  readonly store = inject(StoreService);
}
