import { Component, inject, OnInit } from '@angular/core';
import { RouterOutlet } from '@angular/router';
import { StoreService } from './data/store.service';
import { ServerService } from './data/server.service';

@Component({
  selector: 'app-root',
  standalone: true,
  imports: [RouterOutlet],
  template: `<router-outlet />`,
})
export class AppComponent implements OnInit {
  private readonly store = inject(StoreService);
  private readonly server = inject(ServerService);

  ngOnInit(): void {
    // ?theme=dark يفتح النسخة بالوضع الليلي مباشرة (مفيد للينك مشترك أو سكرين شوت)
    const requested = new URLSearchParams(window.location.search).get('theme');
    const saved = requested ?? localStorage.getItem('fleet-theme');
    const prefersDark = window.matchMedia?.('(prefers-color-scheme: dark)').matches ?? false;
    if (saved === 'dark' || (!saved && prefersDark)) {
      this.store.theme.set('dark');
    }
    this.store.applyTheme();
    // عنوان السيرفر من config.json (لو مش متسجل)، وبعدها بنسأله عن حالته فعليًا
    void this.server.loadConfig().then(() => this.server.check());
  }
}
