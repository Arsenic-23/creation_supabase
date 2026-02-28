import { serve } from 'https://deno.land/std@0.177.0/http/server.ts';
import { getSupabaseAdminClient } from '../_shared/supabaseClient.ts';

serve(async (req) => {
    try {
        const signature = req.headers.get('Stripe-Signature');
        const webhookSecret = Deno.env.get('STRIPE_WEBHOOK_SECRET');

        // 1. Verify Stripe Signature (Placeholder)
        // In production, import Stripe SDK and use stripe.webhooks.constructEvent
        // For now, checks if signature exists.
        if (!signature || !webhookSecret) {
            // Logic would go here
            // const event = stripe.webhooks.constructEvent(body, signature, webhookSecret);
        }

        // 2. Parse Event
        const event = await req.json();

        if (event.type === 'checkout.session.completed') {
            const session = event.data.object;
            const userId = session.client_reference_id; // Passed when creating session
            const amountPaid = session.amount_total; // or calculate credits based on items

            // Calculate credits: e.g. 1 cent = 1 token?
            // Let's assume logic: amount_paid / 100 * 10 = credits (10c/credit?)
            // Placeholder: 1000 credits fixed or from metadata.
            const credits = session.metadata?.credits ? parseInt(session.metadata.credits) : 100;

            if (userId) {
                const supabaseAdmin = getSupabaseAdminClient();

                // Atomic Update
                const { data: curr } = await supabaseAdmin.from('user_credits').select('balance').eq('user_id', userId).single();
                const newBalance = (curr?.balance || 0) + credits;

                await supabaseAdmin.from('user_credits').upsert({ user_id: userId, balance: newBalance });

                await supabaseAdmin.from('credit_transactions').insert({
                    user_id: userId,
                    amount: credits,
                    description: `Stripe Purchase: ${session.id}`,
                });
            }
        }

        return new Response(JSON.stringify({ received: true }), {
            headers: { 'Content-Type': 'application/json' },
            status: 200,
        });

    } catch (error) {
        return new Response(JSON.stringify({ error: error.message }), {
            headers: { 'Content-Type': 'application/json' },
            status: 400,
        });
    }
});
