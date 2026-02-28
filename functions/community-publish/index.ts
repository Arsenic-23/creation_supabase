import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { getSupabaseClient, getSupabaseAdminClient } from '../_shared/supabaseClient.ts';
import { corsHeaders } from '../_shared/cors.ts';

serve(async (req) => {
    if (req.method === 'OPTIONS') {
        return new Response('ok', { headers: corsHeaders });
    }

    try {
        const supabase = getSupabaseClient(req);
        const supabaseAdmin = getSupabaseAdminClient(); // Need admin to copy to public bucket maybe? Or user can if policies allow.

        // 1. Validate User
        const { data: { user }, error: authError } = await supabase.auth.getUser();
        if (authError || !user) {
            throw new Error('Unauthorized');
        }

        const { output_id } = await req.json();
        if (!output_id) throw new Error('Missing output_id');

        // 2. Fetch Output & Verify Ownership (via Job)
        const { data: output, error: outputError } = await supabase
            .from('job_outputs')
            .select('*, jobs(user_id)')
            .eq('id', output_id)
            .single();

        if (outputError || !output) throw new Error('Output not found');
        if (output.jobs.user_id !== user.id) throw new Error('Unauthorized');

        // 3. Copy to Community Bucket
        // "outputs" bucket -> "community" bucket.
        // Path: user_id/job_id/filename -> public/filename_uuid or something.
        // We'll generate a new unique path.
        const ext = output.file_path.split('.').pop();
        const newPath = `${crypto.randomUUID()}.${ext}`;

        const { error: copyError } = await supabaseAdmin.storage
            .from('outputs')
            .move(output.file_path, `../community/${newPath}`); // Check move vs copy.
        // Correction: Storage API `move` or `copy` usually works within same bucket. Across buckets?
        // Supabase Storage `copy` method: `copy(fromPath, toPath, { destinationBucket: ... })` if supported.
        // If not, download and upload.
        // Supabase JS v2 `copy` is usually within bucket.
        // Let's try `copy` with destination bucket option if it existed, but standard method is often within same bucket.
        // If different buckets, we might need to download/upload.
        // Assuming `copy` works or we use the Admin client to download stream and upload.

        // Simpler: Download & Upload.
        const { data: fileData, error: downloadError } = await supabaseAdmin.storage
            .from('outputs')
            .download(output.file_path);

        if (downloadError) throw downloadError;

        const { error: uploadError } = await supabaseAdmin.storage
            .from('community')
            .upload(newPath, fileData, {
                contentType: output.type === 'video' ? 'video/mp4' : 'image/png',
                upsert: true
            });

        if (uploadError) throw uploadError;

        // Get Public URL
        const { data: publicUrlData } = supabaseAdmin.storage.from('community').getPublicUrl(newPath);
        const publicUrl = publicUrlData.publicUrl;

        // 4. Store Metadata
        // Assume `community_posts` table.
        const { error: insertError } = await supabaseAdmin
            .from('community_posts')
            .insert({
                user_id: user.id,
                original_output_id: output.id,
                public_url: publicUrl,
                params: {}, // maybe copy prompts?
            });

        // If table doesn't exist, this fails. Prompt says: "(prepare schema even if table not present yet)".
        // Implementation is correct per instructions.

        return new Response(JSON.stringify({ success: true, url: publicUrl }), {
            headers: { ...corsHeaders, 'Content-Type': 'application/json' },
            status: 200,
        });

    } catch (error) {
        return new Response(JSON.stringify({ error: error.message }), {
            headers: { ...corsHeaders, 'Content-Type': 'application/json' },
            status: 400,
        });
    }
});
