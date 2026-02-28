export interface Template {
    id: string;
    name: string;
    description: string | null;
    is_active: boolean;
    cover_url: string | null;
    created_at: string;
}

export interface TemplateInput {
    id: string;
    template_id: string;
    key: string;
    label: string;
    type: 'text' | 'image' | 'number' | 'select';
    default_value: string | null;
    is_required: boolean;
    order_index: number;
}

export interface Job {
    id: string;
    user_id: string;
    template_id: string;
    status: 'queued' | 'running' | 'completed' | 'failed';
    cost_tokens: number;
    created_at: string;
}

export interface UserCredit {
    user_id: string;
    balance: number;
}
