import { Component, computed, inject, signal } from '@angular/core';
import { toSignal } from '@angular/core/rxjs-interop';
import { BreakpointObserver } from '@angular/cdk/layout';
import { NavigationEnd, Router, RouterLink, RouterOutlet } from '@angular/router';
import { filter, map } from 'rxjs';
import { MatToolbarModule } from '@angular/material/toolbar';
import { MatButtonModule } from '@angular/material/button';
import { MatSidenavModule } from '@angular/material/sidenav';
import { ServerService } from '../data/server.service';
import { StoreService } from '../data/store.service';
import { PAGES, navFor, pageLabel } from '../data/pages';

interface NavItem {
  path: string;
  label: string;
  icon: string;
}

@Component({
  selector: 'app-shell',
  standalone: true,
  imports: [RouterOutlet, RouterLink, MatToolbarModule, MatButtonModule, MatSidenavModule],
  template: `
    @if (server.token()) {
      <div class="banner live">متصل بالسيرفر: {{ server.apiBase() }}</div>
    } @else {
      <div class="banner">مش داخل على السيرفر — الصفحات اللي محتاجة بيانات بتطلب تسجيل الدخول.</div>
    }
    <mat-sidenav-container class="app-frame" [hasBackdrop]="isHandset()">
      <mat-sidenav
        class="side"
        [mode]="isHandset() ? 'over' : 'side'"
        [opened]="isHandset() ? drawer() : true"
        (openedChange)="drawer.set($event)"
      >
        <div class="side-inner">
          <div class="brand-row">
            <i class="fa-solid fa-truck-fast brand-icon"></i>
            <span class="brand">إدارة السواقين</span>
          </div>

          <nav>
            @for (item of nav(); track item.path) {
              <a
                class="nav-item"
                [routerLink]="item.path"
                [class.active]="isActive(item)"
                (click)="closeDrawer()"
              >
                <i [class]="item.icon"></i>
                <span>{{ item.label }}</span>
              </a>
            }
          </nav>

          <div class="side-foot">
            @if (store.serverAuthed()) {
              <span class="role-chip" style="margin-bottom:8px">
                <i class="fa-solid fa-cloud"></i>
                داخل بحساب على السيرفر — الصفحات دي بيانات عرض
              </span>
            }
            <span class="role-chip">
              <i class="fa-solid" [class.fa-user-shield]="store.role() === 'super'" [class.fa-building]="store.role() === 'owner'" [class.fa-id-card]="store.role() === 'driver'"></i>
              {{ store.scopeLabel() }}
            </span>
            @if (server.account(); as account) {
              <span class="role-chip" style="margin-top:8px" dir="ltr">
                <i class="fa-solid fa-at"></i>
                {{ account.username ?? account.email ?? account.phone }}
              </span>
            }
          </div>
        </div>
      </mat-sidenav>

      <mat-sidenav-content class="pane">
        <mat-toolbar class="topbar">
          @if (isHandset()) {
            <button mat-icon-button (click)="drawer.set(!drawer())" aria-label="القائمة">
              <i class="fa-solid fa-bars"></i>
            </button>
          }
          <span class="page-brand">{{ pageTitle() }}</span>
          <span class="spacer"></span>
          <button
            mat-icon-button
            (click)="store.toggleTheme()"
            [attr.aria-label]="store.theme() === 'dark' ? 'الوضع الفاتح' : 'الوضع الليلي'"
          >
            <i class="fa-solid" [class.fa-sun]="store.theme() === 'dark'" [class.fa-moon]="store.theme() !== 'dark'"></i>
          </button>
          <button mat-button class="switch-role" (click)="logout()">
            <i class="fa-solid fa-arrow-right-from-bracket"></i>
            <span class="switch-label">خروج</span>
          </button>
        </mat-toolbar>

        <main class="content">
          <router-outlet />
        </main>
      </mat-sidenav-content>
    </mat-sidenav-container>
  `,
  styles: [
    `
      :host {
        display: flex;
        flex-direction: column;
        height: 100dvh;
        overflow: hidden;
      }
      .banner {
        flex: 0 0 auto;
        background: var(--banner);
        color: #fff;
        padding: 6px 16px;
        font-size: 12px;
        text-align: center;
      }
      .app-frame {
        flex: 1 1 auto;
        background: var(--bg);
      }
      mat-sidenav.side {
        width: 252px;
        background: var(--sidebar);
        border-inline-end: 1px solid rgba(255, 255, 255, 0.06);
        border-inline-start: none;
        border-radius: 0;
      }
      .side-inner {
        display: flex;
        flex-direction: column;
        gap: 4px;
        padding: 14px 10px 10px;
        min-height: 0;
      }
      .brand-row {
        display: flex;
        align-items: center;
        gap: 10px;
        padding: 4px 8px 14px;
        border-bottom: 1px solid rgba(255, 255, 255, 0.08);
        margin-bottom: 10px;
      }
      .brand-icon {
        font-size: 18px;
        color: var(--accent);
      }
      .brand {
        font-weight: 700;
        font-size: 17px;
        color: #fff;
      }
      nav {
        display: flex;
        flex-direction: column;
        gap: 2px;
      }
      .nav-item {
        position: relative;
        display: flex;
        align-items: center;
        gap: 12px;
        padding: 11px 12px;
        border-radius: 10px;
        color: rgba(255, 255, 255, 0.72);
        text-decoration: none;
        font-size: 14px;
        transition: background 120ms ease, color 120ms ease;
      }
      .nav-item i {
        width: 20px;
        text-align: center;
        font-size: 15px;
        color: rgba(255, 255, 255, 0.55);
      }
      .nav-item:hover {
        background: rgba(255, 255, 255, 0.06);
      }
      .nav-item.active {
        background: rgba(255, 255, 255, 0.1);
        color: #fff;
        font-weight: 600;
      }
      .nav-item.active::before {
        content: '';
        position: absolute;
        inset-inline-start: 0;
        top: 8px;
        bottom: 8px;
        width: 3px;
        border-radius: 3px;
        background: var(--accent);
      }
      .nav-item.active i {
        color: var(--accent);
      }
      .side-foot {
        margin-top: auto;
        padding: 12px 8px 4px;
        border-top: 1px solid rgba(255, 255, 255, 0.08);
      }
      .role-chip {
        display: inline-flex;
        align-items: center;
        gap: 8px;
        font-size: 12px;
        color: rgba(255, 255, 255, 0.6);
      }
      .pane {
        background: var(--bg);
      }
      .topbar {
        position: sticky;
        top: 0;
        z-index: 5;
        gap: 6px;
        min-height: 60px;
        background: var(--card);
        color: var(--ink);
        border-bottom: 1px solid var(--line);
        box-shadow: none;
      }
      .page-brand {
        font-weight: 700;
        font-size: 16px;
        color: var(--ink);
      }
      .spacer {
        flex: 1 1 auto;
      }
      .topbar .fa-solid {
        font-size: 15px;
        color: var(--ink-soft);
      }
      .switch-role {
        display: inline-flex;
        align-items: center;
        gap: 8px;
        font-size: 13px;
      }
      .content {
        padding: 16px;
        max-width: 1240px;
      }
      @media (max-width: 820px) {
        mat-sidenav.side {
          width: 274px;
        }
        .content {
          padding: 12px;
        }
        .page-brand {
          font-size: 15px;
        }
        .switch-label {
          display: none;
        }
      }
    `,
  ],
})
export class ShellComponent {
  readonly store = inject(StoreService);
  readonly server = inject(ServerService);
  private readonly router = inject(Router);
  private readonly breakpoint = inject(BreakpointObserver);

