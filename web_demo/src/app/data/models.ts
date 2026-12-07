export type TripStatus = 'pending' | 'approved' | 'rejected';
export type ReviewStatus = 'pending' | 'approved' | 'rejected';
export type TripSource = 'auto' | 'manual';
export type LedgerType = 'commission' | 'payment' | 'advance' | 'deduction' | 'bonus';

export type UserRole = 'super' | 'owner' | 'driver';

/** مالك العربيات: بيدخل كأدمن على حسابه لوحده — عربياته وسواقينه بس. */
export interface Owner {
  id: string; company: string; name: string; phone: string; email: string; city: string;
  active: boolean; createdAt: string;
}

export interface Driver { id: string; ownerId: string; name: string; phone: string; licence: string; active: boolean; }
export interface Vehicle { id: string; ownerId: string; plate: string; name: string; brand: string; model: string; driverId: string | null; active: boolean; }
export interface Trip {
  id: string; number: string; vehicleId: string; driverId: string | null; date: string;
  distanceKm: number; price: number; commission: number; status: TripStatus; source: TripSource; from: string; to: string;
}
export interface Expense { id: string; driverId: string; tripId: string | null; category: string; amount: number; date: string; status: ReviewStatus; note: string; photo?: EntryPhoto | null; }
export interface LedgerEntry { id: string; driverId: string; type: LedgerType; amount: number; date: string; note: string; status: ReviewStatus; }
export interface TrackingDevice { imei: string; name: string; plate: string; vehicleId: string | null; online: boolean; lastSeen: string; speedKph: number; accOn: boolean; }
export interface Balance { confirmed: number; pending: number; }

export type OutboxStatus = 'pending' | 'sent';
export type EntryKind = 'fuel' | 'expense' | 'maintenance' | 'toll';

/** صورة المصروف: وقت التصوير متخزن معاها، وممكن تكون مش موجودة أصلاً. */
export interface EntryPhoto { name: string; capturedAt: string }

export interface FuelEntry {
  id: string; driverId: string; vehicleId: string; date: string;
  liters: number; pricePerLiter: number; total: number; odometer: number;
  station: string; status: ReviewStatus; photos: number; photo?: EntryPhoto | null;
}
export interface TollEntry {
  id: string; driverId: string; cardId: string; date: string;
  amount: number; note: string; status: ReviewStatus; photo?: EntryPhoto | null;
}
export interface TollCard {
  id: string; label: string; number: string; balance: number; active: boolean;
}
export interface MaintenanceEntry {
  id: string; driverId: string; vehicleId: string; type: string; date: string;
  cost: number; odometer: number; note: string; status: ReviewStatus; photos: number; photo?: EntryPhoto | null;
}
export interface OutboxItem {
  id: string; kind: EntryKind | 'trip'; label: string; at: string; status: OutboxStatus;
}
