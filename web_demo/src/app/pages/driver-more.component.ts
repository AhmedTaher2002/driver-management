import { Component, inject } from '@angular/core';
import { Router } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatIconModule } from '@angular/material/icon';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-driver-more',
  standalone: true,
  imports: [MatCardModule, MatButtonModule, MatIconModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">إعداداتي</h1>
          <div class="page-sub">بياناتي والعربية اللي معايا وإعدادات الجهاز</div>
        </div>
      </div>

      <mat-card class="card block">
        <div class="line"><span class="muted">الاسم</span><span>{{ store.me()?.name }}</span></div>
        <div class="line"><span class="muted">الموبايل</span><span class="ltr">{{ store.me()?.phone }}</span></div>
        <div class="line"><span class="muted">رخصة القيادة</span><span class="ltr">{{ store.me()?.licence }}</span></div>
        <div class="line"><span class="muted">العربية</span><span>{{ store.myVehicle()?.name }} · {{ store.myVehicle()?.plate }}</span></div>
      </mat-card>

      <mat-card class="card block">
        <div class="line">
          <span>الوضع الليلي</span>
          <button mat-stroked-button (click)="store.toggleTheme()">
            <i class="fa-solid" [class.fa-sun]="store.theme() === 'dark'" [class.fa-moon]="store.theme() !== 'dark'"></i>
            {{ store.theme() === 'dark' ? 'فاتح' : 'ليلي' }}
          </button>
        </div>
        <div class="line"><span>اللغة</span><span class="muted">عربي</span></div>
        <div class="line"><span>قفل التطبيق بـPIN</span><span class="muted">مفعّل</span></div>
      </mat-card>

      <mat-card class="card block">
        <div class="line">
          <span>تغيير الدور</span>
          <button mat-stroked-button (click)="switchRole()">رجوع لشاشة البداية</button>
        </div>
      </mat-card>

      <p class="muted foot">دي نسخة عرض للواجهة ببيانات تجريبية. التطبيق الحقيقي للموبايل (Flutter) فيه نفس الشاشات دي مع قاعدة بيانات مشفرة ومزامنة فعلية.</p>
    </div>
  `,
  styles: [
    `
      .block { padding: 4px 16px; margin-bottom: 14px; }
      .line { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 12px 0; border-bottom: 1px solid var(--soft-2); font-size: 13px; }
      .line:last-child { border-bottom: none; }
      .foot { margin-top: 18px; font-size: 12px; line-height: 1.7; }
    `,
  ],
})
export class DriverMoreComponent {
  readonly store = inject(StoreService);
  private readonly router = inject(Router);

  switchRole(): void {
    this.store.logout();
    void this.router.navigate(['/login']);
  }
}
