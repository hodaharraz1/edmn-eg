CREATE TABLE "deal_reports" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"deal_id" uuid NOT NULL,
	"reporter_user_id" uuid NOT NULL,
	"reason" text NOT NULL,
	"note" text,
	"status" text DEFAULT 'OPEN' NOT NULL,
	"reviewed_by" uuid,
	"reviewed_at" timestamp with time zone,
	"review_note" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "deal_reports_reason_chk" CHECK ("deal_reports"."reason" in ('NOT_AS_DESCRIBED', 'NO_DELIVERY', 'ABUSE', 'FRAUD', 'OTHER')),
	CONSTRAINT "deal_reports_status_chk" CHECK ("deal_reports"."status" in ('OPEN', 'REVIEWED', 'CLOSED'))
);
--> statement-breakpoint
ALTER TABLE "external_deals" ADD COLUMN "deal_type" text DEFAULT 'PRODUCT' NOT NULL;--> statement-breakpoint
ALTER TABLE "external_deals" ADD COLUMN "initiated_by" text DEFAULT 'BUYER' NOT NULL;--> statement-breakpoint
ALTER TABLE "external_deals" ADD COLUMN "delivery_basis" text;--> statement-breakpoint
ALTER TABLE "external_deals" ADD COLUMN "handover_at" timestamp with time zone;--> statement-breakpoint
ALTER TABLE "external_deals" ADD COLUMN "handover_place" text;--> statement-breakpoint
ALTER TABLE "deal_reports" ADD CONSTRAINT "deal_reports_deal_id_external_deals_id_fk" FOREIGN KEY ("deal_id") REFERENCES "public"."external_deals"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "deal_reports" ADD CONSTRAINT "deal_reports_reporter_user_id_users_id_fk" FOREIGN KEY ("reporter_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "deal_reports" ADD CONSTRAINT "deal_reports_reviewed_by_users_id_fk" FOREIGN KEY ("reviewed_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "deal_reports_deal_idx" ON "deal_reports" USING btree ("deal_id");--> statement-breakpoint
CREATE INDEX "deal_reports_status_idx" ON "deal_reports" USING btree ("status");--> statement-breakpoint
ALTER TABLE "external_deals" ADD CONSTRAINT "external_deals_type_chk" CHECK ("external_deals"."deal_type" in ('PRODUCT', 'SERVICE', 'ADVANCE'));--> statement-breakpoint
ALTER TABLE "external_deals" ADD CONSTRAINT "external_deals_initiator_chk" CHECK ("external_deals"."initiated_by" in ('BUYER', 'SELLER'));