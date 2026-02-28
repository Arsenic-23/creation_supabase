
import { getSupabaseAdminClient } from './supabaseClient.ts';
import { corsHeaders } from './cors.ts';

export const JOB_STATUS = {
  QUEUED: 'queued',
  RUNNING: 'running',
  COMPLETED: 'completed',
  FAILED: 'failed',
};

export async function executeDirectJob(
  req: Request,
  providerId: string,
  calculateCost: (inputs: any) => number,
  executeProvider: (jobId: string, inputs: any) => Promise<any>,
  processOutput: (jobId: string, rawOutput: any) => Promise<any[]>
) {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const supabaseAdmin = getSupabaseAdminClient();

    // 1. Parse Request
    const bodyText = await req.text();
    let body: any = {};
    if (bodyText) {
      try {
        body = JSON.parse(bodyText);
      } catch (e) {
        throw new Error('Invalid JSON body');
      }
    }
    
    // Support body directly as inputs OR nested in { inputs: ... }
    const inputs = body.inputs || body; 
    const description = body.description || `Job: ${inputs.type || 'Direct'}`;

    // 2. Resolve User from Auth Header (Official Supabase way)
    // We need the Authorization header to identify the user
    // The previous shared client handled this but let's be explicit and robust
    const token = req.headers.get('Authorization')?.replace('Bearer ', '');
    if (!token) throw new Error('Unauthorized: Missing Authorization header');

    const { data: { user }, error: authError } = await supabaseAdmin.auth.getUser(token);
    if (authError || !user) throw new Error('Unauthorized: Invalid Token');

    // 3. Create Job (Atomic, Direct)
    const cost = calculateCost(inputs);

    const { data: jobResult, error: jobRpcError } = await supabaseAdmin
      .rpc('create_direct_job_with_credits', {
        p_user_id: user.id,
        p_cost: cost,
        p_inputs: inputs,
        p_description: description,
      });

    if (jobRpcError) throw new Error(`Job creation failed: ${jobRpcError.message}`);
    if (!jobResult.success) {
      return new Response(JSON.stringify({ error: jobResult.error }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 402, // Payment Required
      });
    }

    const jobId = jobResult.job_id;

    try {
      // 4. Create Provider Run
      const { data: run, error: runError } = await supabaseAdmin
        .from('provider_runs')
        .insert({
          job_id: jobId,
          provider_id: providerId,
          status: 'running',
          external_id: 'pending',
        })
        .select()
        .single();

      if (runError) throw runError;

      // 5. Execute Provider Logic
      const providerOutput = await executeProvider(jobId, inputs);

      // 6. Update Provider Run
      await supabaseAdmin
        .from('provider_runs')
        .update({
          status: 'completed',
          metadata: providerOutput,
        })
        .eq('id', run.id);

      // 7. Process Output (Storage, etc.)
      const storedOutputs = await processOutput(jobId, providerOutput);

      if (storedOutputs.length > 0) {
        await supabaseAdmin.from('job_outputs').insert(storedOutputs);
      }

      // 8. Complete Job
      await supabaseAdmin.from('jobs').update({ status: 'completed' }).eq('id', jobId);

      return new Response(
        JSON.stringify({ 
          job_id: jobId, 
          outputs: storedOutputs,
          new_balance: jobResult.new_balance 
        }),
        {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
          status: 200,
        }
      );

    } catch (err: any) {
      console.error('Provider Execution Failed:', err);

      // Refund on failure?
      // For now, mark as failed. Refund logic logic is complex (atomic increment).
      // Let's at least mark job as failed.
      await supabaseAdmin.from('jobs').update({ status: 'failed' }).eq('id', jobId);
      await supabaseAdmin
        .from('provider_runs')
        .update({ status: 'failed', error_message: err.message })
        .eq('job_id', jobId);

      throw err;
    }
  } catch (error: any) {
    console.error('DirectJobLifecycle Error:', error);
    return new Response(JSON.stringify({ error: error.message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status: error.message.includes('Unauthorized') ? 401 : 500,
    });
  }
}
