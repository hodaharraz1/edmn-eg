# Egyptian Tax Authority (ETA) e-invoicing — FUTURE item

Status: NOT implemented. Nothing in this repository issues or submits tax invoices.

The «إيصال طلب» PDF (PKG-SHIPPING-01) is an order receipt only. It is titled «إيصال طلب» and states
«هذا الإيصال ليس فاتورة ضريبية إلكترونية». It must never be labelled «فاتورة ضريبية».

Open points for a future package (needs legal/accounting input before any build):
- Who is the issuer for each sub-order (the seller, or EDMN for its fee) and the registration needed.
- ETA e-invoice / e-receipt API onboarding, signing certificate and sandbox access.
- Mapping of order items, discounts, shipping and fees to ETA document lines and tax codes.
- Storage, numbering and retention of issued documents; credit notes for refunds and returns.
