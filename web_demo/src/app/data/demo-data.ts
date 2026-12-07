import { Driver, Expense, FuelEntry, LedgerEntry, MaintenanceEntry, OutboxItem, Owner, TollCard, TollEntry, TrackingDevice, Trip, Vehicle } from './models';

// مالكين مختلفين عشان العزل يبان: كل واحد بيشوف عربياته وسواقينه بس.
export const DEMO_OWNERS: Owner[] = [
  { id: 'own-1', company: 'شركة النيل للنقل', name: 'أحمد صابر', phone: '0100 111 2233', email: 'ahmed@nile-trans.eg', city: 'القاهرة', active: true, createdAt: '2026-09-14' },
  { id: 'own-2', company: 'مؤسسة الدلتا للتوزيع', name: 'منى عبد الله', phone: '0122 555 8899', email: 'mona@delta-dist.eg', city: 'طنطا', active: true, createdAt: '2026-10-02' },
];

export const DEMO_DRIVERS: Driver[] = [
  { id: 'drv-1', ownerId: 'own-1', name: 'محمود عبد الرحمن', phone: '0100 123 4567', licence: 'LIC-88421', active: true },
  { id: 'drv-2', ownerId: 'own-2', name: 'سيد حسن', phone: '0110 987 6543', licence: 'LIC-77120', active: true },
  { id: 'drv-3', ownerId: 'own-1', name: 'كريم فتحي', phone: '0122 333 4444', licence: 'LIC-65008', active: false },
  { id: 'drv-4', ownerId: 'own-2', name: 'أيمن رشاد', phone: '0128 741 5520', licence: 'LIC-90317', active: true },
];

export const DEMO_VEHICLES: Vehicle[] = [
  { id: 'veh-1', ownerId: 'own-1', plate: 'أ ب ج 1234', name: 'نقل 128', brand: 'مرسيدس', model: 'أكتروس', driverId: 'drv-1', active: true },
  { id: 'veh-2', ownerId: 'own-2', plate: 'د هـ و 5678', name: 'قلاب 45', brand: 'مان', model: 'TGS', driverId: 'drv-2', active: true },
  { id: 'veh-3', ownerId: 'own-1', plate: 'ز ح ط 9012', name: 'ثلاجة 12', brand: 'إيسوزو', model: 'NPR', driverId: null, active: true },
  { id: 'veh-4', ownerId: 'own-2', plate: 'س ش ص 3344', name: 'مقطورة 24', brand: 'فولفو', model: 'FH16', driverId: 'drv-4', active: true },
];

export const DEMO_TRIPS: Trip[] = [
  { id: 'trp-1', number: 'TRP-20261201-0001', vehicleId: 'veh-1', driverId: 'drv-1', date: '2026-12-01 07:20', distanceKm: 214.5, price: 1850, commission: 185, status: 'approved', source: 'auto', from: 'القاهرة', to: 'الإسكندرية' },
  { id: 'trp-2', number: 'TRP-20261202-0001', vehicleId: 'veh-1', driverId: 'drv-1', date: '2026-12-02 06:10', distanceKm: 305.2, price: 2400, commission: 240, status: 'approved', source: 'auto', from: 'القاهرة', to: 'أسيوط' },
  { id: 'trp-3', number: 'TRP-20261203-0001', vehicleId: 'veh-2', driverId: 'drv-2', date: '2026-12-03 08:45', distanceKm: 96.4, price: 1200, commission: 120, status: 'pending', source: 'auto', from: 'الجيزة', to: 'بنها' },
  { id: 'trp-4', number: 'TRP-20261203-0002', vehicleId: 'veh-2', driverId: 'drv-2', date: '2026-12-03 15:30', distanceKm: 78.1, price: 950, commission: 95, status: 'approved', source: 'manual', from: 'بنها', to: 'المنصورة' },
  { id: 'trp-5', number: 'TRP-20261204-0001', vehicleId: 'veh-3', driverId: 'drv-1', date: '2026-12-04 05:55', distanceKm: 410.7, price: 3100, commission: 310, status: 'pending', source: 'auto', from: 'القاهرة', to: 'مرسى مطروح' },
  { id: 'trp-6', number: 'TRP-20261204-0002', vehicleId: 'veh-1', driverId: 'drv-1', date: '2026-12-04 19:05', distanceKm: 54.9, price: 600, commission: 60, status: 'rejected', source: 'manual', from: 'القاهرة', to: '6 أكتوبر' },
  { id: 'trp-7', number: 'TRP-20261204-0003', vehicleId: 'veh-4', driverId: 'drv-4', date: '2026-12-04 07:15', distanceKm: 268.3, price: 2200, commission: 220, status: 'approved', source: 'auto', from: 'طنطا', to: 'بورسعيد' },
  { id: 'trp-8', number: 'TRP-20261205-0001', vehicleId: 'veh-4', driverId: 'drv-4', date: '2026-12-05 06:30', distanceKm: 142.8, price: 1300, commission: 130, status: 'pending', source: 'auto', from: 'طنطا', to: 'الإسماعيلية' },
];