  readonly isHandset = toSignal(this.breakpoint.observe('(max-width: 820px)').pipe(map((state) => state.matches)), {
    initialValue: false,
  });

  readonly drawer = signal(false);

  private readonly url = toSignal(
    this.router.events.pipe(
      filter((event) => event instanceof NavigationEnd),
      map(() => this.router.url),
    ),
    { initialValue: this.router.url },
  );

  readonly isDriver = computed(() => this.store.role() === 'driver');

  /** القايمة بتتبني من صلاحيات الدور — مفيش قايمة ثابتة لكل دور. */
  readonly nav = computed(() => {
    const role = this.store.role();
    return navFor(role).map((page) => ({
      path: '/' + page.path,
      label: pageLabel(page, role),
      icon: page.icon,
    }));
  });

  private readonly path = computed(() => this.url().split('?')[0].split('#')[0]);

  readonly activePath = computed(() => {
    const url = this.path();
    const items = [...this.nav()].sort((a, b) => b.path.length - a.path.length);
    return items.find((item) => url === item.path || url.startsWith(item.path + '/'))?.path ?? '';
  });

  isActive(item: NavItem): boolean {
    return this.activePath() === item.path;
  }

  readonly pageTitle = computed(() => {
    const hit = this.nav().find((item) => item.path === this.activePath());
    if (hit) return hit.label;
    const url = this.path();
    const page = PAGES.find((item) => url === '/' + item.path || url.startsWith('/' + item.path.replace(':id', '')));
    return page ? pageLabel(page, this.store.role()) : 'إدارة السواقين';
  });

  logout(): void {
    this.server.signOut();
    this.store.logout();
    void this.router.navigate(['/login']);
  }

  closeDrawer(): void {
    if (this.isHandset()) {
      this.drawer.set(false);
    }
  }
}
