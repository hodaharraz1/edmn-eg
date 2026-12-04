CREATE TABLE "classified_favorites" (
	"user_id" uuid NOT NULL,
	"listing_id" uuid NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "classified_favorites_user_id_listing_id_pk" PRIMARY KEY("user_id","listing_id")
);
--> statement-breakpoint
CREATE TABLE "classified_listing_images" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"listing_id" uuid NOT NULL,
	"file_id" uuid NOT NULL,
	"sort_order" integer DEFAULT 0 NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "classified_listings" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"section" text NOT NULL,
	"category_slug" text NOT NULL,
	"advertiser_user_id" uuid NOT NULL,
	"title" text NOT NULL,
	"description" text NOT NULL,
	"price_piasters" bigint NOT NULL,
	"negotiable" boolean DEFAULT false NOT NULL,
	"specs" jsonb NOT NULL,
	"governorate_id" integer NOT NULL,
	"area" text NOT NULL,
	"location_enc" text,
	"status" text DEFAULT 'DRAFT' NOT NULL,
	"rejection_reason" text,
	"published_at" timestamp with time zone,
	"expires_at" timestamp with time zone,
	"renewed_count" integer DEFAULT 0 NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "classified_listings_section_chk" CHECK ("classified_listings"."section" in ('vehicles', 'real-estate')),
	CONSTRAINT "classified_listings_category_chk" CHECK ("classified_listings"."category_slug" in ('cars-for-sale', 'cars-for-rent', 'motorcycles-vehicles', 'commercial-vehicles', 'vehicles-other', 'apartments-sale', 'apartments-rent', 'villas', 'commercial-property', 'land', 'vacation-homes', 'real-estate-other')),
	CONSTRAINT "classified_listings_status_chk" CHECK ("classified_listings"."status" in ('DRAFT', 'PENDING', 'ACTIVE', 'SOLD', 'RENTED', 'EXPIRED', 'REJECTED', 'REMOVED')),
	CONSTRAINT "classified_listings_title_chk" CHECK (char_length("classified_listings"."title") between 3 and 120),
	CONSTRAINT "classified_listings_desc_chk" CHECK (char_length("classified_listings"."description") between 30 and 2000),
	CONSTRAINT "classified_listings_price_chk" CHECK ("classified_listings"."price_piasters" >= 0),
	CONSTRAINT "classified_listings_area_chk" CHECK (char_length("classified_listings"."area") between 2 and 100)
);
--> statement-breakpoint
CREATE TABLE "classified_phone_reveals" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"listing_id" uuid NOT NULL,
	"requester_user_id" uuid NOT NULL,
	"status" text DEFAULT 'PENDING' NOT NULL,
	"decided_at" timestamp with time zone,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "classified_phone_reveals_status_chk" CHECK ("classified_phone_reveals"."status" in ('PENDING', 'APPROVED', 'DECLINED'))
);
--> statement-breakpoint
ALTER TABLE "conversations" DROP CONSTRAINT "conversations_context_chk";--> statement-breakpoint
ALTER TABLE "conversations" DROP CONSTRAINT "conversations_binding_chk";--> statement-breakpoint
ALTER TABLE "content_reports" DROP CONSTRAINT "content_reports_target_chk";--> statement-breakpoint
ALTER TABLE "content_reports" DROP CONSTRAINT "content_reports_binding_chk";--> statement-breakpoint
ALTER TABLE "conversations" ADD COLUMN "listing_id" uuid;--> statement-breakpoint
ALTER TABLE "content_reports" ADD COLUMN "listing_id" uuid;--> statement-breakpoint
ALTER TABLE "classified_favorites" ADD CONSTRAINT "classified_favorites_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "classified_favorites" ADD CONSTRAINT "classified_favorites_listing_id_classified_listings_id_fk" FOREIGN KEY ("listing_id") REFERENCES "public"."classified_listings"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "classified_listing_images" ADD CONSTRAINT "classified_listing_images_listing_id_classified_listings_id_fk" FOREIGN KEY ("listing_id") REFERENCES "public"."classified_listings"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "classified_listing_images" ADD CONSTRAINT "classified_listing_images_file_id_files_id_fk" FOREIGN KEY ("file_id") REFERENCES "public"."files"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "classified_listings" ADD CONSTRAINT "classified_listings_advertiser_user_id_users_id_fk" FOREIGN KEY ("advertiser_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "classified_listings" ADD CONSTRAINT "classified_listings_governorate_id_governorates_id_fk" FOREIGN KEY ("governorate_id") REFERENCES "public"."governorates"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "classified_phone_reveals" ADD CONSTRAINT "classified_phone_reveals_listing_id_classified_listings_id_fk" FOREIGN KEY ("listing_id") REFERENCES "public"."classified_listings"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "classified_phone_reveals" ADD CONSTRAINT "classified_phone_reveals_requester_user_id_users_id_fk" FOREIGN KEY ("requester_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "classified_listing_images_listing_idx" ON "classified_listing_images" USING btree ("listing_id","sort_order");--> statement-breakpoint
CREATE INDEX "classified_listings_browse_idx" ON "classified_listings" USING btree ("section","category_slug","status","published_at");--> statement-breakpoint
CREATE INDEX "classified_listings_expiry_idx" ON "classified_listings" USING btree ("status","expires_at");--> statement-breakpoint
CREATE INDEX "classified_listings_advertiser_idx" ON "classified_listings" USING btree ("advertiser_user_id","status");--> statement-breakpoint
CREATE INDEX "classified_listings_geo_idx" ON "classified_listings" USING btree ("governorate_id","status");--> statement-breakpoint
CREATE INDEX "classified_phone_reveals_listing_idx" ON "classified_phone_reveals" USING btree ("listing_id","status");--> statement-breakpoint
CREATE INDEX "classified_phone_reveals_requester_idx" ON "classified_phone_reveals" USING btree ("requester_user_id","status");--> statement-breakpoint
CREATE UNIQUE INDEX "classified_phone_reveals_open_uq" ON "classified_phone_reveals" USING btree ("listing_id","requester_user_id") WHERE "classified_phone_reveals"."status" = 'PENDING';--> statement-breakpoint
ALTER TABLE "conversations" ADD CONSTRAINT "conversations_listing_id_classified_listings_id_fk" FOREIGN KEY ("listing_id") REFERENCES "public"."classified_listings"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_listing_id_classified_listings_id_fk" FOREIGN KEY ("listing_id") REFERENCES "public"."classified_listings"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "conversations_listing_uq" ON "conversations" USING btree ("listing_id","buyer_user_id") WHERE "conversations"."listing_id" is not null;--> statement-breakpoint
CREATE INDEX "conversations_listing_idx" ON "conversations" USING btree ("listing_id","last_message_at");--> statement-breakpoint
CREATE UNIQUE INDEX "content_reports_open_listing_uq" ON "content_reports" USING btree ("reporter_user_id","listing_id") WHERE "content_reports"."target_type" = 'LISTING' and "content_reports"."status" in ('NEW','UNDER_REVIEW');--> statement-breakpoint
ALTER TABLE "conversations" ADD CONSTRAINT "conversations_context_chk" CHECK ("conversations"."context" in ('SELLER_ORDER', 'DEAL', 'LISTING')) NOT VALID;--> statement-breakpoint
ALTER TABLE "conversations" VALIDATE CONSTRAINT "conversations_context_chk";--> statement-breakpoint
ALTER TABLE "conversations" ADD CONSTRAINT "conversations_binding_chk" CHECK (("conversations"."context" = 'SELLER_ORDER' and "conversations"."seller_order_id" is not null and "conversations"."order_id" is not null and "conversations"."seller_id" is not null and "conversations"."deal_id" is null and "conversations"."seller_user_id" is null and "conversations"."listing_id" is null)
       or ("conversations"."context" = 'DEAL' and "conversations"."deal_id" is not null and "conversations"."seller_user_id" is not null and "conversations"."seller_order_id" is null and "conversations"."order_id" is null and "conversations"."seller_id" is null and "conversations"."listing_id" is null)
       or ("conversations"."context" = 'LISTING' and "conversations"."listing_id" is not null and "conversations"."seller_user_id" is not null and "conversations"."seller_order_id" is null and "conversations"."order_id" is null and "conversations"."seller_id" is null and "conversations"."deal_id" is null)) NOT VALID;--> statement-breakpoint
ALTER TABLE "conversations" VALIDATE CONSTRAINT "conversations_binding_chk";--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_target_chk" CHECK ("content_reports"."target_type" in ('PRODUCT', 'SELLER', 'USER', 'QUESTION', 'ANSWER', 'LISTING')) NOT VALID;--> statement-breakpoint
ALTER TABLE "content_reports" VALIDATE CONSTRAINT "content_reports_target_chk";--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_binding_chk" CHECK (("content_reports"."target_type" = 'PRODUCT' and "content_reports"."product_id" is not null and "content_reports"."target_user_id" is null and "content_reports"."question_id" is null and "content_reports"."answer_id" is null and "content_reports"."listing_id" is null)
       or ("content_reports"."target_type" = 'SELLER' and "content_reports"."seller_id" is not null and "content_reports"."product_id" is null and "content_reports"."target_user_id" is null and "content_reports"."question_id" is null and "content_reports"."answer_id" is null and "content_reports"."listing_id" is null)
       or ("content_reports"."target_type" = 'USER' and "content_reports"."target_user_id" is not null and "content_reports"."product_id" is null and "content_reports"."seller_id" is null and "content_reports"."question_id" is null and "content_reports"."answer_id" is null and "content_reports"."listing_id" is null)
       or ("content_reports"."target_type" = 'QUESTION' and "content_reports"."question_id" is not null and "content_reports"."product_id" is null and "content_reports"."seller_id" is null and "content_reports"."target_user_id" is null and "content_reports"."answer_id" is null and "content_reports"."listing_id" is null)
       or ("content_reports"."target_type" = 'ANSWER' and "content_reports"."answer_id" is not null and "content_reports"."product_id" is null and "content_reports"."seller_id" is null and "content_reports"."target_user_id" is null and "content_reports"."question_id" is null and "content_reports"."listing_id" is null)
       or ("content_reports"."target_type" = 'LISTING' and "content_reports"."listing_id" is not null and "content_reports"."product_id" is null and "content_reports"."seller_id" is null and "content_reports"."target_user_id" is null and "content_reports"."question_id" is null and "content_reports"."answer_id" is null)) NOT VALID;--> statement-breakpoint
ALTER TABLE "content_reports" VALIDATE CONSTRAINT "content_reports_binding_chk";