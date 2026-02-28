
import { requireUser } from '../_shared/auth.ts';
import { getSupabaseAdminClient } from '../_shared/supabaseClient.ts';
import { corsHeaders } from '../_shared/cors.ts';

declare const Deno: any;

Deno.serve(async (req: any) => {
    if (req.method === 'OPTIONS') {
        return new Response('ok', { headers: corsHeaders });
    }

    try {
        // 1. Validate User
        const user = await requireUser(req);
        const userId = user.userId;

        const url = new URL(req.url);
        const jobId = url.searchParams.get('id');

        if (!jobId) {
             return new Response(JSON.stringify({ error: 'Missing job_id' }), {
                status: 400,
                headers: { ...corsHeaders, 'Content-Type': 'application/json' }
            });
        }

        // 2. Fetch Job & Outputs (Using Admin Client but enforcing user_id check)
        const supabaseAdmin = getSupabaseAdminClient();
        
        const { data: job, error: jobError } = await supabaseAdmin
            .from('jobs')
            .select('*, job_outputs(*)')
            .eq('id', jobId)
            .eq('user_id', userId) // Enforce ownership!
            .single();

        if (jobError || !job) {
             return new Response(JSON.stringify({ error: 'Job not found' }), {
                status: 404,
                headers: { ...corsHeaders, 'Content-Type': 'application/json' }
            });
        }

        return new Response(JSON.stringify(job), {
            headers: { ...corsHeaders, 'Content-Type': 'application/json' },
            status: 200,
        });

    } catch (error: any) {
        return new Response(JSON.stringify({ error: error.message }), {
            headers: { ...corsHeaders, 'Content-Type': 'application/json' },
            status: 500,
        });
    }
});
