import { Driver, Expense, FuelEntry, LedgerEntry, MaintenanceEntry, OutboxItem, Owner, TollCard, TollEntry, TrackingDevice, Trip, Vehicle } from './models';

// مالكين مختلفين عشان العزل يبان: كل واحد بيشوف عربياته وسواقينه بس.
// نفس الشركة والسواقين والعربيات اللي في السيرفر، عشان الشاشات كلها تحكي نفس الحكاية.
export const DEMO_OWNERS: Owner[] = [
  { id: 'own-1', company: 'شركة النيل للنقل', name: 'محمود عبد الرحمن', phone: '0100 111 2233', email: 'admin@nile-trans.demo', city: 'القاهرة', active: true, createdAt: '2026-09-14' },
  { id: 'own-2', company: 'مؤسسة الدلتا للتوزيع', name: 'منى عبد الله', phone: '0122 555 8899', email: 'mona@delta-dist.eg', city: 'طنطا', active: true, createdAt: '2026-10-02' },
];

export const DEMO_DRIVERS: Driver[] = [
  { id: 'drv-1', ownerId: 'own-1', name: 'أحمد سيد', phone: '01001112233', licence: 'LIC-88421', active: true },
  { id: 'drv-3', ownerId: 'own-1', name: 'مصطفى كامل', phone: '01114445566', licence: 'LIC-77120', active: true },
  { id: 'drv-5', ownerId: 'own-1', name: 'رمضان فتحي', phone: '01227778899', licence: 'LIC-66305', active: true },
  { id: 'drv-2', ownerId: 'own-2', name: 'سيد حسن', phone: '0110 987 6543', licence: 'LIC-77120', active: true },
  { id: 'drv-4', ownerId: 'own-2', name: 'أيمن رشاد', phone: '0128 741 5520', licence: 'LIC-90317', active: true },
];

export const DEMO_VEHICLES: Vehicle[] = [
  { id: 'veh-1', ownerId: 'own-1', plate: 'س ط ع 4521', name: 'تويوتا كورولا', brand: 'Toyota', model: 'Corolla 2021', driverId: 'drv-1', active: true },
  { id: 'veh-3', ownerId: 'own-1', plate: 'ن ر ب 7834', name: 'هيونداي إلنترا', brand: 'Hyundai', model: 'Elantra 2020', driverId: 'drv-3', active: true },
  { id: 'veh-5', ownerId: 'own-1', plate: 'ق ل م 1290', name: 'نيسان صني', brand: 'Nissan', model: 'Sunny 2022', driverId: 'drv-5', active: true },
  { id: 'veh-2', ownerId: 'own-2', plate: 'د هـ و 5678', name: 'قلاب 45', brand: 'مان', model: 'TGS', driverId: 'drv-2', active: true },
  { id: 'veh-4', ownerId: 'own-2', plate: 'س ش ص 3344', name: 'مقطورة 24', brand: 'فولفو', model: 'FH16', driverId: 'drv-4', active: true },
];

