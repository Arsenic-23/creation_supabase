
-- 1. Create 'generations' bucket (public)
INSERT INTO storage.buckets (id, name, public)
VALUES ('generations', 'generations', true)
ON CONFLICT (id) DO UPDATE SET public = true;

-- 2. Drop existing policies to avoid conflicts
DROP POLICY IF EXISTS "authenticated_uploads" ON storage.objects;
DROP POLICY IF EXISTS "public_view" ON storage.objects;
DROP POLICY IF EXISTS "service_role_all" ON storage.objects;

-- 3. Create Policies

-- Allow authenticated users to upload to 'generations' bucket
CREATE POLICY "authenticated_uploads" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'generations');

-- Allow everyone (public) to view/select from 'generations'
CREATE POLICY "public_view" ON storage.objects
FOR SELECT TO public
USING (bucket_id = 'generations');

-- Allow Service Role full access to 'generations'
CREATE POLICY "service_role_all" ON storage.objects
FOR ALL TO service_role
USING (bucket_id = 'generations')
WITH CHECK (bucket_id = 'generations');
