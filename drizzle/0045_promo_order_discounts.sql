ALTER TABLE "seller_orders" DROP CONSTRAINT "seller_orders_fin_chk";--> statement-breakpoint
ALTER TABLE "carts" ADD COLUMN "coupon_code" text;--> statement-breakpoint
ALTER TABLE "seller_orders" ADD COLUMN "platform_discount_total" bigint DEFAULT 0 NOT NULL;--> statement-breakpoint
-- PKG migration rule: new/changed CHECKs on tables with data go in NOT VALID, then validate.
ALTER TABLE "seller_orders" ADD CONSTRAINT "seller_orders_fin_chk" CHECK ("seller_orders"."gross_total" = "seller_orders"."merchandise_subtotal" + "seller_orders"."shipping_fee" + "seller_orders"."buyer_fee_total" - "seller_orders"."discount_total"
          and "seller_orders"."seller_net" = "seller_orders"."gross_total" - "seller_orders"."commission_total" + "seller_orders"."platform_discount_total"
          and "seller_orders"."platform_discount_total" >= 0 and "seller_orders"."platform_discount_total" <= "seller_orders"."discount_total"
          and "seller_orders"."commission_total" >= 0 and "seller_orders"."refunded_total" >= 0 and "seller_orders"."refunded_total" <= "seller_orders"."gross_total") NOT VALID;--> statement-breakpoint
ALTER TABLE "seller_orders" VALIDATE CONSTRAINT "seller_orders_fin_chk";