export const DEMO_TRIPS: Trip[] = [
  { id: 'trp_f7344cc0817be29e01af', number: 'TRP-20261217-152C69', vehicleId: 'veh-3', driverId: 'drv-3', date: '2026-12-17 09:39', distanceKm: 29.0, price: 16000, commission: 1600, status: 'approved', source: 'manual', from: 'المهندسين', to: '6 أكتوبر' },
  { id: 'trp_0589331007468c2dd466', number: 'TRP-20261219-755AB6', vehicleId: 'veh-3', driverId: 'drv-3', date: '2026-12-19 09:39', distanceKm: 34.0, price: 18500, commission: 1850, status: 'approved', source: 'manual', from: 'مدينة نصر', to: 'التجمع الخامس' },
  { id: 'trp_d30b4b34b7a52abf3315', number: 'TRP-20261220-D6448C', vehicleId: 'veh-5', driverId: 'drv-5', date: '2026-12-20 09:39', distanceKm: 38.0, price: 19500, commission: 1950, status: 'approved', source: 'manual', from: 'المقطم', to: 'مدينتي' },
  { id: 'trp_2cfde771663b010f3a32', number: 'TRP-20261221-A063B1', vehicleId: 'veh-3', driverId: 'drv-3', date: '2026-12-21 09:39', distanceKm: 26.0, price: 24000, commission: 2400, status: 'approved', source: 'manual', from: 'الدقي', to: 'المطار' },
  { id: 'trp_1bfbaa6451faaa21697c', number: 'TRP-20261221-94F448', vehicleId: 'veh-5', driverId: 'drv-5', date: '2026-12-21 10:39', distanceKm: 41.0, price: 21500, commission: 2150, status: 'approved', source: 'manual', from: 'مصر الجديدة', to: 'الرحاب' },
  { id: 'trp_5e32c2acb53cd4fc24d2', number: 'TRP-20261223-92C670', vehicleId: 'veh-1', driverId: 'drv-1', date: '2026-12-23 09:39', distanceKm: 15.0, price: 8000, commission: 800, status: 'approved', source: 'manual', from: 'حلوان', to: 'المعادي' },
  { id: 'trp_0f52996d89063c020792', number: 'TRP-20261224-66D8FE', vehicleId: 'veh-5', driverId: 'drv-5', date: '2026-12-24 09:39', distanceKm: 22.0, price: 12000, commission: 1200, status: 'approved', source: 'manual', from: 'شبرا', to: 'مدينة نصر' },
  { id: 'trp_1899db495c9c74227fe9', number: 'TRP-20261225-75ACA8', vehicleId: 'veh-1', driverId: 'drv-1', date: '2026-12-25 09:39', distanceKm: 29.0, price: 16000, commission: 1600, status: 'approved', source: 'manual', from: 'المهندسين', to: '6 أكتوبر' },
  { id: 'trp_c309918d16ac058670a7', number: 'TRP-20261225-730266', vehicleId: 'veh-5', driverId: 'drv-5', date: '2026-12-25 10:38', distanceKm: 29.0, price: 16000, commission: 1600, status: 'approved', source: 'manual', from: 'المهندسين', to: '6 أكتوبر' },
  { id: 'trp_6e2ddce8f8a9de10331f', number: 'TRP-20261225-ACF5A9', vehicleId: 'veh-1', driverId: 'drv-1', date: '2026-12-25 10:39', distanceKm: 26.0, price: 24000, commission: 2400, status: 'approved', source: 'manual', from: 'الدقي', to: 'المطار' },
  { id: 'trp_cf1028a3b8dbf9a79978', number: 'TRP-20261226-7B44F2', vehicleId: 'veh-3', driverId: 'drv-3', date: '2026-12-26 10:38', distanceKm: 18.0, price: 9500, commission: 950, status: 'approved', source: 'manual', from: 'المعادي', to: 'وسط البلد' },
  { id: 'trp_e47abe44dedba395e632', number: 'TRP-20261226-1E0590', vehicleId: 'veh-1', driverId: 'drv-1', date: '2026-12-26 10:39', distanceKm: 22.0, price: 12000, commission: 0, status: 'pending', source: 'manual', from: 'شبرا', to: 'مدينة نصر' },
  { id: 'trp_9e08bbec29a941328a03', number: 'TRP-20261227-BB2102', vehicleId: 'veh-1', driverId: 'drv-1', date: '2026-12-27 10:38', distanceKm: 34.0, price: 18500, commission: 0, status: 'pending', source: 'manual', from: 'مدينة نصر', to: 'التجمع الخامس' },
];

