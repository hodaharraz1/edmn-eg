CREATE TABLE "coupon_categories" (
	"coupon_id" uuid NOT NULL,
	"category_id" uuid NOT NULL
);
--> statement-breakpoint
CREATE TABLE "coupon_products" (
	"coupon_id" uuid NOT NULL,
	"product_id" uuid NOT NULL
);
--> statement-breakpoint
CREATE TABLE "coupon_redemptions" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"coupon_id" uuid NOT NULL,
	"customer_id" uuid NOT NULL,
	"order_id" uuid NOT NULL,
	"discount_piastres" bigint NOT NULL,
	"status" text DEFAULT 'RESERVED' NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "coupon_redemptions_status_check" CHECK ("coupon_redemptions"."status" in ('RESERVED', 'APPLIED', 'RELEASED')),
	CONSTRAINT "coupon_redemptions_discount_positive" CHECK ("coupon_redemptions"."discount_piastres" > 0)
);
--> statement-breakpoint
CREATE TABLE "coupons" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"code" text NOT NULL,
	"type" text NOT NULL,
	"percent_bps" integer,
	"fixed_piastres" bigint,
	"max_discount_piastres" bigint,
	"min_order_piastres" bigint DEFAULT 0 NOT NULL,
	"starts_at" timestamp with time zone NOT NULL,
	"ends_at" timestamp with time zone NOT NULL,
	"usage_limit_total" integer,
	"usage_limit_per_customer" integer DEFAULT 1 NOT NULL,
	"first_order_only" boolean DEFAULT false NOT NULL,
	"scope" text DEFAULT 'PLATFORM' NOT NULL,
	"store_id" uuid,
	"condition" text DEFAULT 'NEW_AND_USED' NOT NULL,
	"funder" text NOT NULL,
	"status" text DEFAULT 'DRAFT' NOT NULL,
	"budget_cap_piastres" bigint,
	"allow_stack_with_flash" boolean DEFAULT false NOT NULL,
	"created_by" uuid,
	"approved_by" uuid,
	"approved_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "coupons_type_check" CHECK ("coupons"."type" in ('PERCENT', 'FIXED', 'FREE_SHIPPING')),
	CONSTRAINT "coupons_scope_check" CHECK ("coupons"."scope" in ('PLATFORM', 'CATEGORIES', 'STORE', 'PRODUCTS')),
	CONSTRAINT "coupons_funder_check" CHECK ("coupons"."funder" in ('PLATFORM', 'SELLER')),
	CONSTRAINT "coupons_condition_check" CHECK ("coupons"."condition" in ('NEW_ONLY', 'NEW_AND_USED')),
	CONSTRAINT "coupons_status_check" CHECK ("coupons"."status" in ('DRAFT', 'PENDING_APPROVAL', 'ACTIVE', 'PAUSED', 'EXPIRED')),
	CONSTRAINT "coupons_value_by_type" CHECK ((
      ("coupons"."type" = 'PERCENT' and "coupons"."percent_bps" between 1 and 10000 and "coupons"."fixed_piastres" is null) or
      ("coupons"."type" = 'FIXED' and "coupons"."fixed_piastres" > 0 and "coupons"."percent_bps" is null) or
      ("coupons"."type" = 'FREE_SHIPPING' and "coupons"."percent_bps" is null and "coupons"."fixed_piastres" is null)
    )),
	CONSTRAINT "coupons_window_check" CHECK ("coupons"."ends_at" > "coupons"."starts_at"),
	CONSTRAINT "coupons_limits_check" CHECK (("coupons"."usage_limit_total" is null or "coupons"."usage_limit_total" > 0) and "coupons"."usage_limit_per_customer" > 0),
	CONSTRAINT "coupons_seller_scope_check" CHECK ("coupons"."funder" = 'PLATFORM' or ("coupons"."scope" = 'STORE' and "coupons"."store_id" is not null)),
	CONSTRAINT "coupons_code_shape" CHECK ("coupons"."code" = upper("coupons"."code") and "coupons"."code" !~ '\s' and length("coupons"."code") between 3 and 40)
);
--> statement-breakpoint
CREATE TABLE "flash_deals" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"product_id" uuid NOT NULL,
	"variant_id" uuid,
	"deal_price_piastres" bigint NOT NULL,
	"quantity_total" integer NOT NULL,
	"quantity_sold" integer DEFAULT 0 NOT NULL,
	"starts_at" timestamp with time zone NOT NULL,
	"ends_at" timestamp with time zone NOT NULL,
	"status" text DEFAULT 'PENDING_APPROVAL' NOT NULL,
	"baseline_min_price_piastres" bigint NOT NULL,
	"submitted_by" uuid NOT NULL,
	"approved_by" uuid,
	"approved_at" timestamp with time zone,
	"decision_note" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "flash_deals_status_check" CHECK ("flash_deals"."status" in ('PENDING_APPROVAL', 'ACTIVE', 'REJECTED', 'ENDED', 'CANCELLED')),
	CONSTRAINT "flash_deals_qty_check" CHECK ("flash_deals"."quantity_total" > 0 and "flash_deals"."quantity_sold" >= 0 and "flash_deals"."quantity_sold" <= "flash_deals"."quantity_total"),
	CONSTRAINT "flash_deals_window_check" CHECK ("flash_deals"."ends_at" > "flash_deals"."starts_at"),
	CONSTRAINT "flash_deals_price_check" CHECK ("flash_deals"."deal_price_piastres" > 0 and "flash_deals"."deal_price_piastres" < "flash_deals"."baseline_min_price_piastres")
);
--> statement-breakpoint
ALTER TABLE "coupon_categories" ADD CONSTRAINT "coupon_categories_coupon_id_coupons_id_fk" FOREIGN KEY ("coupon_id") REFERENCES "public"."coupons"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupon_categories" ADD CONSTRAINT "coupon_categories_category_id_categories_id_fk" FOREIGN KEY ("category_id") REFERENCES "public"."categories"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupon_products" ADD CONSTRAINT "coupon_products_coupon_id_coupons_id_fk" FOREIGN KEY ("coupon_id") REFERENCES "public"."coupons"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupon_products" ADD CONSTRAINT "coupon_products_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupon_redemptions" ADD CONSTRAINT "coupon_redemptions_coupon_id_coupons_id_fk" FOREIGN KEY ("coupon_id") REFERENCES "public"."coupons"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupon_redemptions" ADD CONSTRAINT "coupon_redemptions_customer_id_users_id_fk" FOREIGN KEY ("customer_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupon_redemptions" ADD CONSTRAINT "coupon_redemptions_order_id_orders_id_fk" FOREIGN KEY ("order_id") REFERENCES "public"."orders"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupons" ADD CONSTRAINT "coupons_store_id_stores_id_fk" FOREIGN KEY ("store_id") REFERENCES "public"."stores"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupons" ADD CONSTRAINT "coupons_created_by_users_id_fk" FOREIGN KEY ("created_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "coupons" ADD CONSTRAINT "coupons_approved_by_users_id_fk" FOREIGN KEY ("approved_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "flash_deals" ADD CONSTRAINT "flash_deals_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "flash_deals" ADD CONSTRAINT "flash_deals_variant_id_product_variants_id_fk" FOREIGN KEY ("variant_id") REFERENCES "public"."product_variants"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "flash_deals" ADD CONSTRAINT "flash_deals_submitted_by_users_id_fk" FOREIGN KEY ("submitted_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "flash_deals" ADD CONSTRAINT "flash_deals_approved_by_users_id_fk" FOREIGN KEY ("approved_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "coupon_categories_pk" ON "coupon_categories" USING btree ("coupon_id","category_id");--> statement-breakpoint
CREATE UNIQUE INDEX "coupon_products_pk" ON "coupon_products" USING btree ("coupon_id","product_id");--> statement-breakpoint
CREATE UNIQUE INDEX "coupon_redemptions_order_unique" ON "coupon_redemptions" USING btree ("order_id");--> statement-breakpoint
CREATE INDEX "coupon_redemptions_coupon_status_idx" ON "coupon_redemptions" USING btree ("coupon_id","status");--> statement-breakpoint
CREATE INDEX "coupon_redemptions_customer_idx" ON "coupon_redemptions" USING btree ("customer_id","coupon_id");--> statement-breakpoint
CREATE UNIQUE INDEX "coupons_code_unique" ON "coupons" USING btree ("code");--> statement-breakpoint
CREATE INDEX "coupons_status_window_idx" ON "coupons" USING btree ("status","starts_at","ends_at");--> statement-breakpoint
CREATE INDEX "coupons_store_idx" ON "coupons" USING btree ("store_id");--> statement-breakpoint
CREATE INDEX "flash_deals_active_idx" ON "flash_deals" USING btree ("status","starts_at","ends_at");--> statement-breakpoint
CREATE INDEX "flash_deals_product_idx" ON "flash_deals" USING btree ("product_id");--> statement-breakpoint
CREATE INDEX "flash_deals_variant_idx" ON "flash_deals" USING btree ("variant_id");