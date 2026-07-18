-- Fix chat_messages RLS to use application user identity (app_user_id)
--
-- This project stores the app user UUID in JWT `user_metadata.app_user_id`
-- and uses that UUID across app tables (e.g. chats.user_id/contact_id,
-- chat_messages.sender_id). Using `auth.uid()` (Supabase Auth user id) will
-- break SELECT/INSERT under RLS and cause "new row violates row-level security"
-- errors.

-- Ensure the helper function exists
CREATE OR REPLACE FUNCTION public.current_app_user_id()
RETURNS uuid
LANGUAGE sql
STABLE
AS $function$
  SELECT NULLIF(
    COALESCE(
      auth.jwt() -> 'user_metadata' ->> 'app_user_id',
      auth.jwt() ->> 'app_user_id'
    ),
    ''
  )::uuid;
$function$;

-- Drop policies that might be using auth.uid() / wrong logic
DROP POLICY IF EXISTS "Users can view their messages" ON public.chat_messages;
DROP POLICY IF EXISTS "Users can view their non-deleted messages" ON public.chat_messages;
DROP POLICY IF EXISTS "Chat messages: sender can insert" ON public.chat_messages;
DROP POLICY IF EXISTS "Users can soft delete messages" ON public.chat_messages;
DROP POLICY IF EXISTS "Sender can delete for everyone" ON public.chat_messages;

-- SELECT: participants can read messages unless they deleted it for themselves
CREATE POLICY "Users can view their non-deleted messages"
ON public.chat_messages
FOR SELECT
USING (
  public.current_app_user_id() IS NOT NULL
  AND EXISTS (
    SELECT 1
    FROM public.chats
    WHERE chats.id = chat_messages.chat_id
      AND (
        chats.user_id = public.current_app_user_id()
        OR chats.contact_id = public.current_app_user_id()
      )
  )
  AND NOT (
    public.current_app_user_id() = ANY(COALESCE(chat_messages.deleted_by, ARRAY[]::uuid[]))
  )
);

-- INSERT: authenticated sender can insert into their chat
CREATE POLICY "Chat messages: sender can insert"
ON public.chat_messages
FOR INSERT
WITH CHECK (
  public.current_app_user_id() IS NOT NULL
  AND public.current_app_user_id() = chat_messages.sender_id
  AND EXISTS (
    SELECT 1
    FROM public.chats
    WHERE chats.id = chat_messages.chat_id
      AND (
        chats.user_id = public.current_app_user_id()
        OR chats.contact_id = public.current_app_user_id()
      )
  )
);

-- UPDATE: participants can update (soft delete arrays / read status)
CREATE POLICY "Users can soft delete messages"
ON public.chat_messages
FOR UPDATE
USING (
  public.current_app_user_id() IS NOT NULL
  AND EXISTS (
    SELECT 1
    FROM public.chats
    WHERE chats.id = chat_messages.chat_id
      AND (
        chats.user_id = public.current_app_user_id()
        OR chats.contact_id = public.current_app_user_id()
      )
  )
)
WITH CHECK (true);

-- DELETE: sender can delete for everyone within 5 minutes (direct deletes)
CREATE POLICY "Sender can delete for everyone"
ON public.chat_messages
FOR DELETE
USING (
  public.current_app_user_id() IS NOT NULL
  AND chat_messages.sender_id = public.current_app_user_id()
  AND (NOW() - chat_messages.created_at) < INTERVAL '5 minutes'
);

-- Keep the old broad read policy dropped (if it exists)
DROP POLICY IF EXISTS "Chat messages: participants can read" ON public.chat_messages;