export const DEMO_EXPENSES: Expense[] = [
  { id: 'exp-1', driverId: 'drv-5', tripId: null, category: 'وقود', amount: 1260, date: '2026-12-22', status: 'approved', note: 'تموين كامل - محطة وطنية' },
  { id: 'exp-2', driverId: 'drv-5', tripId: null, category: 'بوابات', amount: 35, date: '2026-12-22', status: 'approved', note: 'بوابة طريق - كارت الطريق' },
  { id: 'exp-3', driverId: 'drv-1', tripId: null, category: 'أكل', amount: 120, date: '2026-12-23', status: 'approved', note: 'أكل السواق في الطريق' },
  { id: 'exp-4', driverId: 'drv-1', tripId: null, category: 'صيانة', amount: 1450, date: '2026-12-24', status: 'approved', note: 'تغيير زيت وفلاتر' },
  { id: 'exp-5', driverId: 'drv-3', tripId: null, category: 'وقود', amount: 980, date: '2026-12-24', status: 'approved', note: 'تموين - محطة موبيل' },
  { id: 'exp-6', driverId: 'drv-5', tripId: null, category: 'بوابات', amount: 60, date: '2026-12-25', status: 'approved', note: 'بوابتين على المحور' },
  { id: 'exp-7', driverId: 'drv-5', tripId: null, category: 'صيانة', amount: 2300, date: '2026-12-25', status: 'approved', note: 'تيل فرامل أمامي' },
  { id: 'exp-8', driverId: 'drv-5', tripId: null, category: 'وقود', amount: 1720, date: '2026-12-25', status: 'approved', note: 'تموين كامل' },
  { id: 'exp-9', driverId: 'drv-3', tripId: null, category: 'أكل', amount: 90, date: '2026-12-26', status: 'approved', note: 'فطار السواق' },
  { id: 'exp-10', driverId: 'drv-1', tripId: null, category: 'أخرى', amount: 150, date: '2026-12-26', status: 'approved', note: 'غسيل العربية' },
  { id: 'exp-11', driverId: 'drv-1', tripId: null, category: 'وقود', amount: 640, date: '2026-12-27', status: 'pending', note: 'تموين سريع' },
  { id: 'exp-12', driverId: 'drv-1', tripId: null, category: 'بوابات', amount: 45, date: '2026-12-27', status: 'pending', note: 'بوابة المطار' },
];

export const DEMO_LEDGER: LedgerEntry[] = [
  { id: 'fin-1', driverId: 'drv-3', type: 'commission', amount: 1600, date: '2026-12-17', note: 'عمولة رحلة TRP-20261217-152C69', status: 'approved' },
  { id: 'fin-2', driverId: 'drv-3', type: 'commission', amount: 1850, date: '2026-12-19', note: 'عمولة رحلة TRP-20261219-755AB6', status: 'approved' },
  { id: 'fin-3', driverId: 'drv-5', type: 'commission', amount: 1950, date: '2026-12-20', note: 'عمولة رحلة TRP-20261220-D6448C', status: 'approved' },
  { id: 'fin-4', driverId: 'drv-3', type: 'commission', amount: 2400, date: '2026-12-21', note: 'عمولة رحلة TRP-20261221-A063B1', status: 'approved' },
  { id: 'fin-5', driverId: 'drv-5', type: 'commission', amount: 2150, date: '2026-12-21', note: 'عمولة رحلة TRP-20261221-94F448', status: 'approved' },
  { id: 'fin-6', driverId: 'drv-1', type: 'commission', amount: 800, date: '2026-12-23', note: 'عمولة رحلة TRP-20261223-92C670', status: 'approved' },
  { id: 'fin-7', driverId: 'drv-5', type: 'commission', amount: 1200, date: '2026-12-24', note: 'عمولة رحلة TRP-20261224-66D8FE', status: 'approved' },
  { id: 'fin-8', driverId: 'drv-1', type: 'commission', amount: 1600, date: '2026-12-25', note: 'عمولة رحلة TRP-20261225-75ACA8', status: 'approved' },
  { id: 'fin-9', driverId: 'drv-5', type: 'commission', amount: 1600, date: '2026-12-25', note: 'عمولة رحلة TRP-20261225-730266', status: 'approved' },
  { id: 'fin-10', driverId: 'drv-1', type: 'commission', amount: 2400, date: '2026-12-25', note: 'عمولة رحلة TRP-20261225-ACF5A9', status: 'approved' },
  { id: 'fin-11', driverId: 'drv-3', type: 'commission', amount: 950, date: '2026-12-26', note: 'عمولة رحلة TRP-20261226-7B44F2', status: 'approved' },
  { id: 'fin-12', driverId: 'drv-1', type: 'payment', amount: -6000, date: '2026-12-27', note: 'دفعة نقدية', status: 'approved' },
  { id: 'fin-13', driverId: 'drv-3', type: 'advance', amount: -2000, date: '2026-12-27', note: 'سلفة', status: 'approved' },
  { id: 'fin-14', driverId: 'drv-5', type: 'bonus', amount: 300, date: '2026-12-27', note: 'مكافأة التزام', status: 'pending' },
];

