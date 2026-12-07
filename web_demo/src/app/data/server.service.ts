import { Injectable, signal } from '@angular/core';

const STORAGE_KEY = 'fleet-api-base';

export type ServerStatus = 'unknown' | 'checking' | 'online' | 'offline';

/**
 * عنوان السيرفر (Worker) اللي الواجهة بتكلمه.
 * الترتيب: اللي متسجل على الجهاز، وإلا `config.json` اللي بيتحط مع النسخة المنشورة.
 * لو مفيش عنوان، الواجهة بتفضل نسخة عرض محلية زي ما هي.
 */
@Injectable({ providedIn: 'root' })
export class ServerService {
  readonly apiBase = signal<string>(this.storedBase());
  readonly status = signal<ServerStatus>('unknown');
  readonly message = signal<string>('');
  readonly lastCheck = signal<string>('');

  /** بيقرأ config.json مرة واحدة عند فتح التطبيق (لو مفيش عنوان متسجل). */
  async loadConfig(): Promise<void> {
    if (this.apiBase()) return;
    try {
      const response = await fetch('config.json', { cache: 'no-store' });
      if (!response.ok) return;
      const data: unknown = await response.json();
      const base = typeof (data as { apiBase?: unknown })?.apiBase === 'string'
        ? String((data as { apiBase: string }).apiBase)
        : '';
      if (base.trim()) this.apiBase.set(this.clean(base));
    } catch {
      // مفيش كونفيج: تفضل نسخة عرض محلية
    }
  }

  setApiBase(value: string): void {
    const clean = this.clean(value);
    this.apiBase.set(clean);
    try {
      if (clean) localStorage.setItem(STORAGE_KEY, clean);
      else localStorage.removeItem(STORAGE_KEY);
    } catch {
      // التخزين مقفول في المتصفح: العنوان بيفضل في الذاكرة بس
    }
    this.status.set('unknown');
    this.message.set('');
    this.lastCheck.set('');
  }

  /** بيسأل السيرفر عن حالته الحقيقية، مش بيفترض إنه شغال. */
  async check(): Promise<void> {
    const base = this.apiBase();
    if (!base) {
      this.status.set('offline');
      this.message.set('مفيش عنوان سيرفر متسجل.');
      return;
    }
    this.status.set('checking');
    this.message.set('');
    try {
      const response = await fetch(`${base}/api/health`, { headers: { accept: 'application/json' } });
      const body: unknown = await response.json().catch(() => null);
      if (!response.ok) {
        this.status.set('offline');
        this.message.set(`السيرفر رد بكود ${response.status}.`);
        return;
      }
      const service = (body as { service?: unknown })?.service;
      this.status.set('online');
      this.message.set(typeof service === 'string' ? `متصل بسيرفر ${service}.` : 'متصل بالسيرفر.');
      this.lastCheck.set(new Date().toLocaleString('ar-EG'));
    } catch {
      this.status.set('offline');
      this.message.set('مش قادر أوصل للسيرفر (شبكة أو عنوان غلط).');
    }
  }

  private clean(value: string): string {
    return (value || '').trim().replace(/\/+$/, '');
  }

  private storedBase(): string {
    try {
      return (localStorage.getItem(STORAGE_KEY) || '').trim();
    } catch {
      return '';
    }
  }
}
