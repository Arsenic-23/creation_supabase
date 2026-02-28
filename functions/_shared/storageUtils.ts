import { getSupabaseAdminClient } from './supabaseClient.ts';

export async function uploadOutput(
    jobId: string,
    userId: string,
    data: Blob | string | ArrayBuffer,
    extension: string,
    contentType: string,
    subFolder?: string
): Promise<{ url: string; path: string }> {
    const supabaseAdmin = getSupabaseAdminClient();
    const index = Date.now(); 
    // If subFolder is provided, use it. e.g. "poyo/userId/jobId/..."
    // Otherwise default: "userId/jobId/..."
    const prefix = subFolder ? `${subFolder}/${userId}` : userId;
    const filePath = `${prefix}/${jobId}/${index}.${extension}`;

    const fileBody: Blob | string | ArrayBuffer = data;

    const bucketName = 'generations';
    const { error: uploadError } = await supabaseAdmin.storage
        .from(bucketName)
        .upload(filePath, fileBody, {
            contentType,
            upsert: true
        });

    if (uploadError) throw new Error(`Storage upload failed: ${uploadError.message}`);

    // Get Public URL (assuming bucket is public)
    const { data: { publicUrl } } = supabaseAdmin.storage
        .from(bucketName)
        .getPublicUrl(filePath);

    return { url: publicUrl, path: filePath };
}

export async function downloadAndUpload(
    jobId: string,
    userId: string,
    url: string,
    overrideExtension?: string,
    overrideMimeType?: string,
    subFolder?: string
): Promise<{ url: string; path: string; type: 'image' | 'video' }> {
    const res = await fetch(url);
    if (!res.ok) throw new Error(`Failed to download output: ${res.statusText}`);

    const blob = await res.arrayBuffer();
    const contentType = overrideMimeType || res.headers.get('content-type') || 'application/octet-stream';
    let type: 'image' | 'video' = 'image';

    // Determine type
    if (contentType.includes('video') || overrideMimeType?.includes('video')) {
        type = 'video';
    } else {
        type = 'image';
    }

    // Determine extension
    let extension = overrideExtension || 'bin';
    if (!overrideExtension) {
         // Default extension based on type
         extension = type === 'video' ? 'mp4' : 'png';
         
         // Try to improve from contentType
         if (contentType.includes('/')) {
             const subtype = contentType.split('/')[1];
             if (subtype && subtype.trim().length > 0 && subtype.length < 5) extension = subtype;
         }
    }

    const { url: signedUrl, path } = await uploadOutput(jobId, userId, blob, extension, contentType, subFolder);
    return { url: signedUrl, path, type };
}

