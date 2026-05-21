-- ─────────────────────────────────────────────────────────────────────────────
-- 009_storage_rls.sql
-- Supabase Storage bucket definitions and RLS policies for resume files
-- ─────────────────────────────────────────────────────────────────────────────
-- Note: This migration configures storage RLS via the storage schema.
-- Run with service role in the Supabase dashboard or via supabase CLI.
-- ─────────────────────────────────────────────────────────────────────────────

-- ── BUCKET: resumes ───────────────────────────────────────────────────────────

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'resumes',
  'resumes',
  FALSE,   -- private bucket; access via signed URLs
  5242880, -- 5MB
  ARRAY[
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/msword'
  ]
)
ON CONFLICT (id) DO UPDATE
  SET file_size_limit    = EXCLUDED.file_size_limit,
      allowed_mime_types = EXCLUDED.allowed_mime_types;

-- ── STORAGE RLS: resumes bucket ───────────────────────────────────────────────

-- Users can upload to their own subfolder: resumes/{user_id}/...
CREATE POLICY "storage_resume_insert_own"
  ON storage.objects FOR INSERT
  WITH CHECK (
    bucket_id = 'resumes'
    AND (storage.foldername(name))[1] IN (
      SELECT id::TEXT FROM users WHERE auth_id = auth.uid()
    )
  );

-- Users can read their own resume files
CREATE POLICY "storage_resume_select_own"
  ON storage.objects FOR SELECT
  USING (
    bucket_id = 'resumes'
    AND (storage.foldername(name))[1] IN (
      SELECT id::TEXT FROM users WHERE auth_id = auth.uid()
    )
  );

-- Users can delete their own resume files
CREATE POLICY "storage_resume_delete_own"
  ON storage.objects FOR DELETE
  USING (
    bucket_id = 'resumes'
    AND (storage.foldername(name))[1] IN (
      SELECT id::TEXT FROM users WHERE auth_id = auth.uid()
    )
  );

-- Service role (worker) can read any file for processing
-- (Service role bypasses RLS — no policy needed)

-- ── BUCKET: avatars (public) ──────────────────────────────────────────────────

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'avatars',
  'avatars',
  TRUE,    -- public bucket; URLs are publicly accessible
  2097152, -- 2MB
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
)
ON CONFLICT (id) DO UPDATE
  SET file_size_limit    = EXCLUDED.file_size_limit,
      allowed_mime_types = EXCLUDED.allowed_mime_types;

CREATE POLICY "storage_avatar_insert_own"
  ON storage.objects FOR INSERT
  WITH CHECK (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] IN (
      SELECT id::TEXT FROM users WHERE auth_id = auth.uid()
    )
  );

CREATE POLICY "storage_avatar_select_public"
  ON storage.objects FOR SELECT
  USING (bucket_id = 'avatars');

CREATE POLICY "storage_avatar_delete_own"
  ON storage.objects FOR DELETE
  USING (
    bucket_id = 'avatars'
    AND (storage.foldername(name))[1] IN (
      SELECT id::TEXT FROM users WHERE auth_id = auth.uid()
    )
  );
