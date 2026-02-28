
export interface PoyoInput {
    model: string; // 'nano-banana', 'nano-banana-2', 'veo3.1-fast', etc.
    prompt: string;
    // Image params
    size?: string; // e.g. "16:9"
    resolution?: string; // e.g. "2K" (for V2)
    // Video params
    duration?: number; // e.g. 8
    aspect_ratio?: string; // e.g. "16:9"
    image_urls?: string[]; // for img2video
    // Common
    callback_url?: string;
}

export interface PoyoOutput {
    task_id: string;
    status: string; // 'finished', 'failed', 'processing', 'not_started'
    output: string[]; // Array of result URLs
    error?: string;
}

interface PoyoSubmitResponse {
    code: number;
    msg?: string;
    data?: {
        task_id: string;
        status: string;
        created_time: string;
    };
}

interface PoyoStatusResponse {
    code: number;
    msg?: string;
    data?: {
        task_id: string;
        status: string; // 'not_started', 'queueing', 'processing', 'finished', 'failed'
        output?: any; // The output structure might vary
        error?: string;
        meta?: any;
    };
}

export async function generatePoyo(
    apiKey: string,
    inputs: PoyoInput
): Promise<PoyoOutput> {
    const SUBMIT_URL = 'https://api.poyo.ai/api/generate/submit';
    
    // Construct Payload based on Model
    const isVideo = inputs.model.startsWith('veo');
    const isV2 = inputs.model.includes('nano-banana-2');
    
    // Base payload
    const payload: any = {
        model: inputs.model,
        callback_url: inputs.callback_url || '',
        input: {
            prompt: inputs.prompt,
        }
    };

    if (isVideo) {
        // Video specific
        payload.input.duration = inputs.duration || 8;
        payload.input.aspect_ratio = inputs.aspect_ratio || inputs.size || '16:9';
        if (inputs.image_urls && inputs.image_urls.length > 0) {
            payload.input.image_urls = inputs.image_urls;
        }
    } else {
        // Image specific
        payload.input.size = inputs.size || '1024x1024'; // Default square if not provided
        // Use user provided size if available (e.g. "16:9")
        // Poyo supports size like "16:9"
        if (isV2 && inputs.resolution) {
            payload.input.resolution = inputs.resolution;
        }
    }

    console.log(`Submitting Poyo Job:`, JSON.stringify(payload));

    // 1. Submit Job
    const submitResp = await fetch(SUBMIT_URL, {
        method: 'POST',
        headers: {
            'Authorization': `Bearer ${apiKey}`,
            'Content-Type': 'application/json',
        },
        body: JSON.stringify(payload),
    });

    if (!submitResp.ok) {
        const errText = await submitResp.text();
        throw new Error(`Poyo API Submit Error (${submitResp.status}): ${errText}`);
    }

    const submitData = (await submitResp.json()) as PoyoSubmitResponse;
    const taskId = submitData.data?.task_id;
    
    if (submitData.code !== 200 || !taskId) {
         throw new Error(`Poyo API Submit Failed: ${submitData.msg || 'Unknown error'}`);
    }

    console.log(`Poyo Task Started: ${taskId}`);

    // 2. Poll for Status
    let status = submitData.data?.status || 'not_started';
    let attempts = 0;
    const maxAttempts = 60; // 60 * 2s = 120s
    let resultUrls: string[] = [];

    while (status !== 'finished' && status !== 'succeeded' && status !== 'failed' && attempts < maxAttempts) {
        await new Promise(resolve => setTimeout(resolve, 2000)); // Wait 2s
        attempts++;

        const STATUS_URL = `https://api.poyo.ai/api/generate/status/${taskId}`;
        const statusResp = await fetch(STATUS_URL, {
            headers: { 'Authorization': `Bearer ${apiKey}` }
        });

        if (!statusResp.ok) {
             console.warn(`Poyo Status Check Failed (${statusResp.status})`);
             // Continue polling if transient error
             continue;
        }

        const statusData = (await statusResp.json()) as PoyoStatusResponse;
        
        if (statusData.data) {
            status = statusData.data.status;
            console.log(`Poyo Status (${taskId}): ${status}`);

            // Log successful response for debugging
            if (status === 'finished' || status === 'succeeded') {
                console.log(`Poyo Full Response (${taskId}):`, JSON.stringify(statusData)); // DEBUG LOG
                
                // Change status to 'finished' for consistency
                status = 'finished';
                
                // Aggressively search for output
                const d = statusData.data as any;
                const candidates = [
                    d.files, // Documented field
                    d.output, 
                    d.results, 
                    d.images, 
                    d.video, 
                    d.videos,
                    d.file_url,
                    d.url,
                    d.result_url
                ];

                for (const candidate of candidates) {
                    if (!candidate) continue;

                    if (Array.isArray(candidate)) {
                        const urls = candidate.map((o: any) => {
                            if (typeof o === 'string') return o;
                            // Poyo docs: "file_url", "file_type" inside each object in "files" array
                            return o.file_url || o.url || o.image_url || o.video_url;
                        }).filter(Boolean);
                        if (urls.length > 0) resultUrls.push(...urls);
                    } else if (typeof candidate === 'string' && candidate.startsWith('http')) {
                        resultUrls.push(candidate);
                    } else if (typeof candidate === 'object') {
                        // Sometimes it's a single object
                        const url = candidate.file_url || candidate.url || candidate.image_url || candidate.video_url;
                        if (url) resultUrls.push(url);
                    }
                }
                
                // Remove duplicates
                resultUrls = [...new Set(resultUrls)];
                console.log(`Poyo Finished. Found URLs:`, resultUrls);

            } else if (status === 'failed') {
                throw new Error(`Poyo Task Failed: ${statusData.data.error || 'Unknown error'}`);
            }
        }
    }

    if (status !== 'finished' && status !== 'succeeded') {
        throw new Error(`Poyo Task Timed Out or Failed (Status: ${status})`);
    }

    if (resultUrls.length === 0) {
        // Warning: statusData is not defined here explicitly in scope if loop finishes, 
        // but wait, we need it. 
        // Actually, let's just log generic message or the last statusData if possible.
        // But statusData is block scoped inside while.
        // Simpler: Just error out.
        throw new Error("Poyo Task finished but returned no output URLs.");
    }

    return {
        task_id: taskId,
        status: status,
        output: resultUrls
    };
}
