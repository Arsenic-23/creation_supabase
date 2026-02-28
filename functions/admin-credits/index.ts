import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { getSupabaseClient, getSupabaseAdminClient } from '../_shared/supabaseClient.ts';
import { corsHeaders } from '../_shared/cors.ts';

serve(async (req) => {
    if (req.method === 'OPTIONS') {
        return new Response('ok', { headers: corsHeaders });
    }

    try {
        const supabase = getSupabaseClient(req);
        const supabaseAdmin = getSupabaseAdminClient();

        // 1. Validate Admin
        // Check if user has 'admin' role in profiles or metadata.
        const { data: { user }, error: authError } = await supabase.auth.getUser();
        if (authError || !user) {
            throw new Error('Unauthorized');
        }

        // Check profiles table for role
        const { data: profile, error: profileError } = await supabaseAdmin
            .from('profiles')
            .select('role')
            .eq('id', user.id)
            .single();

        // Assume role 'admin'
        if (profileError || profile?.role !== 'admin') {
            throw new Error('Forbidden: Admins only');
        }

        // 2. Parse Body
        const { target_user_id, amount, description } = await req.json();
        if (!target_user_id || !amount) throw new Error('Missing parameters');

        // 3. Update Credits
        // amount can be positive (add) or negative (subtract)
        const { data: currentCredit } = await supabaseAdmin
            .from('user_credits')
            .select('balance')
            .eq('user_id', target_user_id)
            .single();

        const currentBalance = currentCredit?.balance || 0;
        const newBalance = currentBalance + amount;

        const { error: updateError } = await supabaseAdmin
            .from('user_credits')
            .upsert({ user_id: target_user_id, balance: newBalance }); // upsert to handle new users

        if (updateError) throw updateError;

        // 4. Log Transaction
        await supabaseAdmin.from('credit_transactions').insert({
            user_id: target_user_id,
            amount: amount,
            description: description || 'Admin adjustment',
        });

        return new Response(JSON.stringify({ success: true, new_balance: newBalance }), {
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
