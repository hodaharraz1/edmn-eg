import { drawRTL, PAGE, registerArabicFonts, renderPdf } from './pdf';

/**
 * PKG-SHIPPING-01 — waybill (بوليصة شحن) PDF for the seller «اطلب مندوب» flow.
 * Printed by the seller and handed to the courier. Same Arabic renderer as receipts.
 */

export interface WaybillData {
  trackingNumber: string;
  carrierNameAr: string;
  orderLabel: string; // e.g. 100001-A
  date: string; // formatted ar-EG
  seller: { storeName: string; contactName: string; phone: string; address: string };
  buyer: { name: string; phone: string; address: string };
  codPiastres: number;
  formatEGP: (p: number) => string;
  note?: string | null;
}

export async function renderWaybillPdf(d: WaybillData): Promise<Buffer> {
  return renderPdf((doc) => {
    const f = registerArabicFonts(doc);
    const RX = PAGE.right;
    let y = 60;
    doc.font(f.bold).fontSize(20);
    drawRTL(doc, 'بوليصة شحن — أضمن', RX, y);
    y += 34;
    doc.font(f.regular).fontSize(11);
    drawRTL(doc, `شركة الشحن: ${d.carrierNameAr}`, RX, y); y += 20;
    drawRTL(doc, `التاريخ: ${d.date}`, RX, y); y += 20;
    drawRTL(doc, `رقم الطلب: ${d.orderLabel}`, RX, y); y += 28;
    doc.font(f.bold).fontSize(16);
    drawRTL(doc, `رقم التتبع: ${d.trackingNumber}`, RX, y); y += 32;
    doc.font(f.bold).fontSize(12);
    drawRTL(doc, 'المرسل (البائع)', RX, y); y += 20;
    doc.font(f.regular).fontSize(11);
    drawRTL(doc, `${d.seller.storeName} — ${d.seller.contactName}`, RX, y); y += 18;
    drawRTL(doc, `هاتف: ${d.seller.phone}`, RX, y); y += 18;
    drawRTL(doc, `العنوان: ${d.seller.address}`, RX, y); y += 26;
    doc.font(f.bold).fontSize(12);
    drawRTL(doc, 'المستلم (العميل)', RX, y); y += 20;
    doc.font(f.regular).fontSize(11);
    drawRTL(doc, d.buyer.name, RX, y); y += 18;
    drawRTL(doc, `هاتف: ${d.buyer.phone}`, RX, y); y += 18;
    drawRTL(doc, `العنوان: ${d.buyer.address}`, RX, y); y += 26;
    if (d.codPiastres > 0) {
      doc.font(f.bold).fontSize(13);
      drawRTL(doc, `المبلغ المطلوب تحصيله من العميل: ${d.formatEGP(d.codPiastres)}`, RX, y); y += 24;
    }
    if (d.note) {
      doc.font(f.regular).fontSize(10);
      drawRTL(doc, `ملاحظات: ${d.note}`, RX, y); y += 18;
    }
    doc.font(f.regular).fontSize(9);
    drawRTL(doc, 'صدرت هذه البوليصة من منصة أضمن. لا تعطِ الشحنة للمندوب بدون مراجعة رقم التتبع.', RX, y);
  });
}
