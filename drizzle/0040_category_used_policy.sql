ALTER TABLE "categories" ADD COLUMN "used_policy" text DEFAULT 'ALLOWED' NOT NULL;--> statement-breakpoint
ALTER TABLE "listing_policy_rules" ADD COLUMN "scope" text DEFAULT 'ALL' NOT NULL;