import { Component, inject } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-tracking',
  standalone: true,
  imports: [MatCardModule, MatButtonModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">أجهزة التتبع</h1>
          <div class="page-sub">أجهزة eTrack المرتبطة بالعربيات وحالتها آخر مرة</div>
        </div>
        <button mat-stroked-button>تحديث الأجهزة</button>
      </div>

      <div class="notice" style="margin-bottom:18px">
        ده عرض بيانات تجريبية. الربط الحقيقي مع eTrack لسه مااتجربش على حساب فعلي، فالأرقام والحالات هنا ثابتة للعرض بس.
      </div>

      <div class="grid-2">
        @for (device of store.visibleDevices(); track device.imei) {
          <mat-card class="card">
            <div style="padding:16px">
              <div class="row">
                <div>
                  <div class="name">{{ device.name }}</div>
                  <div class="muted">IMEI {{ device.imei }} · {{ device.plate }}</div>
                </div>
                <span class="spacer"></span>
                <span [class]="device.online ? 'chip ok' : 'chip bad'">{{ device.online ? 'متصل' : 'غير متصل' }}</span>
              </div>
              <div class="metrics">
                <div><div class="muted">السرعة</div><div class="metric">{{ device.speedKph }} كم/س</div></div>
                <div><div class="muted">الكونتاكت</div><div class="metric">{{ device.accOn ? 'مفتوح' : 'مقفول' }}</div></div>
                <div><div class="muted">آخر ظهور</div><div class="metric">{{ device.lastSeen }}</div></div>
                <div><div class="muted">العربية</div><div class="metric">{{ device.vehicleId ? store.vehicleLabel(device.vehicleId) : 'غير مرتبطة' }}</div></div>
              </div>
            </div>
          </mat-card>
        }
      </div>
    </div>
  `,
  styles: [
    `
      .name { font-weight: 700; font-size: 15px; }
      .metrics { display: grid; grid-template-columns: repeat(auto-fit, minmax(110px, 1fr)); gap: 12px; margin-top: 16px; }
      .metric { font-weight: 600; font-size: 13px; margin-top: 2px; }
    `,
  ],
})
export class TrackingComponent {
  readonly store = inject(StoreService);
}
