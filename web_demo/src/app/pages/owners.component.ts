import { Component, OnInit, computed, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { ServerService } from '../data/server.service';
import { StoreService } from '../data/store.service';

interface OwnerCounts {
  vehicles: number;
  drivers: number;
  trips: number;
  accounts: number;
}

interface OwnerRow {
  id: string;
  company: string;
  name: string;
  phone: string | null;
  email: string | null;
  active: boolean;
  createdAt: number;
  maxAdmins: number | null;
  maxDrivers: number | null;
  counts: OwnerCounts;
}

interface Footprint {
  owner: { id: string; company: string; name: string };
  counts: Record<string, number>;
}

/**
 * صفحة الإدارة الوحيدة للسوبر أدمن: الملاك، وحدود كل مالك (عدد الأدمنز وعدد
 * السواقين)، وإضافة مالك جديد بحساب أدمن بيدخل بيه على طول، وحذف مالك بكل
 * اللي عنده بعد ما الشاشة تقول بالظبط ايه اللي بيتشال وقد ايه.
 *
 * البيانات هنا من السيرفر نفسه (Worker)، مش من بيانات العرض.
 */
@Component({
  selector: 'app-owners',
  standalone: true,
  imports: [FormsModule, MatCardModule, MatButtonModule, MatFormFieldModule, MatInputModule],
  template: `
    <div class="page">
      <section class="hero">
        <div class="hero-copy">
          <h1 class="hero-title">الملاك</h1>
          <div class="hero-sub">
            هنا بتضيف المالك، وتحدد له كام أدمن وكام سواق، وتشوف حجم اللي عنده قبل ما تحذفه.
          </div>
        </div>
      </section>

      @if (!isSuper()) {
        <mat-card class="card">
          <div style="padding:22px" class="muted">
            الصفحة دي للسوبر أدمن بس. لو انت مالك بتشوف عربياتك وسواقينك من القايمة الجانبية.
          </div>
        </mat-card>
      } @else {
        <mat-card class="card" style="margin-bottom:18px">
          <div class="form-head">
            <i class="fa-solid fa-user-plus"></i>
            <span>إضافة مالك جديد</span>
          </div>
          <div class="form-row">
            <mat-form-field appearance="outline">
              <mat-label>اسم الشركة أو المؤسسة</mat-label>
              <input matInput [(ngModel)]="company" placeholder="شركة النيل للنقل" />
            </mat-form-field>
            <mat-form-field appearance="outline">
              <mat-label>اسم المالك</mat-label>
              <input matInput [(ngModel)]="name" placeholder="أحمد صابر" />
            </mat-form-field>
            <mat-form-field appearance="outline">
              <mat-label>موبايل المالك</mat-label>
              <input matInput [(ngModel)]="phone" placeholder="0100 000 0000" dir="ltr" />
            </mat-form-field>
            <mat-form-field appearance="outline">
              <mat-label>إيميل المالك</mat-label>
              <input matInput [(ngModel)]="email" placeholder="owner@company.eg" dir="ltr" />
            </mat-form-field>
          </div>

          <div class="form-head sub-head">
            <i class="fa-solid fa-key"></i>
            <span>حساب الأدمن اللي بيدخل بيه المالك</span>
          </div>
          <div class="form-row">
            <mat-form-field appearance="outline">
              <mat-label>اسم المستخدم</mat-label>
              <input matInput [(ngModel)]="adminUsername" placeholder="nile.admin" dir="ltr" />
            </mat-form-field>
            <mat-form-field appearance="outline">
              <mat-label>باسورد الأدمن</mat-label>
              <input matInput type="password" [(ngModel)]="adminPassword" autocomplete="new-password" />
            </mat-form-field>
          </div>

          <div class="form-head sub-head">
            <i class="fa-solid fa-sliders"></i>
            <span>الحدود (سيبه فاضي يعني بلا حد)</span>
          </div>
          <div class="form-row">
            <mat-form-field appearance="outline">
              <mat-label>أقصى عدد أدمنز</mat-label>
              <input matInput type="number" min="0" [(ngModel)]="maxAdmins" />
            </mat-form-field>
            <mat-form-field appearance="outline">
              <mat-label>أقصى عدد سواقين</mat-label>
              <input matInput type="number" min="0" [(ngModel)]="maxDrivers" />
            </mat-form-field>
            <button mat-flat-button color="primary" [disabled]="!canSave() || busy()" (click)="add()">
              إضافة مالك
            </button>
          </div>
          @if (formMessage()) {
            <div class="saved" [class.bad]="formFailed()">
              <i class="fa-solid" [class.fa-circle-check]="!formFailed()" [class.fa-circle-exclamation]="formFailed()"></i>
              <span>{{ formMessage() }}</span>
            </div>
          }
        </mat-card>

        @if (loadError()) {
          <mat-card class="card" style="margin-bottom:18px">
            <div style="padding:18px" class="muted">{{ loadError() }}</div>
          </mat-card>
        }

        <div class="owners">
          @for (owner of owners(); track owner.id) {
            <mat-card class="owner-card">
              <div class="owner-top">
                <div class="avatar"><i class="fa-solid fa-building"></i></div>
                <div>
                  <div class="company">{{ owner.company }}</div>
                  <div class="muted">{{ owner.name }}</div>
                </div>
                <span class="spacer"></span>
                <span [class]="owner.active ? 'chip ok' : 'chip bad'">{{ owner.active ? 'نشط' : 'موقوف' }}</span>
              </div>

              <div class="owner-meta">
                @if (owner.phone) {
                  <div><i class="fa-solid fa-phone"></i><span class="ltr">{{ owner.phone }}</span></div>
                }
                @if (owner.email) {
                  <div><i class="fa-solid fa-envelope"></i><span class="ltr">{{ owner.email }}</span></div>
                }
                <div><i class="fa-solid fa-calendar-plus"></i><span>اتضاف {{ date(owner.createdAt) }}</span></div>
              </div>

              <div class="owner-stats">
                <div>
                  <span class="num">{{ owner.counts.accounts }} / {{ limitText(owner.maxAdmins) }}</span>
                  <span class="lbl">أدمن</span>
                </div>
                <div>
                  <span class="num">{{ owner.counts.drivers }} / {{ limitText(owner.maxDrivers) }}</span>
                  <span class="lbl">سواق</span>
                </div>
                <div><span class="num">{{ owner.counts.vehicles }}</span><span class="lbl">عربية</span></div>
                <div><span class="num">{{ owner.counts.trips }}</span><span class="lbl">رحلة</span></div>
              </div>

              @if (editingId() === owner.id) {
                <div class="edit-box">
                  <div class="form-row">
                    <mat-form-field appearance="outline">
                      <mat-label>أقصى عدد أدمنز</mat-label>
                      <input matInput type="number" min="0" [(ngModel)]="editAdmins" />
                    </mat-form-field>
                    <mat-form-field appearance="outline">
                      <mat-label>أقصى عدد سواقين</mat-label>
                      <input matInput type="number" min="0" [(ngModel)]="editDrivers" />
                    </mat-form-field>
                  </div>
                  <div class="owner-actions">
                    <button mat-flat-button color="primary" [disabled]="busy()" (click)="saveLimits(owner)">
                      حفظ الحدود
                    </button>
                    <button mat-stroked-button (click)="editingId.set('')">إلغاء</button>
                  </div>
                </div>
              }

              @if (pending()?.owner?.id === owner.id) {
                <div class="danger-box">
                  <div class="danger-title">
                    <i class="fa-solid fa-triangle-exclamation"></i>
                    <span>هيتحذف نهائيًا: {{ owner.company }} وكل اللي تحته</span>
                  </div>
                  <ul class="danger-list">
                    @for (line of pendingLines(); track line) {
                      <li>{{ line }}</li>
                    }
                  </ul>
                  <div class="owner-actions">
                    <button mat-flat-button class="danger" [disabled]="busy()" (click)="confirmDelete()">
                      أيوه، احذف كل ده
                    </button>
                    <button mat-stroked-button (click)="pending.set(null)">إلغاء</button>
                  </div>
                </div>
              }

              <div class="owner-actions">
                <button mat-stroked-button (click)="startEdit(owner)">
                  <i class="fa-solid fa-sliders"></i>
                  تعديل الحدود
                </button>
                <button mat-stroked-button class="danger-outline" (click)="askDelete(owner)">
                  <i class="fa-solid fa-trash"></i>
                  حذف المالك
                </button>
              </div>
            </mat-card>
          } @empty {
            <mat-card class="card">
              <div style="padding:22px" class="muted">
                لسه مفيش ملاك. أضف أول مالك من الفورم فوق، وحساب الأدمن بتاعه هيبقى شغال على طول.
              </div>
            </mat-card>
          }
        </div>
      }
    </div>
  `,
  styles: [
    `
      .form-head { display: flex; align-items: center; gap: 10px; padding: 16px 16px 0; font-weight: 700; font-size: 15px; }
      .form-head i { color: var(--accent); }
      .sub-head { padding-top: 6px; font-size: 13.5px; color: var(--ink-soft); }
      .form-row { display: flex; gap: 12px; flex-wrap: wrap; align-items: center; padding: 10px 16px; }
      .form-row mat-form-field { flex: 1 1 170px; }
      .saved { display: flex; align-items: center; gap: 8px; margin: 0 16px 16px; padding: 10px 12px; border-radius: 12px; background: var(--ok-bg); color: var(--ok-fg); font-size: 13px; }
      .saved.bad { background: var(--bad-bg); color: var(--bad-fg); }
      .owners { display: grid; grid-template-columns: repeat(auto-fill, minmax(340px, 1fr)); gap: 16px; }
      .owner-card { padding: 16px; }
      .owner-top { display: flex; align-items: center; gap: 12px; }
      .avatar { width: 42px; height: 42px; border-radius: 12px; background: var(--accent-soft); color: var(--accent); display: grid; place-items: center; font-size: 17px; }
      .company { font-weight: 700; font-size: 15px; }
      .owner-meta { display: flex; flex-direction: column; gap: 6px; margin: 14px 0; font-size: 12.5px; color: var(--muted); }
      .owner-meta i { width: 16px; color: var(--ink-soft); margin-inline-end: 6px; }
      .owner-stats { display: grid; grid-template-columns: repeat(2, 1fr); gap: 10px; padding: 12px; border-radius: 12px; background: var(--surface); }
      .owner-stats .num { display: block; font-weight: 700; font-size: 15px; }
      .owner-stats .lbl { font-size: 11.5px; color: var(--muted); }
      .owner-actions { display: flex; gap: 8px; flex-wrap: wrap; margin-top: 14px; }
      .owner-actions button { display: inline-flex; align-items: center; gap: 6px; font-size: 13px; }
      .edit-box { margin-top: 12px; border-radius: 12px; background: var(--surface); padding-bottom: 6px; }
      .danger-box { margin-top: 12px; border-radius: 12px; padding: 12px; background: var(--bad-bg); color: var(--bad-fg); }
      .danger-title { display: flex; align-items: center; gap: 8px; font-weight: 700; font-size: 13.5px; }
      .danger-list { margin: 10px 0 0; padding-inline-start: 20px; font-size: 12.5px; line-height: 1.8; }
      .danger { background: #b42318; color: #fff; }
      .danger-outline { color: #b42318; border-color: rgba(180, 35, 24, 0.4); }
      .spacer { flex: 1 1 auto; }
    `,
  ],
})
export class OwnersComponent implements OnInit {
  private readonly server = inject(ServerService);
  readonly store = inject(StoreService);

  readonly isSuper = computed(() => this.store.role() === 'super');
  readonly owners = signal<OwnerRow[]>([]);
  readonly loadError = signal('');
  readonly formMessage = signal('');
  readonly formFailed = signal(false);
  readonly busy = signal(false);
  readonly editingId = signal('');
  readonly pending = signal<Footprint | null>(null);

  company = '';
  name = '';
  phone = '';
  email = '';
  adminUsername = '';
  adminPassword = '';
  maxAdmins: number | null = null;
  maxDrivers: number | null = null;

  editAdmins: number | null = null;
  editDrivers: number | null = null;

  ngOnInit(): void {
    void this.load();
  }

  async load(): Promise<void> {
    if (!this.isSuper() || !this.server.token()) return;
    const result = await this.server.request<{ owners: OwnerRow[] }>('GET', '/api/owners');
    if (!result.ok) {
      this.loadError.set(result.message ?? 'مش قادرين نجيب الملاك.');
      return;
    }
    this.loadError.set('');
    this.owners.set(result.data?.owners ?? []);
  }

  canSave(): boolean {
    return this.company.trim().length > 0 && this.name.trim().length > 0;
  }

  limitText(value: number | null): string {
    return value === null || value === undefined ? 'بلا حد' : String(value);
  }

  date(ms: number): string {
    if (!ms) return '';
    const date = new Date(ms);
    const pad = (n: number) => String(n).padStart(2, '0');
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
  }

  async add(): Promise<void> {
    if (!this.canSave() || this.busy()) return;
    this.busy.set(true);
    this.formFailed.set(false);

    const body: Record<string, unknown> = {
      company: this.company.trim(),
      name: this.name.trim(),
      phone: this.phone.trim() || null,
      email: this.email.trim() || null,
      maxAdmins: this.maxAdmins === null ? null : Number(this.maxAdmins),
      maxDrivers: this.maxDrivers === null ? null : Number(this.maxDrivers),
    };
    if (this.adminUsername.trim() || this.adminPassword) {
      body['admin'] = {
        name: this.name.trim(),
        username: this.adminUsername.trim(),
        email: this.email.trim() || null,
        password: this.adminPassword,
      };
    }

    const result = await this.server.request<{ owner: OwnerRow; account: { username: string } | null }>(
      'POST',
      '/api/owners',
      body,
    );
    this.busy.set(false);
    if (!result.ok) {
      this.formFailed.set(true);
      this.formMessage.set(result.message ?? 'مش عارفين نضيف المالك.');
      return;
    }
    this.formMessage.set(
      result.data?.account?.username
        ? `تمت الإضافة — المالك بيدخل باسم المستخدم ${result.data.account.username}`
        : 'تمت إضافة المالك',
    );
    this.company = '';
    this.name = '';
    this.phone = '';
    this.email = '';
    this.adminUsername = '';
    this.adminPassword = '';
    this.maxAdmins = null;
    this.maxDrivers = null;
    await this.load();
  }

  startEdit(owner: OwnerRow): void {
    this.editingId.set(owner.id);
    this.pending.set(null);
    this.editAdmins = owner.maxAdmins;
    this.editDrivers = owner.maxDrivers;
  }

  async saveLimits(owner: OwnerRow): Promise<void> {
    this.busy.set(true);
    const result = await this.server.request('PATCH', `/api/owners/${owner.id}`, {
      maxAdmins: this.editAdmins === null ? null : Number(this.editAdmins),
      maxDrivers: this.editDrivers === null ? null : Number(this.editDrivers),
    });
    this.busy.set(false);
    if (!result.ok) {
      this.loadError.set(result.message ?? 'مش عارفين نحفظ الحدود.');
      return;
    }
    this.editingId.set('');
    await this.load();
  }

  async askDelete(owner: OwnerRow): Promise<void> {
    this.editingId.set('');
    this.busy.set(true);
    const result = await this.server.request<Footprint>('GET', `/api/owners/${owner.id}/footprint`);
    this.busy.set(false);
    if (!result.ok || !result.data) {
      this.loadError.set(result.message ?? 'مش قادرين نجيب تفاصيل الحذف.');
      return;
    }
    this.pending.set(result.data);
  }

  pendingLines(): string[] {
    const footprint = this.pending();
    if (!footprint) return [];
    const counts = footprint.counts;
    const lines: string[] = [];
    const add = (key: string, label: string) => {
      const value = counts[key] ?? 0;
      if (value > 0) lines.push(`${label}: ${value}`);
    };
    add('accounts', 'حسابات دخول (أدمنز)');
    add('drivers', 'سواقين');
    add('vehicles', 'عربيات');
    add('trips', 'رحلات');
    add('expenses', 'مصاريف');
    add('attachments', 'مستندات وصور');
    add('settlements', 'كشوف/تسويات');
    add('transactions', 'حركات مالية');
    add('syncDevices', 'أجهزة متزامنة');
    if (lines.length === 0) lines.push('مالك من غير أي بيانات تحته');
    return lines;
  }

  async confirmDelete(): Promise<void> {
    const footprint = this.pending();
    if (!footprint || this.busy()) return;
    this.busy.set(true);
    const result = await this.server.request('DELETE', `/api/owners/${footprint.owner.id}`, {
      confirm: 'DELETE',
    });
    this.busy.set(false);
    if (!result.ok) {
      this.loadError.set(result.message ?? 'مش عارفين نحذف المالك.');
      return;
    }
    this.pending.set(null);
    this.formFailed.set(false);
    this.formMessage.set(`تم حذف ${footprint.owner.company} وكل اللي تحته`);
    await this.load();
  }
}
