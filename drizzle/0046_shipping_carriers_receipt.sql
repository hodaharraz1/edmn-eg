ALTER TABLE "files" DROP CONSTRAINT "files_purpose_chk";--> statement-breakpoint
ALTER TABLE "orders" ADD COLUMN "receipt_file_id" uuid;--> statement-breakpoint
ALTER TABLE "shipments" ADD COLUMN "carrier_code" text DEFAULT 'manual' NOT NULL;--> statement-breakpoint
ALTER TABLE "shipments" ADD COLUMN "carrier_shipment_id" text;--> statement-breakpoint
ALTER TABLE "orders" ADD CONSTRAINT "orders_receipt_file_id_files_id_fk" FOREIGN KEY ("receipt_file_id") REFERENCES "public"."files"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "shipments_carrier_shipment_idx" ON "shipments" USING btree ("carrier_code","carrier_shipment_id");--> statement-breakpoint
ALTER TABLE "files" ADD CONSTRAINT "files_purpose_chk" CHECK ("files"."purpose" in ('PRODUCT_IMAGE', 'STORE_LOGO', 'STORE_BANNER', 'CATEGORY_IMAGE', 'BRAND_LOGO', 'CMS_IMAGE', 'REVIEW_PHOTO', 'SELLER_DOCUMENT', 'PAYMENT_PROOF', 'SHIPPING_WAYBILL', 'RETURN_EVIDENCE', 'DISPUTE_EVIDENCE', 'DEAL_EVIDENCE', 'WITHDRAWAL_PROOF', 'REFUND_PROOF', 'SUPPORT_ATTACHMENT', 'MESSAGE_ATTACHMENT', 'IDENTITY_DOCUMENT', 'CONDITION_EVIDENCE', 'ORDER_RECEIPT')) NOT VALID;--> statement-breakpoint
ALTER TABLE "files" VALIDATE CONSTRAINT "files_purpose_chk";