import { and, eq, sql } from 'drizzle-orm';
import { audit, recordTransition } from '@/server/audit/audit';
import { requireSeller, type Actor } from '@/server/core/actor';
import { forbidden, invalidState, notFound, validation } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { governorates, orders, sellerOrders, sellers, shipmentDocuments, shipments, stores } from '@/server/db/schema';
import { storeUpload } from '@/server/storage/uploads';
import { resolveCarrier } from './carriers';
import { renderWaybillPdf } from './waybill';
import { formatEGP } from '@/lib/format';

/**
 * PKG-SHIPPING-01 — seller «اطلب مندوب»: create a carrier shipment for a seller order
 * and generate the printable waybill PDF. The manual flow (saveShipment with a typed
 * carrier name + tracking number) stays untouched as the alternative.
 *
 * Idempotent per seller order + carrier: re-clicking returns the existing carrier
 * shipment instead of creating a duplicate at the carrier.
 */

export interface RequestPickupResult {
  shipmentId: string;
  carrierCode: string;
  carrierNameAr: string;
  carrierShipmentId: string;
  trackingNumber: string;
  waybillFileId: string;
  alreadyRequested: boolean;
}

function addressLine(parts: (string | null | undefined)[]): string {
  return parts.filter((p): p is string => !!p && !!p.trim()).join('، ');
}