export const DEMO_EXPENSES: Expense[] = [
  { id: 'exp-1', driverId: 'drv-1', tripId: 'trp-1', category: 'وقود', amount: 4500, date: '2026-12-01', status: 'approved', note: 'تموين كامل', photo: { name: 'pump-20261201.jpg', capturedAt: '2026-12-01T06:42:00' } },
  { id: 'exp-2', driverId: 'drv-1', tripId: 'trp-1', category: 'طرق', amount: 35, date: '2026-12-01', status: 'approved', note: 'كارت الطريق', photo: { name: 'toll-20261201.jpg', capturedAt: '2026-12-01T07:05:00' } },
  { id: 'exp-3', driverId: 'drv-2', tripId: 'trp-3', category: 'صيانة', amount: 1200, date: '2026-12-03', status: 'pending', note: 'تغيير زيت' },
  { id: 'exp-4', driverId: 'drv-2', tripId: 'trp-4', category: 'طعام', amount: 80, date: '2026-12-03', status: 'approved', note: '' },
  { id: 'exp-5', driverId: 'drv-1', tripId: 'trp-5', category: 'طرق', amount: 150, date: '2026-12-04', status: 'pending', note: 'رسوم طريق' },
  { id: 'exp-6', driverId: 'drv-4', tripId: 'trp-7', category: 'وقود', amount: 3900, date: '2026-12-04', status: 'approved', note: 'تموين بورسعيد' },
  { id: 'exp-7', driverId: 'drv-4', tripId: 'trp-8', category: 'أخرى', amount: 220, date: '2026-12-05', status: 'pending', note: 'غسيل' },
];

export const DEMO_LEDGER: LedgerEntry[] = [
  { id: 'fin-1', driverId: 'drv-1', type: 'commission', amount: 185, date: '2026-12-01', note: 'عمولة رحلة TRP-20261201-0001', status: 'approved' },
  { id: 'fin-2', driverId: 'drv-1', type: 'commission', amount: 240, date: '2026-12-02', note: 'عمولة رحلة TRP-20261202-0001', status: 'approved' },
  { id: 'fin-3', driverId: 'drv-1', type: 'payment', amount: -200, date: '2026-12-03', note: 'دفعة نقدية', status: 'approved' },
  { id: 'fin-4', driverId: 'drv-1', type: 'advance', amount: -100, date: '2026-12-04', note: 'سلفة', status: 'approved' },
  { id: 'fin-5', driverId: 'drv-2', type: 'commission', amount: 95, date: '2026-12-03', note: 'عمولة رحلة TRP-20261203-0002', status: 'approved' },
  { id: 'fin-6', driverId: 'drv-2', type: 'bonus', amount: 50, date: '2026-12-04', note: 'مكافأة التزام', status: 'pending' },
  { id: 'fin-7', driverId: 'drv-4', type: 'commission', amount: 220, date: '2026-12-04', note: 'عمولة رحلة TRP-20261204-0003', status: 'approved' },
  { id: 'fin-8', driverId: 'drv-4', type: 'payment', amount: -150, date: '2026-12-05', note: 'دفعة نقدية', status: 'approved' },
];

export const DEMO_DEVICES: TrackingDevice[] = [
  { imei: '358899123456789', name: 'VT05S-01234', plate: 'أ ب ج 1234', vehicleId: 'veh-1', online: true, lastSeen: 'قبل دقيقة', speedKph: 62, accOn: true },
  { imei: '358899123456790', name: 'VT05S-01235', plate: 'د هـ و 5678', vehicleId: 'veh-2', online: true, lastSeen: 'قبل 3 دقايق', speedKph: 0, accOn: false },
  { imei: '358899123456791', name: 'VT05S-01236', plate: 'ز ح ط 9012', vehicleId: 'veh-3', online: false, lastSeen: 'قبل ساعتين', speedKph: 0, accOn: false },
  { imei: '358899123456792', name: 'VT05S-01237', plate: 'س ش ص 3344', vehicleId: 'veh-4', online: true, lastSeen: 'قبل 6 دقايق', speedKph: 48, accOn: true },
];

