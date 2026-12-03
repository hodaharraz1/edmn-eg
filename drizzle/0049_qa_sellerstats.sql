CREATE TABLE "product_answers" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"question_id" uuid NOT NULL,
	"answerer_user_id" uuid NOT NULL,
	"answerer_type" text NOT NULL,
	"answer_text" text NOT NULL,
	"status" text DEFAULT 'PENDING' NOT NULL,
	"hold_reason" text,
	"helpful_count" integer DEFAULT 0 NOT NULL,
	"moderated_by" uuid,
	"moderated_at" timestamp with time zone,
	"moderation_note" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "product_answers_type_chk" CHECK ("product_answers"."answerer_type" in ('SELLER', 'VERIFIED_BUYER')),
	CONSTRAINT "product_answers_status_chk" CHECK ("product_answers"."status" in ('PENDING', 'PUBLISHED', 'REJECTED', 'HIDDEN')),
	CONSTRAINT "product_answers_hold_chk" CHECK ("product_answers"."hold_reason" in ('CONTACT_INFO', 'PROFANITY')),
	CONSTRAINT "product_answers_text_chk" CHECK (char_length("product_answers"."answer_text") between 2 and 500),
	CONSTRAINT "product_answers_helpful_chk" CHECK ("product_answers"."helpful_count" >= 0)
);
--> statement-breakpoint
CREATE TABLE "product_questions" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"product_id" uuid NOT NULL,
	"asker_user_id" uuid NOT NULL,
	"question_text" text NOT NULL,
	"status" text DEFAULT 'PENDING' NOT NULL,
	"hold_reason" text,
	"helpful_count" integer DEFAULT 0 NOT NULL,
	"first_answered_at" timestamp with time zone,
	"moderated_by" uuid,
	"moderated_at" timestamp with time zone,
	"moderation_note" text,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "product_questions_status_chk" CHECK ("product_questions"."status" in ('PENDING', 'PUBLISHED', 'REJECTED', 'HIDDEN')),
	CONSTRAINT "product_questions_hold_chk" CHECK ("product_questions"."hold_reason" in ('CONTACT_INFO', 'PROFANITY')),
	CONSTRAINT "product_questions_text_chk" CHECK (char_length("product_questions"."question_text") between 10 and 300),
	CONSTRAINT "product_questions_helpful_chk" CHECK ("product_questions"."helpful_count" >= 0)
);
--> statement-breakpoint
CREATE TABLE "product_view_daily" (
	"product_id" uuid NOT NULL,
	"day" date NOT NULL,
	"views" bigint DEFAULT 0 NOT NULL,
	CONSTRAINT "product_view_daily_product_id_day_pk" PRIMARY KEY("product_id","day"),
	CONSTRAINT "product_view_daily_views_chk" CHECK ("product_view_daily"."views" >= 0)
);
--> statement-breakpoint
CREATE TABLE "qa_helpful_votes" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"voter_user_id" uuid NOT NULL,
	"question_id" uuid,
	"answer_id" uuid,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "qa_helpful_one_target_chk" CHECK (("qa_helpful_votes"."question_id" is not null) <> ("qa_helpful_votes"."answer_id" is not null))
);
--> statement-breakpoint
ALTER TABLE "content_reports" DROP CONSTRAINT "content_reports_target_chk";--> statement-breakpoint
ALTER TABLE "content_reports" DROP CONSTRAINT "content_reports_binding_chk";--> statement-breakpoint
ALTER TABLE "content_reports" ADD COLUMN "question_id" uuid;--> statement-breakpoint
ALTER TABLE "content_reports" ADD COLUMN "answer_id" uuid;--> statement-breakpoint
ALTER TABLE "product_answers" ADD CONSTRAINT "product_answers_question_id_product_questions_id_fk" FOREIGN KEY ("question_id") REFERENCES "public"."product_questions"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "product_answers" ADD CONSTRAINT "product_answers_answerer_user_id_users_id_fk" FOREIGN KEY ("answerer_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "product_answers" ADD CONSTRAINT "product_answers_moderated_by_users_id_fk" FOREIGN KEY ("moderated_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "product_questions" ADD CONSTRAINT "product_questions_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "product_questions" ADD CONSTRAINT "product_questions_asker_user_id_users_id_fk" FOREIGN KEY ("asker_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "product_questions" ADD CONSTRAINT "product_questions_moderated_by_users_id_fk" FOREIGN KEY ("moderated_by") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "product_view_daily" ADD CONSTRAINT "product_view_daily_product_id_products_id_fk" FOREIGN KEY ("product_id") REFERENCES "public"."products"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "qa_helpful_votes" ADD CONSTRAINT "qa_helpful_votes_voter_user_id_users_id_fk" FOREIGN KEY ("voter_user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "qa_helpful_votes" ADD CONSTRAINT "qa_helpful_votes_question_id_product_questions_id_fk" FOREIGN KEY ("question_id") REFERENCES "public"."product_questions"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "qa_helpful_votes" ADD CONSTRAINT "qa_helpful_votes_answer_id_product_answers_id_fk" FOREIGN KEY ("answer_id") REFERENCES "public"."product_answers"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE INDEX "product_answers_question_idx" ON "product_answers" USING btree ("question_id","status","created_at");--> statement-breakpoint
CREATE INDEX "product_answers_answerer_idx" ON "product_answers" USING btree ("answerer_user_id","created_at");--> statement-breakpoint
CREATE INDEX "product_answers_status_idx" ON "product_answers" USING btree ("status","created_at");--> statement-breakpoint
CREATE INDEX "product_questions_product_idx" ON "product_questions" USING btree ("product_id","status","created_at");--> statement-breakpoint
CREATE INDEX "product_questions_asker_idx" ON "product_questions" USING btree ("asker_user_id","created_at");--> statement-breakpoint
CREATE INDEX "product_questions_status_idx" ON "product_questions" USING btree ("status","created_at");--> statement-breakpoint
CREATE UNIQUE INDEX "qa_helpful_question_uq" ON "qa_helpful_votes" USING btree ("voter_user_id","question_id") WHERE "qa_helpful_votes"."question_id" is not null;--> statement-breakpoint
CREATE UNIQUE INDEX "qa_helpful_answer_uq" ON "qa_helpful_votes" USING btree ("voter_user_id","answer_id") WHERE "qa_helpful_votes"."answer_id" is not null;--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_question_id_product_questions_id_fk" FOREIGN KEY ("question_id") REFERENCES "public"."product_questions"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_answer_id_product_answers_id_fk" FOREIGN KEY ("answer_id") REFERENCES "public"."product_answers"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "content_reports_open_question_uq" ON "content_reports" USING btree ("reporter_user_id","question_id") WHERE "content_reports"."target_type" = 'QUESTION' and "content_reports"."status" in ('NEW','UNDER_REVIEW');--> statement-breakpoint
CREATE UNIQUE INDEX "content_reports_open_answer_uq" ON "content_reports" USING btree ("reporter_user_id","answer_id") WHERE "content_reports"."target_type" = 'ANSWER' and "content_reports"."status" in ('NEW','UNDER_REVIEW');--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_target_chk" CHECK ("content_reports"."target_type" in ('PRODUCT', 'SELLER', 'USER', 'QUESTION', 'ANSWER')) NOT VALID;--> statement-breakpoint
ALTER TABLE "content_reports" VALIDATE CONSTRAINT "content_reports_target_chk";--> statement-breakpoint
ALTER TABLE "content_reports" ADD CONSTRAINT "content_reports_binding_chk" CHECK (("content_reports"."target_type" = 'PRODUCT' and "content_reports"."product_id" is not null and "content_reports"."target_user_id" is null and "content_reports"."question_id" is null and "content_reports"."answer_id" is null)
       or ("content_reports"."target_type" = 'SELLER' and "content_reports"."seller_id" is not null and "content_reports"."product_id" is null and "content_reports"."target_user_id" is null and "content_reports"."question_id" is null and "content_reports"."answer_id" is null)
       or ("content_reports"."target_type" = 'USER' and "content_reports"."target_user_id" is not null and "content_reports"."product_id" is null and "content_reports"."seller_id" is null and "content_reports"."question_id" is null and "content_reports"."answer_id" is null)
       or ("content_reports"."target_type" = 'QUESTION' and "content_reports"."question_id" is not null and "content_reports"."product_id" is null and "content_reports"."seller_id" is null and "content_reports"."target_user_id" is null and "content_reports"."answer_id" is null)
       or ("content_reports"."target_type" = 'ANSWER' and "content_reports"."answer_id" is not null and "content_reports"."product_id" is null and "content_reports"."seller_id" is null and "content_reports"."target_user_id" is null and "content_reports"."question_id" is null)) NOT VALID;--> statement-breakpoint
ALTER TABLE "content_reports" VALIDATE CONSTRAINT "content_reports_binding_chk";