export const DEMO_DEVICES: TrackingDevice[] = [
  { imei: '358899123456789', name: 'VT05S-01234', plate: 'س ط ع 4521', vehicleId: 'veh-1', online: true, lastSeen: 'قبل دقيقة', speedKph: 62, accOn: true },
  { imei: '358899123456791', name: 'VT05S-01236', plate: 'ن ر ب 7834', vehicleId: 'veh-3', online: false, lastSeen: 'قبل ساعتين', speedKph: 0, accOn: false },
  { imei: '358899123456793', name: 'VT05S-01238', plate: 'ق ل م 1290', vehicleId: 'veh-5', online: true, lastSeen: 'قبل 4 دقايق', speedKph: 48, accOn: true },
  { imei: '358899123456790', name: 'VT05S-01235', plate: 'د هـ و 5678', vehicleId: 'veh-2', online: true, lastSeen: 'قبل 3 دقايق', speedKph: 0, accOn: false },
];

// السواق اللي النسخة بتفتح عليه في وضع السواق
export const DEMO_SESSION = { driverId: 'drv-1', vehicleId: 'veh-1' };

export const DEMO_FUEL: FuelEntry[] = [
  { id: 'fuel-1', driverId: 'drv-5', vehicleId: 'veh-5', date: '2026-12-22 07:10', liters: 49, pricePerLiter: 25.5, total: 1260, odometer: 143410, station: 'تموين كامل - محطة وطنية', status: 'approved', photos: 1, photo: { name: 'pump-20261222.jpg', capturedAt: '2026-12-22T07:12:00' } },
  { id: 'fuel-2', driverId: 'drv-3', vehicleId: 'veh-3', date: '2026-12-24 07:10', liters: 38, pricePerLiter: 25.5, total: 980, odometer: 98310, station: 'تموين - محطة موبيل', status: 'approved', photos: 1, photo: { name: 'pump-20261224.jpg', capturedAt: '2026-12-24T07:12:00' } },
  { id: 'fuel-3', driverId: 'drv-5', vehicleId: 'veh-5', date: '2026-12-25 07:10', liters: 67, pricePerLiter: 25.5, total: 1720, odometer: 143940, station: 'تموين كامل', status: 'approved', photos: 1, photo: { name: 'pump-20261225.jpg', capturedAt: '2026-12-25T07:12:00' } },
  { id: 'fuel-4', driverId: 'drv-1', vehicleId: 'veh-1', date: '2026-12-27 07:10', liters: 25, pricePerLiter: 25.5, total: 640, odometer: 215030, station: 'تموين سريع', status: 'pending', photos: 1, photo: { name: 'pump-20261227.jpg', capturedAt: '2026-12-27T07:12:00' } },
];

export const DEMO_TOLL_CARDS: TollCard[] = [
  { id: 'card-1', label: 'كارت الطريق - أساسي', number: '•••• 4417', balance: 380, active: true },
  { id: 'card-2', label: 'كارت الطريق - احتياطي', number: '•••• 9032', balance: 65, active: true },
];

export const DEMO_TOLLS: TollEntry[] = [
  { id: 'toll-1', driverId: 'drv-5', cardId: 'card-1', date: '2026-12-22 09:20', amount: 35, note: 'بوابة طريق - كارت الطريق', status: 'approved' },
  { id: 'toll-2', driverId: 'drv-5', cardId: 'card-1', date: '2026-12-25 09:20', amount: 60, note: 'بوابتين على المحور', status: 'approved' },
  { id: 'toll-3', driverId: 'drv-1', cardId: 'card-1', date: '2026-12-27 09:20', amount: 45, note: 'بوابة المطار', status: 'pending' },
];

export const DEMO_MAINTENANCE: MaintenanceEntry[] = [
  { id: 'mnt-1', driverId: 'drv-1', vehicleId: 'veh-1', type: 'صيانة', date: '2026-12-24 16:30', cost: 1450, odometer: 214820, note: 'تغيير زيت وفلاتر', status: 'approved', photos: 2 },
  { id: 'mnt-2', driverId: 'drv-5', vehicleId: 'veh-5', type: 'صيانة', date: '2026-12-25 16:30', cost: 2300, odometer: 143730, note: 'تيل فرامل أمامي', status: 'approved', photos: 2 },
];

export const DEMO_OUTBOX: OutboxItem[] = [
  { id: 'ob-1', kind: 'trip', label: 'رحلة جديدة من السواق', at: '2026-12-27 10:38', status: 'pending' },
  { id: 'ob-2', kind: 'expense', label: 'مصروف في انتظار المراجعة', at: '2026-12-27 10:38', status: 'pending' },
];
