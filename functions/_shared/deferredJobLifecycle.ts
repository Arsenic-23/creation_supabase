
import { requireUser } from './auth.ts';
import { getSupabaseAdminClient } from './supabaseClient.ts';
import { corsHeaders } from './cors.ts';

export async function executeDeferredJob(
  req: Request,
  providerId: string,
  calculateCost: (inputs: any) => number,
  executeProvider: (jobId: string, userId: string, inputs: any) => Promise<any[]>, // Returns outputs array
  getDescription: (inputs: any) => string
) {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const supabaseAdmin = getSupabaseAdminClient();

    // 1. Authentication (BYPASSED FOR DEV)
    let userId: string;
    try {
        console.log('Auth header (Present but ignored):', req.headers.get('Authorization'));
        // const user = await requireUser(req);
        // userId = user.userId;
        userId = "00000000-0000-0000-0000-000000000000"; // Mock User ID
    } catch (e: any) {
        console.error("Auth Error (Ignored):", e);
        userId = "00000000-0000-0000-0000-000000000000"; // Fallback
    }

    // 2. Parse Request
    let body;
    try {
        body = await req.json();
    } catch (e) {
        return new Response(JSON.stringify({ error: 'Invalid JSON body' }), {
            status: 400,
            headers: { ...corsHeaders, 'Content-Type': 'application/json' }
        });
    }

    const inputs = body.inputs || body;
    // const deferred = body.deferred !== false; // Force true for now

    // 3. Start Job (Deferred Deduction)
    const cost = calculateCost(inputs);
    const description = getDescription(inputs);

    // 3. Start Job (Deferred Payment)
    let jobId: string;
    
    // MVP OVERRIDE: Always allow
    const allow = true; 

    /* Original strict check disabled for MVP
    const { data: startRes, error: startError } = await supabaseAdmin.rpc('start_deferred_job', {
        p_user_id: userId,
        p_cost: cost,
        p_inputs: inputs,
        p_description: description
    });

    if (startError) {
        throw new Error(`Failed to start job: \${startError.message}`);
    }
    jobId = startRes.job_id; 
    */
   
    if (!allow) {
        throw new Error('Failed to start job (Insufficient credits?)'); // Unreachable in MVP
    }

    // Since we skipped RPC, we must MANUALLY create a job entry so logic works
    // We insert a 'running' job directly.
    const { data: jobData, error: jobError } = await supabaseAdmin
        .from('jobs')
        .insert({
            user_id: userId,
            status: 'running',
            cost: cost,
            meta: inputs 
        })
        .select()
        .single();
    
    if (jobError) {
        console.error("Manual Job Creation Failed:", jobError);
        throw new Error("Failed to create job record: " + jobError.message);
    }
    jobId = jobData.id;
    
    // 4. Create Provider Run (Tracking)
    // We do this to track the specific provider execution attempt
    const { data: run, error: runError } = await supabaseAdmin
        .from('provider_runs')
        .insert({
            job_id: jobId,
            provider_id: providerId,
            status: 'running',
            external_id: 'pending' 
        })
        .select()
        .single();
    
    if (runError) {
         console.error('Failed to create provider_run:', runError);
         // Process continues, but logging is compromised.
    }

    // 5. Execute Provider Logic
    try {
        const outputs = await executeProvider(jobId, userId, inputs);

        // 6. Store Outputs
         if (outputs && outputs.length > 0) {
            const { error: outputError } = await supabaseAdmin.from('job_outputs').insert(outputs);
            if (outputError) console.error('Error storing outputs:', outputError);
        }

        // 7. Complete & Deduct Credits
        const { data: completeRes, error: completeError } = await supabaseAdmin.rpc('complete_deferred_job', {
            p_job_id: jobId,
            p_user_id: userId,
            p_cost: cost,
            p_description: `Completed: ${description}`
        });

        if (completeError || !completeRes?.success) {
            console.error('Deduction Logic Failed (Critical):', completeError || completeRes);
            // We still return success to user as they got the content.
        }

        // Update Provider Run
        if (run) {
             await supabaseAdmin.from('provider_runs').update({ status: 'completed' }).eq('id', run.id);
        }

        return new Response(JSON.stringify({
            job_id: jobId,
            outputs: outputs,
            new_balance: completeRes?.new_balance,
            success: true
        }), {
            headers: { ...corsHeaders, 'Content-Type': 'application/json' }
        });

    } catch (err: any) {
        console.error('Job Execution Failed:', err);

        // Mark Job as Failed
        await supabaseAdmin.from('jobs').update({ status: 'failed', error_message: err.message }).eq('id', jobId);
        
        if (run) {
             await supabaseAdmin.from('provider_runs').update({ status: 'failed', error_message: err.message }).eq('id', run.id);
        }

        return new Response(JSON.stringify({ 
            error: err.message,
            job_id: jobId,
            success: false 
        }), {
            status: 500,
            headers: { ...corsHeaders, 'Content-Type': 'application/json' }
        });
    }

  } catch (error: any) {
    console.error('Global Handler Error:', error);
    return new Response(JSON.stringify({ error: error.message }), {
        status: 500,
        headers: { ...corsHeaders, 'Content-Type': 'application/json' }
    });
  }
}
