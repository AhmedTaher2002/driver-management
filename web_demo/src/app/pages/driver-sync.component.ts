import { Component, inject, signal } from '@angular/core';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatIconModule } from '@angular/material/icon';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-driver-sync',
  standalone: true,
  imports: [MatCardModule, MatButtonModule, MatIconModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">المزامنة</h1>
          <div class="page-sub">اللي اتسجل على الجهاز بيتبعت لجهاز المدير على نفس الواي فاي</div>
        </div>
      </div>

      <div class="grid">
        <div class="stat"><div class="label">عمليات مستنية</div><div class="value">{{ store.pendingOutbox().length }}</div></div>
        <div class="stat"><div class="label">آخر مزامنة</div><div class="value small">{{ lastSync() }}</div></div>
      </div>

      <mat-card class="card block">
        <button mat-flat-button color="primary" [disabled]="!store.pendingOutbox().length" (click)="sync()">
          <i class="fa-solid fa-arrows-rotate"></i> مزامنة الآن
        </button>
        @if (message()) { <div class="notice ok-note">{{ message() }}</div> }
        <div class="muted hint">مفيش نت؟ مفيش مشكلة. كل عملية بتتحفظ على الجهاز وبتتبعت أول ما ترجع على الشبكة.</div>
      </mat-card>

      <h2 class="section">طابور المزامنة</h2>
      <mat-card class="card">
        @for (item of store.outbox(); track item.id) {
          <div class="line">
            <div>
              <div class="strong">{{ item.label }}</div>
              <div class="muted"><span class="ltr">{{ item.at }}</span></div>
            </div>
            <span [class]="item.status === 'sent' ? 'chip ok' : 'chip warn'">{{ item.status === 'sent' ? 'اتبعتت' : 'مستنية' }}</span>
          </div>
        } @empty {
          <div class="empty muted">الطابور فاضي</div>
        }
      </mat-card>

      <h2 class="section">أجهزة مربوطة</h2>
      <mat-card class="card">
        @for (device of store.pairedDevices(); track device.name) {
          <div class="line">
            <div>
              <div class="strong">{{ device.name }}</div>
              <div class="muted">{{ device.role }} · آخر مزامنة {{ device.lastSync }}</div>
            </div>
            <span class="chip ok">مربوط</span>
          </div>
        }
      </mat-card>
    </div>
  `,
  styles: [
    `
      .block { padding: 16px; margin-top: 16px; }
      .hint { margin-top: 12px; font-size: 12px; }
      .ok-note { margin-top: 12px; background: var(--ok-bg); border-color: var(--line); color: var(--ok-fg); }
      .section { font-size: 15px; margin: 22px 0 10px; }
      .line { display: flex; align-items: center; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--soft-2); }
      .line:last-child { border-bottom: none; }
      .line > div:first-child { flex: 1 1 auto; }
      .strong { font-weight: 600; font-size: 13px; }
      .value.small { font-size: 15px; }
      .empty { padding: 22px 16px; }
    `,
  ],
})
export class DriverSyncComponent {
  readonly store = inject(StoreService);
  readonly message = signal('');
  readonly lastSync = signal('قبل 12 دقيقة');

  sync(): void {
    const count = this.store.syncNow();
    this.lastSync.set('الآن');
    this.message.set(`تمت مزامنة ${count} عملية. مفيش تكرار: كل عملية ليها رقم واحد.`);
  }
}
