-- Allow the same kode_koper (sequence number) across different kloters,
-- while still preventing duplicate kode_koper within the same kloter.
ALTER TABLE public.koper
DROP CONSTRAINT IF EXISTS koper_kode_koper_key;

CREATE UNIQUE INDEX IF NOT EXISTS koper_kode_koper_kloter_key
ON public.koper (kode_koper, COALESCE(kloter, ''));
