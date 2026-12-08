import { Injectable, signal } from '@angular/core';

const STORAGE_KEY = 'fleet-api-base';
const TOKEN_KEY = 'fleet-api-token';
const ACCOUNT_KEY = 'fleet-api-account';

/** الحساب اللي دخل من السيرفر — بنعرض منه الاسم واسم المستخدم. */
export interface ServerAccount {
  id: string;
  name: string;
  role: string;
  username: string | null;
  email: string | null;
  phone: string | null;
}

function readAccount(): ServerAccount | null {
  try {
    const raw = localStorage.getItem(ACCOUNT_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as Partial<ServerAccount>;
    if (!parsed || typeof parsed.id !== 'string') return null;
    return {
      id: parsed.id,
      name: typeof parsed.name === 'string' ? parsed.name : '',
      role: typeof parsed.role === 'string' ? parsed.role : '',
      username: typeof parsed.username === 'string' ? parsed.username : null,
      email: typeof parsed.email === 'string' ? parsed.email : null,
      phone: typeof parsed.phone === 'string' ? parsed.phone : null,
    };
  } catch {
    return null;
  }
}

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
  /** الحساب اللي داخل من السيرفر: الاسم والدور واسم المستخدم. */
  readonly account = signal<ServerAccount | null>(readAccount());

  /**
   * نتيجة قراءة config.json: `loaded` فيها عنوان سيرفر، `none` مفيش عنوان
   * خالص (نسخة عرض محلية عن قصد)، و`failed` القراءة نفسها فشلت (شبكة أو
   * الصفحة اتفتحت قبل ما الكونفيج يوصل). الفرق مهم: الحالة التانية غلط
   * الباسورد مش هتفرق فيها، والتالتة السبب فيها الاتصال مش الباسورد.
   */
  readonly configState = signal<'unknown' | 'loaded' | 'none' | 'failed'>('unknown');
  readonly message = signal<string>('');
  readonly lastCheck = signal<string>('');

  /** بيقرأ config.json مرة واحدة عند فتح التطبيق (لو مفيش عنوان متسجل). */
  async loadConfig(): Promise<void> {
    if (this.apiBase()) {
      this.configState.set('loaded');
      return;
    }
    try {
      const response = await fetch('config.json', { cache: 'no-store' });
      if (!response.ok) {
        this.configState.set('failed');
        return;
      }
      const data: unknown = await response.json();
      const base = typeof (data as { apiBase?: unknown })?.apiBase === 'string'
        ? String((data as { apiBase: string }).apiBase)
        : '';
      if (base.trim()) {
        this.apiBase.set(this.clean(base));
        this.configState.set('loaded');
      } else {
        this.configState.set('none');
      }
    } catch {
      // القراءة نفسها فشلت: مش معناها إن مفيش سيرفر
      this.configState.set('failed');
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

  // ------------------------------------------------------- الدخول الحقيقي
  /** توكن الجلسة اللي رجع من السيرفر بعد دخول ناجح. */
  readonly token = signal<string>(this.storedToken());

  /**
   * دخول على السيرفر نفسه، مش على بيانات العرض.
   *
   * الرقم بيتكتب زي ما هو (01... أو +20...)، ولو الشكل اللي اتكتب مااتقبلش
   * بنجرّب الشكل التاني، لأن الحساب متسجل بشكل واحد منهم بس.
   */
  async login(identifier: string, password: string): Promise<{ ok: boolean; message?: string }> {
    const base = this.apiBase();
    if (!base) return { ok: false, message: 'مفيش سيرفر متسجل.' };
    const candidates = loginIdentifiers(identifier);
    if (candidates.length === 0) return { ok: false, message: 'اكتب اسم المستخدم أو الإيميل أو رقم الموبايل.' };

    let message = 'الرقم أو كلمة المرور غلط.';
    for (const candidate of candidates) {
      let response: Response;
      try {
        response = await fetch(`${base}/api/auth/login`, {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ identifier: candidate, password }),
        });
      } catch {
        return { ok: false, message: 'مش قادرين نوصل للسيرفر.' };
      }
      if (response.status === 200) {
        const body = (await response.json().catch(() => null)) as
          | { token?: unknown; account?: Partial<ServerAccount> }
          | null;
        const token = typeof body?.token === 'string' ? body.token : '';
        if (!token) return { ok: false, message: 'السيرفر مردّش جلسة.' };
        this.setToken(token);
        this.setAccount(body?.account ?? null);
        return { ok: true };
      }
      if (response.status === 400) {
        message = 'اكتب الرقم وكلمة المرور.';
        continue;
      }
      if (response.status !== 401) {
        message = `السيرفر رد بكود ${response.status}.`;
      }
    }
    return { ok: false, message };
  }


  /** نداء واحد للسيرفر بتوكن الجلسة: بيرجّع الحالة والبيانات أو رسالة الخطأ. */
  async request<T>(
    method: string,
    path: string,
    body?: unknown,
  ): Promise<{ ok: boolean; status: number; data: T | null; message?: string }> {
    const base = this.apiBase();
    if (!base) return { ok: false, status: 0, data: null, message: 'مفيش سيرفر متسجل.' };
    const token = this.token();
    let response: Response;
    try {
      response = await fetch(`${base}${path}`, {
        method,
        headers: {
          'content-type': 'application/json',
          ...(token ? { authorization: `Bearer ${token}` } : {}),
        },
        body: body === undefined ? undefined : JSON.stringify(body),
      });
    } catch {
      return { ok: false, status: 0, data: null, message: 'مش قادرين نوصل للسيرفر.' };
    }
    const payload = (await response.json().catch(() => null)) as
      | { error?: { message?: string } }
      | null;
    if (response.ok) {
      return { ok: true, status: response.status, data: payload as T };
    }
    return {
      ok: false,
      status: response.status,
      data: payload as T,
      message: payload?.error?.message ?? `السيرفر رد بكود ${response.status}.`,
    };
  }

  signOut(): void {
    this.setToken('');
    this.setAccount(null);
  }

  /** بنحفظ الحساب عشان الريفريش ما يضيّعش اسم اللي داخل. */
  private setAccount(account: Partial<ServerAccount> | null): void {
    if (!account || typeof account.id !== 'string') {
      this.account.set(null);
      try {
        localStorage.removeItem(ACCOUNT_KEY);
      } catch {
        // تخزين مقفول: الشاشة بتفضل شغالة، الاسم بس مش هيفضل بعد الريفريش.
      }
      return;
    }
    const clean: ServerAccount = {
      id: account.id,
      name: typeof account.name === 'string' ? account.name : '',
      role: typeof account.role === 'string' ? account.role : '',
      username: typeof account.username === 'string' ? account.username : null,
      email: typeof account.email === 'string' ? account.email : null,
      phone: typeof account.phone === 'string' ? account.phone : null,
    };
    this.account.set(clean);
    try {
      localStorage.setItem(ACCOUNT_KEY, JSON.stringify(clean));
    } catch {
      // نفس السبب: الاسم مش هيفضل بعد الريفريش.
    }
  }

  private setToken(value: string): void {
    this.token.set(value);
    try {
      if (value) localStorage.setItem(TOKEN_KEY, value);
      else localStorage.removeItem(TOKEN_KEY);
    } catch {
      // التخزين مقفول: التوكن بيفضل في الذاكرة
    }
  }

  private storedToken(): string {
    try {
      return (localStorage.getItem(TOKEN_KEY) || '').trim();
    } catch {
      return '';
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

/**
 * أشكال الهوية اللي بنجرّبها على السيرفر: زي ما اتكتبت، وكمان الشكل المحلي
 * (01...) والدولي (+20...) للرقم نفسه، لأن الحساب متسجل بواحد منهم بس.
 */
export function loginIdentifiers(raw: string): string[] {
  const cleaned = (raw || '').trim().replace(/[\s\-()]/g, '');
  if (!cleaned) return [];
  if (cleaned.includes('@')) return [cleaned.toLowerCase()];
  const out = [cleaned];
  if (/^\+20\d{8,}$/.test(cleaned)) out.push(`0${cleaned.slice(3)}`);
  if (/^0\d{8,}$/.test(cleaned)) out.push(`+20${cleaned.slice(1)}`);
  return [...new Set(out)];
}
