CREATE TABLE "price_alerts" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"product_id" uuid NOT NULL,
	"kind" text NOT NULL,
	"status" text DEFAULT 'ACTIVE' NOT NULL,
	"baseline_price" bigint,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"expires_at" timestamp with time zone NOT NULL,
	"last_notified_at" timestamp with time zone,
	"ended_at" timestamp with time zone,
	CONSTRAINT "price_alerts_kind_check" CHECK ("price_alerts"."kind" in ('PRICE_DROP', 'BACK_IN_STOCK')),
	CONSTRAINT "price_alerts_status_check" CHECK ("price_alerts"."status" in ('ACTIVE', 'TRIGGERED', 'CANCELLED', 'EXPIRED')),
	CONSTRAINT "price_alerts_baseline_check" CHECK ("price_alerts"."kind" <> 'PRICE_DROP' or "price_alerts"."baseline_price" is not null)
);
--> statement-breakpoint
ALTER TABLE "price_alerts" ADD CONSTRAINT "price_alerts_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "price_alerts" ADD CONSTRAINT "price_alerts_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "price_alerts_active_uq" ON "price_alerts" USING btree ("user_id","product_id","kind") WHERE "price_alerts"."status" = 'ACTIVE';--> statement-breakpoint
CREATE INDEX "price_alerts_product_active_idx" ON "price_alerts" USING btree ("product_id") WHERE "price_alerts"."status" = 'ACTIVE';--> statement-breakpoint
CREATE INDEX "price_alerts_user_idx" ON "price_alerts" USING btree ("user_id","status");