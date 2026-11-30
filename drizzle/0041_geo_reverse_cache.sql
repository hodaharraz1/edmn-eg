CREATE TABLE "geo_reverse_cache" (
	"id" serial PRIMARY KEY NOT NULL,
	"lat" numeric(8, 4) NOT NULL,
	"lng" numeric(9, 4) NOT NULL,
	"payload" jsonb NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE UNIQUE INDEX "geo_reverse_cache_coords_idx" ON "geo_reverse_cache" USING btree ("lat","lng");