import { executeDeferredJob } from '../_shared/deferredJobLifecycle.ts';
import { generatePoyo } from '../_shared/providers/poyo.ts';
import { downloadAndUpload } from '../_shared/storageUtils.ts';

// Declare Deno for TS environment
declare const Deno: any;

Deno.serve(async (req: any) => {
    return await executeDeferredJob(
        req,
        'poyo',
        (inputs: any) => {
            // Cost calculation strategy based on user input and Poyo model
            const model = inputs.model || 'nano-banana';
            let cost = 10; // Base cost

            if (model.startsWith('veo')) {
                // Video cost, base 20, plus duration factor
                cost = 20 + (inputs.duration ? Math.max(0, inputs.duration - 8) * 2 : 0);
            } else if (model.includes('nano-banana-2')) {
                cost = 15; // V2 cost (premium)
            } else if (model.includes('sora')) {
                cost = 50; // Sora models are usually expensive
            } else if (model.includes('gpt-4o')) {
                cost = 5; // Text/chat model estimate
            }

            // Adjust for resolution or size if provided
            if (inputs.resolution === '4K' || inputs.size?.includes('xxxx')) {
                cost += 10;
            }

            return cost;
        },
        async (jobId: string, userId: string, inputs: any) => {
            const finalApiKey = Deno.env.get('POYO_API_KEY') || Deno.env.get('NANOBANANA_API_KEY');
            
            if (!finalApiKey) throw new Error('POYO_API_KEY not configured');

            console.log(`Starting Poyo Job ${jobId} with inputs:`, JSON.stringify(inputs));
            
            // Execute Provider
            const rawOutput = await generatePoyo(finalApiKey, inputs);
            
            // Process Output
            const outputs: any[] = [];
            
            if (rawOutput.output && Array.isArray(rawOutput.output)) {
                for (const url of rawOutput.output) {
                    if (typeof url === 'string' && url.startsWith('http')) {
                        try {
                            const isVideo = inputs.model?.startsWith('veo') || inputs.model?.includes('sora') || url.endsWith('.mp4');
                            const ext = isVideo ? 'mp4' : undefined;
                            const mime = isVideo ? 'video/mp4' : undefined;
                            
                            const { url: signedUrl, path, type } = await downloadAndUpload(
                                jobId, 
                                userId, 
                                url, 
                                ext, 
                                mime, 
                                'poyo'
                            );
                            
                            outputs.push({
                                job_id: jobId,
                                url: signedUrl,
                                file_path: path,
                                type: isVideo ? 'video' : 'image',
                                metadata: { 
                                    provider: 'poyo', 
                                    model: inputs.model,
                                    original_url: url,
                                    task_id: rawOutput.task_id
                                }
                            });
                        } catch (err) {
                            console.error(`Failed to process output URL ${url}:`, err);
                            // Log but continue
                        }
                    }
                }
            }
            
            return outputs;
        },
        (inputs: any) => `Poyo ${inputs.model || 'Generation'}`
    );
});
