import { Component, inject, signal } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { ActivatedRoute, RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatIconModule } from '@angular/material/icon';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatInputModule } from '@angular/material/input';
import { MatSelectModule } from '@angular/material/select';
import { StoreService } from '../data/store.service';
import { EntryPhoto } from '../data/models';
import { EntryKind } from '../data/models';

@Component({
  selector: 'app-driver-entry',
  standalone: true,
  imports: [FormsModule, RouterLink, MatCardModule, MatButtonModule, MatIconModule, MatFormFieldModule, MatInputModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">تسجيل جديد</h1>
          <div class="page-sub">بيتسجل على الجهاز على طول، والمزامنة بعدين لما النت يرجع</div>
        </div>
      </div>

      <div class="kinds">
        @for (option of kinds; track option.value) {
          <button mat-stroked-button [class.selected]="kind() === option.value" (click)="pick(option.value)">
            <i [class]="option.icon"></i> {{ option.label }}
          </button>
        }
      </div>

      @if (saved()) {
        <mat-card class="card saved">
          <i class="fa-solid fa-circle-check ok-icon"></i>
          <div>
            <div class="strong">اتسجل ومستني المزامنة</div>
            <div class="muted">العملية اتضافت لطابور المزامنة، والمدير هيشوفها بعد أول مزامنة.</div>
            <div class="muted saved-photo">
              <i class="fa-solid" [class.fa-image]="!!photo()" [class.fa-image-slash]="!photo()"></i>
              {{ photo() ? 'الصورة اتحفظت · ' + photoTime() : 'من غير صورة' }}
            </div>
          </div>
          <div class="saved-actions">
            <button mat-flat-button color="primary" (click)="reset()">تسجيل تاني</button>
            <a mat-stroked-button routerLink="/driver/sync">طابور المزامنة</a>
          </div>
        </mat-card>
      }

      @if (!saved()) {
        <mat-card class="card form">
          @switch (kind()) {
            @case ('fuel') {
              <mat-form-field appearance="outline"><mat-label>عدد اللترات</mat-label><input matInput type="number" [(ngModel)]="liters" /></mat-form-field>
              <mat-form-field appearance="outline"><mat-label>سعر اللتر</mat-label><input matInput type="number" [(ngModel)]="pricePerLiter" /></mat-form-field>
              <mat-form-field appearance="outline"><mat-label>قراءة العداد (كم)</mat-label><input matInput type="number" [(ngModel)]="odometer" /></mat-form-field>
              <mat-form-field appearance="outline"><mat-label>المحطة</mat-label><input matInput [(ngModel)]="station" /></mat-form-field>
            }
            @case ('expense') {
              <mat-form-field appearance="outline">
                <mat-label>نوع المصروف</mat-label>
                <mat-select [(ngModel)]="category">
                  @for (option of categories; track option) { <mat-option [value]="option">{{ option }}</mat-option> }
                </mat-select>
              </mat-form-field>
              <mat-form-field appearance="outline"><mat-label>المبلغ</mat-label><input matInput type="number" [(ngModel)]="amount" /></mat-form-field>
              <mat-form-field appearance="outline" class="wide"><mat-label>ملاحظات</mat-label><input matInput [(ngModel)]="note" /></mat-form-field>
            }
            @case ('maintenance') {
              <mat-form-field appearance="outline">
                <mat-label>نوع الصيانة</mat-label>
                <mat-select [(ngModel)]="maintenanceType">
                  @for (option of maintenanceTypes; track option) { <mat-option [value]="option">{{ option }}</mat-option> }
                </mat-select>
              </mat-form-field>
              <mat-form-field appearance="outline"><mat-label>التكلفة</mat-label><input matInput type="number" [(ngModel)]="amount" /></mat-form-field>
              <mat-form-field appearance="outline"><mat-label>قراءة العداد (كم)</mat-label><input matInput type="number" [(ngModel)]="odometer" /></mat-form-field>
              <mat-form-field appearance="outline" class="wide"><mat-label>ملاحظات</mat-label><input matInput [(ngModel)]="note" /></mat-form-field>
            }
            @case ('toll') {
              <mat-form-field appearance="outline">
                <mat-label>الكارت</mat-label>
                <mat-select [(ngModel)]="cardId">
                  @for (card of store.tollCards(); track card.id) {
                    <mat-option [value]="card.id">{{ card.label }} · {{ card.number }}</mat-option>
                  }
                </mat-select>
              </mat-form-field>
              <mat-form-field appearance="outline"><mat-label>المبلغ</mat-label><input matInput type="number" [(ngModel)]="amount" /></mat-form-field>
              <mat-form-field appearance="outline" class="wide"><mat-label>البوابة / ملاحظة</mat-label><input matInput [(ngModel)]="note" /></mat-form-field>
            }
          }

          <div class="photo">
            <input #camera type="file" accept="image/*" capture="environment" hidden (change)="onPhoto($event)" />
            <button mat-stroked-button type="button" (click)="camera.click()">
              <i class="fa-solid fa-camera"></i> صورة من الكاميرا
            </button>
            @if (photo(); as shot) {
              <span class="photo-state has"><i class="fa-solid fa-circle-check"></i> صورة مرفقة · {{ photoTime() }}</span>
              <button mat-button type="button" (click)="clearPhoto()">إزالة</button>
            } @else {
              <span class="photo-state none"><i class="fa-solid fa-circle-minus"></i> مفيش صورة (اختياري)</span>
            }
          </div>
          @if (photoError()) {
            <div class="photo-error"><i class="fa-solid fa-triangle-exclamation"></i> {{ photoError() }}</div>
          }

          <div class="total muted">
            @if (kind() === 'fuel') { الإجمالي: <b>{{ store.fmt(liters * pricePerLiter) }}</b> }
          </div>

          <button mat-flat-button color="primary" class="save" [disabled]="!valid()" (click)="save()">حفظ</button>
        </mat-card>
      }
    </div>
  `,
  styles: [
    `
      .kinds { display: grid; grid-template-columns: repeat(auto-fill, minmax(140px, 1fr)); gap: 10px; margin-bottom: 16px; }
      .kinds button { display: flex; align-items: center; gap: 8px; }
      .kinds .selected { border-color: var(--navy); color: var(--navy); font-weight: 700; }
      .form { display: grid; grid-template-columns: repeat(auto-fill, minmax(200px, 1fr)); gap: 12px; padding: 18px 16px; }
      .form .wide { grid-column: 1 / -1; }
      .photo { grid-column: 1 / -1; display: flex; align-items: center; gap: 12px; flex-wrap: wrap; }
      .photo-state { font-size: 13px; display: inline-flex; align-items: center; gap: 6px; color: var(--muted); }
      .photo-state.has { color: var(--ok-fg); }
      .photo-error { grid-column: 1 / -1; font-size: 13px; color: var(--danger-fg, #B42318); display: flex; gap: 8px; align-items: flex-start; }
      .saved-photo { margin-top: 4px; display: flex; align-items: center; gap: 6px; }
      .total { grid-column: 1 / -1; font-size: 13px; }
      .save { grid-column: 1 / -1; }
      .saved { display: flex; align-items: center; gap: 14px; padding: 18px 16px; flex-wrap: wrap; }
      .ok-icon { color: var(--ok-fg); }
      .saved > div:nth-child(2) { flex: 1 1 200px; }
      .saved-actions { display: flex; gap: 8px; }
      .strong { font-weight: 700; font-size: 14px; }
    `,
  ],
})
export class DriverEntryComponent {
  readonly store = inject(StoreService);
  private readonly route = inject(ActivatedRoute);

  readonly kinds: { value: EntryKind; label: string; icon: string }[] = [
    { value: 'fuel', label: 'تموين', icon: 'fa-solid fa-gas-pump' },
    { value: 'expense', label: 'مصروف', icon: 'fa-solid fa-receipt' },
    { value: 'maintenance', label: 'صيانة', icon: 'fa-solid fa-wrench' },
    { value: 'toll', label: 'كارت طريق', icon: 'fa-solid fa-road' },
  ];
  readonly categories = ['وقود', 'طرق', 'صيانة', 'طعام', 'إقامة', 'أخرى'];
  readonly maintenanceTypes = ['تغيير زيت', 'كاوتش', 'فرامل', 'كهرباء', 'موتور', 'أخرى'];

  readonly kind = signal<EntryKind>('fuel');
  readonly photo = signal<EntryPhoto | null>(null);
  readonly photoError = signal<string | null>(null);
  readonly saved = signal(false);

  liters = 0;
  pricePerLiter = 25;
  odometer = 0;
  station = '';
  amount = 0;
  note = '';
  category = 'طعام';
  maintenanceType = 'تغيير زيت';
  cardId = 'card-1';

  constructor() {
    const requested = this.route.snapshot.queryParamMap.get('kind') as EntryKind | null;
    if (requested) this.kind.set(requested);
  }

  pick(kind: EntryKind): void {
    this.kind.set(kind);
    this.saved.set(false);
    this.clearPhoto();
  }

  /** صورة من الكاميرا بس، ولازم تكون متصورة في نفس يوم المصروف. */
  onPhoto(event: Event): void {
    const input = event.target as HTMLInputElement;
    const file = input.files?.[0];
    input.value = '';
    if (!file) return;
    const capturedAt = new Date(file.lastModified || Date.now());
    const now = new Date();
    if (!this.sameDay(capturedAt, now)) {
      this.photo.set(null);
      this.photoError.set(
        `صورة المصروف لازم تكون متصورة في نفس يوم المصروف (${this.dayLabel(now)}). ` +
        `الصورة دي بتاريخ ${this.dayLabel(capturedAt)} — صور صورة جديدة من الكاميرا.`,
      );
      return;
    }
    this.photoError.set(null);
    this.photo.set({ name: file.name, capturedAt: capturedAt.toISOString() });
  }

  clearPhoto(): void {
    this.photo.set(null);
    this.photoError.set(null);
  }

  photoTime(): string {
    const shot = this.photo();
    if (!shot) return '';
    const date = new Date(shot.capturedAt);
    const pad = (value: number) => value.toString().padStart(2, '0');
    return `${pad(date.getHours())}:${pad(date.getMinutes())}`;
  }

  private sameDay(a: Date, b: Date): boolean {
    return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate();
  }

  private dayLabel(date: Date): string {
    const pad = (value: number) => value.toString().padStart(2, '0');
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
  }

  valid(): boolean {
    if (this.kind() === 'fuel') return this.liters > 0 && this.pricePerLiter > 0;
    if (this.kind() === 'toll') return this.amount > 0;
    return this.amount > 0;
  }

  save(): void {
    if (!this.valid()) return;
    switch (this.kind()) {
      case 'fuel':
        this.store.addFuel({ liters: this.liters, pricePerLiter: this.pricePerLiter, odometer: this.odometer, station: this.station, photo: this.photo() });
        break;
      case 'expense':
        this.store.addDriverExpense({ category: this.category, amount: this.amount, note: this.note, photo: this.photo() });
        break;
      case 'maintenance':
        this.store.addMaintenanceEntry({ type: this.maintenanceType, cost: this.amount, odometer: this.odometer, note: this.note, photo: this.photo() });
        break;
      case 'toll':
        this.store.addTollEntry({ cardId: this.cardId, amount: this.amount, note: this.note, photo: this.photo() });
        break;
    }
    this.saved.set(true);
  }

  reset(): void {
    this.saved.set(false);
    this.clearPhoto();
    this.liters = 0;
    this.amount = 0;
    this.odometer = 0;
    this.note = '';
    this.station = '';
  }
}
