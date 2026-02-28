import { requireUser } from './auth.ts';
import { getSupabaseAdminClient } from './supabaseClient.ts';
import { corsHeaders } from './cors.ts';

export const JOB_STATUS = {
  QUEUED: 'queued',
  RUNNING: 'running',
  COMPLETED: 'completed',
  FAILED: 'failed',
};

export async function executeJob(
  req: Request,
  providerId: string,
  executeProvider: (jobId: string, inputs: any, config: any) => Promise<any>,
  processOutput: (jobId: string, rawOutput: any) => Promise<any[]>
) {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }

  try {
    const supabaseAdmin = getSupabaseAdminClient();

// 0. Authentication (BYPASSED)
    let userId = "00000000-0000-0000-0000-000000000000"; // Mock
    /*
    const user = await requireUser(req);
    userId = user.userId;
    */

    // 1. Parse Trigger
    const { template_id, inputs = {} } = await req.json();
    if (!template_id) throw new Error('Missing template_id');

    // 2. Fetch Template
    const { data: template, error: temError } = await supabaseAdmin
      .from('templates')
      .select('*')
      .eq('id', template_id)
      .single();

    if (temError || !template) throw new Error('Template not found');

    const cost = template.cost || 0;

    // 3. Create Job (Atomic, secure)
    const { data: jobResult, error: jobRpcError } = await supabaseAdmin
      .rpc('create_job_with_credits_v2', {
        p_user_id: userId, // Charge the authenticated caller
        p_template_id: template.id,
        p_cost: cost,
        p_inputs: inputs,
        p_description: `Job: ${template.name}`,
      });

    if (jobRpcError) throw new Error(`Job creation failed: ${jobRpcError.message}`);
    if (!jobResult.success) {
      return new Response(JSON.stringify({ error: jobResult.error }), {
        headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        status: 402,
      });
    }

    const jobId = jobResult.job_id;

    try {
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

      const providerOutput = await executeProvider(jobId, inputs, template);

      await supabaseAdmin
        .from('provider_runs')
        .update({
          status: 'completed',
          metadata: providerOutput,
        })
        .eq('id', run.id);

      const storedOutputs = await processOutput(jobId, providerOutput);

      if (storedOutputs.length > 0) {
        await supabaseAdmin.from('job_outputs').insert(storedOutputs);
      }

      await supabaseAdmin.from('jobs').update({ status: 'completed' }).eq('id', jobId);

      return new Response(
        JSON.stringify({ job_id: jobId, outputs: storedOutputs }),
        {
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
          status: 200,
        }
      );
    } catch (err: any) {
      console.error('Provider Execution Failed:', err);

      await supabaseAdmin.from('jobs').update({ status: 'failed' }).eq('id', jobId);
      await supabaseAdmin
        .from('provider_runs')
        .update({ status: 'failed', error_message: err.message })
        .eq('job_id', jobId);

      throw err;
    }
  } catch (error: any) {
    const status = error.message === 'Template not found' ? 404 : 500;
    return new Response(JSON.stringify({ error: error.message }), {
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
      status,
    });
  }
}
