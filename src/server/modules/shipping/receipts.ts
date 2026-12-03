import { eq, inArray, sql } from 'drizzle-orm';
import { audit } from '@/server/audit/audit';
import { hasPermission, requireUser, type Actor } from '@/server/core/actor';
import { forbidden, notFound } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { files, orderItems, orders, sellerOrders, sellers, stores } from '@/server/db/schema';
import { storeUpload } from '@/server/storage/uploads';
import { formatEGP } from '@/lib/format';
import { label } from '@/lib/i18n/labels';
import { drawRTL, PAGE, registerArabicFonts, renderPdf } from './pdf';

/**
 * PKG-SHIPPING-01 — «إيصال طلب» (order receipt) PDF.
 *
 * NOT a tax invoice: the document is titled «إيصال طلب» and carries the explicit note
 * «هذا الإيصال ليس فاتورة ضريبية إلكترونية». ETA e-invoicing is a documented FUTURE item
 * (docs/EINVOICE_ETA_FUTURE.md) — nothing here pretends to be one.
 *
 * Access: order owner, the sellers of its sub-orders, and staff with orders.view.
 * The PDF is generated server-side, cached on orders.receipt_file_id (purpose ORDER_RECEIPT,
 * PRIVATE — served only through the authorization-checked /api/files/:id route) and
 * regenerated when the cached file is gone.
 */

export interface OrderReceiptResult {
  fileId: string;
  generated: boolean;
}

/** Seller-side access: owner or an active member of any seller that has a sub-order in this order. */
async function sellerHasOrderAccess(actor: Actor, orderId: string): Promise<boolean> {
  if (!actor.userId) return false;
  const res = await db.execute(sql`select 1 as ok from seller_orders so join sellers s on s.id = so.seller_id
    left join seller_members m on m.seller_id = so.seller_id and m.user_id = ${actor.userId} and m.is_active
    where so.order_id = ${orderId} and (s.owner_user_id = ${actor.userId} or m.user_id is not null) limit 1`);
  return res.rows.length > 0;
}

export async function ensureOrderReceipt(actor: Actor, orderId: string): Promise<OrderReceiptResult> {
  const [order] = await db.select().from(orders).where(eq(orders.id, orderId));
  if (!order) throw notFound('الطلب');
  const uid = requireUser(actor);
  const isOwner = order.customerId === uid;
  const isStaff = hasPermission(actor, 'orders.view');
  const isSeller = !isOwner && !isStaff ? await sellerHasOrderAccess(actor, orderId) : false;
  if (!isOwner && !isStaff && !isSeller) throw forbidden();

  if (order.receiptFileId) {
    const [f] = await db.select({ id: files.id, deletedAt: files.deletedAt }).from(files).where(eq(files.id, order.receiptFileId));
    if (f && !f.deletedAt) return { fileId: f.id, generated: false };
  }

  const pdf = await renderOrderReceipt(orderId);
  // Race-safe: two concurrent first requests both render, but only the first to lock the order row stores the file.
  return db.transaction(async (tx) => {
    const [locked] = await tx.select({ receiptFileId: orders.receiptFileId }).from(orders).where(eq(orders.id, order.id)).for('update');
    if (locked?.receiptFileId) return { fileId: locked.receiptFileId, generated: false };
    const stored = await storeUpload(tx, actor, { purpose: 'ORDER_RECEIPT', data: pdf, originalName: `receipt-${order.number}.pdf` });
    await tx.update(orders).set({ receiptFileId: stored.id }).where(eq(orders.id, order.id));
    await audit(tx, actor, { action: 'order.receipt_generated', entityType: 'order', entityId: order.id, newValues: { fileId: stored.id } });
    return { fileId: stored.id, generated: true };
  });
}

export async function renderOrderReceipt(orderId: string): Promise<Buffer> {
  const [order] = await db.select().from(orders).where(eq(orders.id, orderId));
  if (!order) throw notFound('الطلب');
  const sos = await db.select().from(sellerOrders).where(eq(sellerOrders.orderId, order.id));
  const soIds = sos.map((s) => s.id);
  const items = soIds.length ? await db.select().from(orderItems).where(inArray(orderItems.sellerOrderId, soIds)) : [];
  const sellerIds = [...new Set(sos.map((s) => s.sellerId))];
  const storeRows = sellerIds.length ? await db.select({ sellerId: stores.sellerId, name: stores.name }).from(stores).where(inArray(stores.sellerId, sellerIds)) : [];
  const sellerRows = sellerIds.length ? await db.select({ id: sellers.id, legalName: sellers.legalName }).from(sellers).where(inArray(sellers.id, sellerIds)) : [];
  const storeOf = new Map(storeRows.map((s) => [s.sellerId, s.name]));
  const legalOf = new Map(sellerRows.map((s) => [s.id, s.legalName]));

  return renderPdf((doc) => {
    const f = registerArabicFonts(doc);
    const RX = PAGE.right;
    let y = 55;
    doc.font(f.bold).fontSize(22);
    drawRTL(doc, 'أضمن', RX, y); y += 34;
    doc.font(f.bold).fontSize(17);
    drawRTL(doc, 'إيصال طلب', RX, y); y += 26;
    doc.font(f.regular).fontSize(9);
    drawRTL(doc, 'هذا الإيصال ليس فاتورة ضريبية إلكترونية', RX, y); y += 26;
    doc.font(f.regular).fontSize(11);
    drawRTL(doc, `رقم الطلب: ${order.number}`, RX, y); y += 19;
    drawRTL(doc, `التاريخ: ${new Date(order.placedAt).toLocaleDateString('ar-EG-u-nu-latn', { timeZone: 'Africa/Cairo' })}`, RX, y); y += 19;
    drawRTL(doc, `طريقة الدفع: ${label('paymentMethod', order.paymentMethod)}`, RX, y); y += 26;

    for (const so of sos) {
      const soItems = items.filter((i) => i.sellerOrderId === so.id);
      doc.font(f.bold).fontSize(12);
      drawRTL(doc, `المتجر: ${storeOf.get(so.sellerId) ?? legalOf.get(so.sellerId) ?? '—'}`, RX, y); y += 20;
      doc.font(f.regular).fontSize(10);
      for (const it of soItems) {
        drawRTL(doc, `${it.titleSnapshot}${it.variantLabel ? ` — ${it.variantLabel}` : ''} × ${it.quantity} — ${formatEGP(it.lineTotal)}`, RX, y);
        y += 17;
      }
      y += 6;
    }

    doc.font(f.regular).fontSize(11);
    const rows: [string, string][] = [['الإجمالي الفرعي', formatEGP(order.merchandiseTotal)]];
    if (order.discountTotal) rows.push(['الخصم', `- ${formatEGP(order.discountTotal)}`]);
    rows.push(['الشحن', formatEGP(order.shippingTotal)]);
    if (order.buyerFeeTotal) rows.push(['رسوم الخدمة', formatEGP(order.buyerFeeTotal)]);
    if (order.codFee) rows.push(['رسوم الدفع عند الاستلام', formatEGP(order.codFee)]);
    for (const [k, v] of rows) {
      drawRTL(doc, `${k}: ${v}`, RX, y);
      y += 18;
    }
    y += 4;
    doc.font(f.bold).fontSize(14);
    drawRTL(doc, `الإجمالي: ${formatEGP(order.grandTotal)}`, RX, y);
  });
}
