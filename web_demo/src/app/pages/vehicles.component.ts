import { Component, computed, inject } from '@angular/core';
import { FormsModule } from '@angular/forms';
import { RouterLink } from '@angular/router';
import { MatCardModule } from '@angular/material/card';
import { MatButtonModule } from '@angular/material/button';
import { MatFormFieldModule } from '@angular/material/form-field';
import { MatSelectModule } from '@angular/material/select';
import { StoreService } from '../data/store.service';

@Component({
  selector: 'app-vehicles',
  standalone: true,
  imports: [FormsModule, RouterLink, MatCardModule, MatButtonModule, MatFormFieldModule, MatSelectModule],
  template: `
    <div class="page">
      <div class="page-head">
        <div>
          <h1 class="page-title">{{ isOwner() ? 'عربياتي' : 'العربيات' }}</h1>
          <div class="page-sub">
            @if (isOwner()) {
              عربيات {{ scopeName() }} بس — اضغط على العربية تشوف كل تفاصيلها
            } @else {
              كل عربيات الملاك — اضغط على العربية تشوف كل تفاصيلها
            }
          </div>
        </div>
      </div>

      <div class="grid-2">
        @for (vehicle of store.visibleVehicles(); track vehicle.id) {
          <mat-card class="card">
            <div style="padding:16px">
              <div class="row">
                <div>
                  <div class="name">{{ vehicle.name }}</div>
                  <div class="muted">{{ vehicle.plate }} · {{ vehicle.brand }} {{ vehicle.model }}</div>
                  @if (!isOwner()) {
                    <div class="owner-line"><i class="fa-solid fa-building"></i>{{ ownerLabel(vehicle.ownerId) }}</div>
                  }
                </div>
                <span class="spacer"></span>
                <span [class]="vehicle.active ? 'chip ok' : 'chip bad'">{{ vehicle.active ? 'شغالة' : 'موقوفة' }}</span>
              </div>
              <mat-form-field appearance="outline" style="width:100%;margin-top:12px">
                <mat-label>السواق المسؤول</mat-label>
                <mat-select [ngModel]="vehicle.driverId" (ngModelChange)="store.assignDriver(vehicle.id, $event)">
                  <mat-option [value]="null">بدون سواق</mat-option>
                  @for (driver of store.visibleDrivers(); track driver.id) {
                    <mat-option [value]="driver.id">{{ driver.name }}</mat-option>
                  }
                </mat-select>
              </mat-form-field>
              <a mat-flat-button color="primary" [routerLink]="['/vehicles', vehicle.id]" class="open">
                <i class="fa-solid fa-circle-info"></i>
                تفاصيل العربية
              </a>
            </div>
          </mat-card>
        } @empty {
          <mat-card class="card"><div style="padding:20px" class="muted">مفيش عربيات على الحساب ده لسه.</div></mat-card>
        }
      </div>
    </div>
  `,
  styles: [
    `
      .name { font-weight: 700; font-size: 15px; }
      .owner-line { display: flex; align-items: center; gap: 6px; margin-top: 6px; font-size: 12px; color: var(--muted); }
      .owner-line i { color: var(--accent); }
      .open { display: inline-flex; align-items: center; gap: 7px; font-size: 13px; }
      .spacer { flex: 1 1 auto; }
    `,
  ],
})
export class VehiclesComponent {
  readonly store = inject(StoreService);
  readonly isOwner = computed(() => this.store.role() === 'owner');
  readonly scopeName = computed(() => this.store.scopeOwner()?.company ?? 'الكل');

  ownerLabel(ownerId: string): string {
    return this.store.owners().find((owner) => owner.id === ownerId)?.company ?? 'غير معروف';
  }
}
