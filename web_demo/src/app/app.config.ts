import {
  ApplicationConfig,
  inject,
  provideAppInitializer,
  provideZoneChangeDetection,
} from '@angular/core';
import { provideRouter } from '@angular/router';
import { provideAnimationsAsync } from '@angular/platform-browser/animations/async';

import { routes } from './app.routes';
import { ServerService } from './data/server.service';

export const appConfig: ApplicationConfig = {
  providers: [
    provideZoneChangeDetection({ eventCoalescing: true }),
    provideRouter(routes),
    provideAnimationsAsync(),
    // عنوان السيرفر قبل أول صفحة: صفحة الدخول ما ينفعش تترسم وهي فاكرة إن
    // مفيش سيرفر، لأنها ساعتها بتدخل نسخة العرض المحلية وترد «كلمة المرور غلط»
    // على حساب حقيقي.
    provideAppInitializer(() => inject(ServerService).loadConfig()),
  ],
};
