CREATE TABLE "content_reports" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"reporter_user_id" uuid NOT NULL,
	"target_type" text NOT NULL,
	"product_id" uuid,
	"seller_id" uuid,
	"target_user_id" uuid,
	"reason" text NOT NULL,
	"note" text,
	"status" text DEFAULT 'NEW' NOT NULL,
	"handled_by" uuid,
	"handled_at" timestamp with time zone,
	"resolution_note" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "content_reports_target_chk" CHECK ("content_reports"."target_type" in ('PRODUCT', 'SELLER', 'USER')),
	CONSTRAINT "content_reports_reason_chk" CHECK ("content_reports"."reason" in ('SCAM', 'PROHIBITED_ITEM', 'COUNTERFEIT', 'INAPPROPRIATE', 'HARASSMENT', 'WRONG_INFO', 'OTHER')),
	CONSTRAINT "content_reports_status_chk" CHECK ("content_reports"."status" in ('NEW', 'UNDER_REVIEW', 'REMOVED', 'REJECTED')),
	CONSTRAINT "content_reports_note_chk" CHECK ("content_reports"."note" is null or char_length("content_reports"."note") <= 500),
	CONSTRAINT "content_reports_binding_chk" CHECK (("content_reports"."target_type" = 'PRODUCT' and "content_reports"."product_id" is not null and "content_reports"."target_user_id" is null)
       or ("content_reports"."target_type" = 'SELLER' and "content_reports"."seller_id" is not null and "content_reports"."product_id" is null and "content_reports"."target_user_id" is null)
       or ("content_reports"."target_type" = 'USER' and "content_reports"."target_user_id" is not null and "content_reports"."product_id" is null and "content_reports"."seller_id" is null))
);
--> statement-breakpoint
CREATE TABLE "user_blocks" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"blocker_user_id" uuid NOT NULL,
	"blocked_user_id" uuid,
	"blocked_seller_id" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "user_blocks_one_target_chk" CHECK (("user_blocks"."blocked_user_id" is not null) <> ("user_blocks"."blocked_seller_id" is not null)),
	CONSTRAINT "user_blocks_not_self_chk" CHECK ("user_blocks"."blocked_user_id" is null or "user_blocks"."blocked_user_id" <> "user_blocks"."blocker_user_id")
);
--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_reporter_user_id_users_id_fk" FOREIGN KEY ("reporter_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_seller_id_sellers_id_fk" FOREIGN KEY ("seller_id") REFERENCES "public"."sellers"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_target_user_id_users_id_fk" FOREIGN KEY ("target_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_handled_by_users_id_fk" FOREIGN KEY ("handled_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "user_blocks" ADD CONSTRAINT "user_blocks_blocker_user_id_users_id_fk" FOREIGN KEY ("blocker_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "user_blocks" ADD CONSTRAINT "user_blocks_blocked_user_id_users_id_fk" FOREIGN KEY ("blocked_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "user_blocks" ADD CONSTRAINT "user_blocks_blocked_seller_id_sellers_id_fk" FOREIGN KEY ("blocked_seller_id") REFERENCES "public"."sellers"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "content_reports_status_idx" ON "content_reports" USING btree ("status","created_at");--> statement-breakpoint
CREATE INDEX "content_reports_reporter_idx" ON "content_reports" USING btree ("reporter_user_id","created_at");--> statement-breakpoint
CREATE UNIQUE INDEX "content_reports_open_product_uq" ON "content_reports" USING btree ("reporter_user_id","product_id") WHERE "content_reports"."product_id" is not null and "content_reports"."status" in ('NEW','UNDER_REVIEW');--> statement-breakpoint
CREATE UNIQUE INDEX "content_reports_open_seller_uq" ON "content_reports" USING btree ("reporter_user_id","seller_id") WHERE "content_reports"."target_type" = 'SELLER' and "content_reports"."status" in ('NEW','UNDER_REVIEW');--> statement-breakpoint
CREATE UNIQUE INDEX "content_reports_open_user_uq" ON "content_reports" USING btree ("reporter_user_id","target_user_id") WHERE "content_reports"."target_type" = 'USER' and "content_reports"."status" in ('NEW','UNDER_REVIEW');--> statement-breakpoint
CREATE UNIQUE INDEX "user_blocks_user_uq" ON "user_blocks" USING btree ("blocker_user_id","blocked_user_id") WHERE "user_blocks"."blocked_user_id" is not null;--> statement-breakpoint
CREATE UNIQUE INDEX "user_blocks_seller_uq" ON "user_blocks" USING btree ("blocker_user_id","blocked_seller_id") WHERE "user_blocks"."blocked_seller_id" is not null;--> statement-breakpoint
CREATE INDEX "user_blocks_blocked_user_idx" ON "user_blocks" USING btree ("blocked_user_id");