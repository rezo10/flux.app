-- Add unique constraint to user_fcm_tokens for upsert compatibility
ALTER TABLE public.user_fcm_tokens 
DROP CONSTRAINT IF EXISTS user_fcm_tokens_user_id_fcm_token_key;

ALTER TABLE public.user_fcm_tokens 
ADD CONSTRAINT user_fcm_tokens_user_id_fcm_token_key UNIQUE (user_id, fcm_token);
