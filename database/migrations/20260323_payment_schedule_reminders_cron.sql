-- pg_cron + pg_net: daily POST to payment-schedule-reminders Edge Function.
-- Bearer token is stored in _edge_cron_auth (RLS on, no policies = only service_role / owner bypass).
-- Edge Function validates token against this row.

CREATE EXTENSION IF NOT EXISTS pg_net;

CREATE TABLE IF NOT EXISTS public._edge_cron_auth (
  id int PRIMARY KEY CHECK (id = 1),
  secret text NOT NULL
);

INSERT INTO public._edge_cron_auth (id, secret)
VALUES (1, encode(gen_random_bytes(32), 'hex'))
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public._edge_cron_auth ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public._edge_cron_auth FROM PUBLIC;
GRANT ALL ON public._edge_cron_auth TO service_role;

COMMENT ON TABLE public._edge_cron_auth IS
  'Internal bearer for pg_cron -> Edge Function payment-schedule-reminders. Not for client use.';

CREATE OR REPLACE FUNCTION public.invoke_payment_schedule_reminders()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  bearer text;
BEGIN
  SELECT secret INTO bearer FROM public._edge_cron_auth WHERE id = 1;
  IF bearer IS NULL THEN
    RAISE EXCEPTION 'payment_schedule_reminders: cron secret missing';
  END IF;
  PERFORM net.http_post(
    url := 'https://rairtqaqksadmhlvcmvd.supabase.co/functions/v1/payment-schedule-reminders',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || bearer
    ),
    body := '{}'::jsonb
  );
END;
$$;

REVOKE ALL ON FUNCTION public.invoke_payment_schedule_reminders() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.invoke_payment_schedule_reminders() TO postgres;

DO $$
BEGIN
  PERFORM cron.unschedule('payment_schedule_reminders_daily');
EXCEPTION
  WHEN OTHERS THEN
    NULL;
END;
$$;

SELECT cron.schedule(
  'payment_schedule_reminders_daily',
  '0 9 * * *',
  $cron$SELECT public.invoke_payment_schedule_reminders();$cron$
);