export async function requestCarrierPickup(actor: Actor, soId: string, input: { carrierCode: string; weightGrams?: number; note?: string }): Promise<RequestPickupResult> {
  const sellerId = requireSeller(actor, 'orders.manage');
  const carrier = resolveCarrier(input.carrierCode); // fails closed (503) when not configured
  const weightGrams = input.weightGrams && Number.isFinite(input.weightGrams) && input.weightGrams > 0 ? Math.round(input.weightGrams) : null;
  if (input.weightGrams != null && !weightGrams) throw validation('الوزن غير صالح');

  return db.transaction(async (tx) => {
    const [so] = await tx.select().from(sellerOrders).where(eq(sellerOrders.id, soId)).for('update');
    if (!so) throw notFound('الطلب');
    if (so.sellerId !== sellerId) throw forbidden();
    if (so.cancellationRequestedAt) throw invalidState('فيه طلب إلغاء من المشتري لازم يتحسم قبل طلب المندوب');
    if (!['SELLER_CONFIRMED', 'PROCESSING', 'READY_TO_SHIP'].includes(so.status)) {
      throw invalidState('لا يمكن طلب مندوب في الحالة الحالية للطلب');
    }

    // Idempotent: an existing carrier shipment for this seller order + carrier is returned as-is.
    const [existing] = await tx.select().from(shipments).where(eq(shipments.sellerOrderId, so.id)).for('update');
    if (existing && existing.carrierCode === carrier.code && existing.carrierShipmentId) {
      const [doc] = await tx
        .select({ fileId: shipmentDocuments.fileId })
        .from(shipmentDocuments)
        .where(and(eq(shipmentDocuments.shipmentId, existing.id), eq(shipmentDocuments.kind, 'WAYBILL')))
        .orderBy(shipmentDocuments.createdAt)
        .limit(1);
      if (doc) {
        return {
          shipmentId: existing.id,
          carrierCode: carrier.code,
          carrierNameAr: carrier.displayNameAr,
          carrierShipmentId: existing.carrierShipmentId,
          trackingNumber: existing.trackingNumber ?? existing.carrierShipmentId,
          waybillFileId: doc.fileId,
          alreadyRequested: true,
        };
      }
      // Shipment exists but the waybill is missing (earlier failure): regenerate below.
    }
    if (existing && existing.status !== 'CREATED') throw invalidState('الشحنة بدأت بالفعل ولا يمكن إعادة طلبها');

    const [o] = await tx.select().from(orders).where(eq(orders.id, so.orderId));
    const [seller] = await tx.select().from(sellers).where(eq(sellers.id, so.sellerId));
    const [store] = await tx.select().from(stores).where(eq(stores.sellerId, so.sellerId)).limit(1);
    if (!o || !seller) throw notFound('بيانات الطلب');

    const ship = o.shippingAddress as Record<string, string | undefined>;
    const fromGovId = seller.governorateId;
    const [fromGov] = fromGovId ? await tx.select({ nameAr: governorates.nameAr }).from(governorates).where(eq(governorates.id, fromGovId)) : [null];

    const [{ itemCount }] = (await tx.execute<{ itemCount: number }>(sql`select coalesce(sum(quantity), 1)::int as "itemCount" from order_items where seller_order_id = ${so.id}`)).rows;
    const codPiastres = o.paymentMethod === 'COD' ? so.grossTotal + (o.codFee ?? 0) : 0;

    const created = await carrier.createShipment({
      sellerOrderId: so.id,
      orderNumber: `${o.number}-${so.suffix}`,
      fromAddress: {
        governorate: fromGov?.nameAr ?? '',
        city: seller.city ?? '',
        addressLine: seller.addressLine ?? seller.businessAddress ?? '',
        contactName: store?.name ?? seller.legalName ?? 'بائع',
        phone: seller.mobile ?? '',
      },
      toAddress: {
        governorate: ship.governorate ?? '',
        city: ship.city ?? '',
        addressLine: addressLine([ship.district, ship.street, ship.building && `عقار ${ship.building}`, ship.landmark && `علامة: ${ship.landmark}`]),
        contactName: ship.recipientName ?? '',
        phone: ship.phone ?? '',
      },
      weightGrams: weightGrams ?? Math.max(1, itemCount) * 500, // estimate: 500g per item
      codPiastres,
      note: input.note,
    });

    const shipmentValues = {
      carrierName: carrier.displayNameAr,
      carrierCode: carrier.code,
      carrierShipmentId: created.carrierShipmentId,
      trackingNumber: created.trackingNumber,
      note: input.note ?? null,
    };
    let shipmentId: string;
    if (existing) {
      await tx.update(shipments).set(shipmentValues).where(eq(shipments.id, existing.id));
      shipmentId = existing.id;
    } else {
      const [s] = await tx.insert(shipments).values({ ...shipmentValues, sellerOrderId: so.id, createdBy: actor.userId }).returning({ id: shipments.id });
      shipmentId = s.id;
      await recordTransition(tx, actor, 'shipment', s.id, null, 'CREATED');
    }

    const pdf = created.waybillPdf ?? (await renderWaybillPdf({
      trackingNumber: created.trackingNumber,
      carrierNameAr: carrier.displayNameAr,
      orderLabel: `${o.number}-${so.suffix}`,
      date: new Date().toLocaleDateString('ar-EG-u-nu-latn', { timeZone: 'Africa/Cairo' }),
      seller: {
        storeName: store?.name ?? seller.legalName ?? 'بائع',
        contactName: seller.legalName ?? '',
        phone: seller.mobile ?? '',
        address: addressLine([fromGov?.nameAr, seller.city, seller.addressLine ?? seller.businessAddress]),
      },
      buyer: {
        name: ship.recipientName ?? '',
        phone: ship.phone ?? '',
        address: addressLine([ship.governorate, ship.city, ship.district, ship.street, ship.building && `عقار ${ship.building}`, ship.apartment && `شقة ${ship.apartment}`]),
      },
      codPiastres,
      formatEGP,
      note: input.note,
    }));

    const f = await storeUpload(tx, actor, { purpose: 'SHIPPING_WAYBILL', data: pdf, originalName: `waybill-${o.number}-${so.suffix}.pdf` });
    await tx.insert(shipmentDocuments).values({ shipmentId, fileId: f.id, kind: 'WAYBILL', uploadedBy: actor.userId });

    await audit(tx, actor, {
      action: 'shipment.carrier_pickup_requested',
      entityType: 'shipment',
      entityId: shipmentId,
      newValues: { carrier: carrier.code, carrierShipmentId: created.carrierShipmentId, trackingNumber: created.trackingNumber, codPiastres, weightGrams: weightGrams ?? Math.max(1, itemCount) * 500 },
    });

    return {
      shipmentId,
      carrierCode: carrier.code,
      carrierNameAr: carrier.displayNameAr,
      carrierShipmentId: created.carrierShipmentId,
      trackingNumber: created.trackingNumber,
      waybillFileId: f.id,
      alreadyRequested: false,
    };
  });
}