// السواق اللي النسخة بتفتح عليه في وضع السواق
export const DEMO_SESSION = { driverId: 'drv-1', vehicleId: 'veh-1' };

export const DEMO_FUEL: FuelEntry[] = [
  { id: 'fuel-1', driverId: 'drv-1', vehicleId: 'veh-1', date: '2026-12-01 06:40', liters: 180, pricePerLiter: 25, total: 4500, odometer: 214500, station: 'موبيل - طريق الإسكندرية الصحراوي', status: 'approved', photos: 1, photo: { name: 'pump-20261201.jpg', capturedAt: '2026-12-01T06:42:00' } },
  { id: 'fuel-2', driverId: 'drv-1', vehicleId: 'veh-1', date: '2026-12-02 05:50', liters: 120, pricePerLiter: 25, total: 3000, odometer: 214800, station: 'وطنية - بني سويف', status: 'approved', photos: 1, photo: { name: 'pump-20261202.jpg', capturedAt: '2026-12-02T05:52:00' } },
  { id: 'fuel-3', driverId: 'drv-1', vehicleId: 'veh-1', date: '2026-12-04 18:20', liters: 90, pricePerLiter: 25.4, total: 2286, odometer: 215050, station: 'تعاون - 6 أكتوبر', status: 'pending', photos: 1, photo: { name: 'pump-20261204.jpg', capturedAt: '2026-12-04T18:22:00' } },
  { id: 'fuel-4', driverId: 'drv-2', vehicleId: 'veh-2', date: '2026-12-03 07:10', liters: 140, pricePerLiter: 25, total: 3500, odometer: 98400, station: 'موبيل - الجيزة', status: 'approved', photos: 0, photo: null },
  { id: 'fuel-5', driverId: 'drv-4', vehicleId: 'veh-4', date: '2026-12-04 06:35', liters: 156, pricePerLiter: 25, total: 3900, odometer: 143200, station: 'وطنية - طنطا', status: 'approved', photos: 1, photo: { name: 'pump-20261204b.jpg', capturedAt: '2026-12-04T06:37:00' } },
];

export const DEMO_TOLL_CARDS: TollCard[] = [
  { id: 'card-1', label: 'كارت الطريق - أساسي', number: '•••• 4417', balance: 380, active: true },
  { id: 'card-2', label: 'كارت الطريق - احتياطي', number: '•••• 9032', balance: 65, active: true },
];

export const DEMO_TOLLS: TollEntry[] = [
  { id: 'toll-1', driverId: 'drv-1', cardId: 'card-1', date: '2026-12-01 09:05', amount: 35, note: 'بوابة الإسكندرية', status: 'approved' },
  { id: 'toll-2', driverId: 'drv-1', cardId: 'card-1', date: '2026-12-04 21:40', amount: 150, note: 'محور 26 يوليو', status: 'pending' },
  { id: 'toll-3', driverId: 'drv-2', cardId: 'card-2', date: '2026-12-03 11:15', amount: 40, note: 'بوابة بنها', status: 'approved' },
  { id: 'toll-4', driverId: 'drv-4', cardId: 'card-1', date: '2026-12-04 10:20', amount: 60, note: 'بوابة بورسعيد', status: 'approved' },
];

export const DEMO_MAINTENANCE: MaintenanceEntry[] = [
  { id: 'mnt-1', driverId: 'drv-1', vehicleId: 'veh-1', type: 'تغيير زيت', date: '2026-12-02 16:30', cost: 1200, odometer: 214900, note: 'زيت موتور + فلتر', status: 'approved', photos: 2 },
  { id: 'mnt-2', driverId: 'drv-2', vehicleId: 'veh-2', type: 'كاوتش', date: '2026-12-03 18:00', cost: 900, odometer: 98500, note: 'كاوتش خلفي يمين', status: 'pending', photos: 1 },
  { id: 'mnt-3', driverId: 'drv-4', vehicleId: 'veh-4', type: 'فرامل', date: '2026-12-05 08:10', cost: 1750, odometer: 143400, note: 'تيل فرامل أمامي', status: 'pending', photos: 1 },
];

export const DEMO_OUTBOX: OutboxItem[] = [
  { id: 'ob-1', kind: 'expense', label: 'مصروف: رسوم طريق 150 ج.م', at: '2026-12-04 21:42', status: 'pending' },
  { id: 'ob-2', kind: 'fuel', label: 'تموين: 90 لتر - تعاون 6 أكتوبر', at: '2026-12-04 18:24', status: 'pending' },
  { id: 'ob-3', kind: 'trip', label: 'رحلة TRP-20261204-0001', at: '2026-12-04 06:02', status: 'pending' },
];
