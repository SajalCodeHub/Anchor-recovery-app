BEGIN TRANSACTION READ ONLY;

SET LOCAL statement_timeout = '120s';
SET LOCAL ROLE authenticated;

SELECT set_config(
    'request.jwt.claim.sub',
    '11111111-1111-4111-8111-111111111111',
    true
);

SELECT set_config(
    'request.jwt.claims',
    '{"sub":"11111111-1111-4111-8111-111111111111","role":"authenticated"}',
    true
);


EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM public.role3_recovery_trends(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '2026-09-01', '2026-11-30', 'daily', true
);


EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM public.role3_recovery_trends(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '2026-09-01', '2026-11-30', 'weekly', true
);


EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM public.role3_recovery_trends(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '2026-09-01', '2026-11-30', 'monthly', true
);


EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM public.role3_recovery_trends(
    'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    '2026-01-01', '2028-01-01', 'daily', true
);

RESET ROLE;

COMMIT;
