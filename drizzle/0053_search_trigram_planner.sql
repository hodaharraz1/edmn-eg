-- Catalog search at production size (stage 6 load test, perf/README.md §4).
-- The typo-tolerant arm of the search filter is now `q <% search_text AND word_similarity(q, search_text) > 0.45`, which
-- the trigram GIN index (products_search_trgm) can serve; the application sets pg_trgm.word_similarity_threshold to
-- the same 0.45 for each search transaction, so the result set is unchanged. Here the trigram functions get their real
-- cost (about 30 µs a call on a catalog text, ≈ 1000 planner units): with the default cost of 1 the planner scans every
-- product instead of using the index. Measured on 20,000 live products: a rare term 713 ms → 13 ms, a common one
-- (3,812 matches) 213 ms → 41 ms, identical rows.
-- No table, column or data is touched. Where the migrating role does not own the extension, the tuning is skipped
-- with a notice: search stays correct, only slower.
DO $$
BEGIN
  ALTER FUNCTION word_similarity(text, text) COST 1000;
  ALTER FUNCTION word_similarity_op(text, text) COST 1000;
EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'search trigram tuning skipped: %', SQLERRM;
END $$;
