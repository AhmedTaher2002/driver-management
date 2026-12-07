import { Component, inject } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-sync',
  standalone: true,
  imports: [MatCardModule, MatButtonModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">مركز المزامنة</h1>
          <div class="page-sub">مزامنة مباشرة بين الأجهزة (P2P) من غير سيرفر — كل تعديل بيتسجل في طابور ويتبعت</div>
        </div>
        <button mat-flat-button color="primary">مزامنة الآن</button>
      </div>

      <div class="grid" style="margin-bottom:20px">
        <mat-card class="stat"><div class="label">تعديلات مستنية الإرسال</div><div class="value">{{ store.outboxPending() }}</div></mat-card>
        <mat-card class="stat"><div class="label">أجهزة مربوطة</div><div class="value">{{ store.pairedDevices().length }}</div></mat-card>
        <mat-card class="stat"><div class="label">آخر مزامنة</div><div class="value" style="font-size:16px">قبل 12 دقيقة</div></mat-card>
      </div>

      <mat-card class="card" style="margin-bottom:18px">
        <div style="padding:16px 16px 4px;font-weight:700">الأجهزة المربوطة</div>
        @for (device of store.pairedDevices(); track device.name) {
          <div class="line">
            <div>
              <div class="name">{{ device.name }}</div>
              <div class="muted">الدور: {{ device.role }} · اتربط {{ device.pairedAt }} · آخر مزامنة {{ device.lastSync }}</div>
            </div>
            <span class="spacer"></span>
            <span class="chip ok">موثوق</span>
          </div>
        }
      </mat-card>

      <mat-card class="card">
        <div style="padding:16px 16px 4px;font-weight:700">طابور الإرسال</div>
        <div class="line"><div class="name">رحلة TRP-20261204-0002</div><span class="spacer"></span><span class="chip warn">مستنية</span></div>
        <div class="line"><div class="name">مصروف صيانة 1,200 ج.م</div><span class="spacer"></span><span class="chip warn">مستنية</span></div>
        <div class="line"><div class="name">حركة حساب: سلفة 100 ج.م</div><span class="spacer"></span><span class="chip warn">مستنية</span></div>
      </mat-card>

      <div class="notice" style="margin-top:18px">
        المزامنة الحقيقية بتستخدم مفاتيح تشفير على كل جهاز، والتبادل بيحصل على نفس الشبكة المحلية. النسخة دي عرض للواجهة بس.
      </div>
    </div>
  `,
  styles: [
    `
      .line { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); }
      .line:last-child { border-bottom: none; }
      .name { font-weight: 600; font-size: 14px; }
    `,
  ],
})
export class SyncComponent {
  readonly store = inject(StoreService);
}
