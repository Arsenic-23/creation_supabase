# StudioX Architecture & AI Integration Guide

Welcome to the definitive guide for the StudioX Backend architecture. This document outlines the complete database schema structure and the AI integration strategies utilized to drive image, video, and text generation.

## 1. System Overview

StudioX operates a unified Edge Function architecture integrated heavily with a Supabase PostgreSQL database. The core mechanism involves a robust credit-based queuing system (`deferredJobLifecycle`), enabling users to execute computationally heavy AI generation requests without locking database resources, handling polling, and storing media artifacts securely in Cloud Storage.

---

## 2. Complete Database Structure

The database handles user provisioning, credit ledgers, job execution lifecycles, and template definitions. Row Level Security (RLS) is strictly enforced across the core tables.

### 2.1 Users, Profiles & Credits
*   **`profiles`**: Syncs heavily with `auth.users` via the database trigger `handle_new_user()`. Each user receives a profile upon registration with an initial `100` credit grant.
    *   **Fields**: `id`, `username`, `credits`, `role`, `avatar_url`.
*   **`user_credits`**: Dedicated table for storing a user's current credit balance securely to avoid race conditions.
    *   **Fields**: `id`, `user_id`, `balance`, `updated_at`.
*   **`credit_transactions`**: Append-only ledger to track the addition and deduction of credits, acting as an audit log.
    *   **Fields**: `id`, `user_id`, `job_id`, `amount`, `reason`.

### 2.2 Core Jobs Ecosystem
All generated outputs are initiated via jobs.
*   **`jobs`**: Central table storing the highest-level execution request.
    *   **Fields**: `id`, `user_id`, `template_id`, `status` (`queued`, `running`, `completed`, `failed`), `cost_tokens`, `error_message`, `meta`.
*   **`job_inputs`**: Granular key-value storage for the parameters submitted with a job.
*   **`job_outputs`**: Stores the final URLs (Supabase Storage file paths) and media types of AI results.
*   **`deferred_jobs`**: Assists in decoupling slow provider generation from immediate UI responsiveness.
*   **`provider_runs`**: Tracks communication directly with the third-party AI APIs. 
    *   **Fields**: `provider`, `external_job_id`, `status`, `raw_response`. Useful for debugging failed AI tasks.

### 2.3 Templates Engine
To offer pre-built styles or standardized generation patterns:
*   **`templates`**: Defines generic AI templates (e.g., "Cyberpunk Character").
    *   **Fields**: `slug`, `title`, `provider`, `cost_tokens`.
*   **`template_inputs`**: Maps required and optional fields for specific templates (e.g., "Subject", "Lighting").
*   **`template_workflows`**: Advanced table for linking procedural workflow executions to templates.

### 2.4 Atomic RPC Methods
PostgreSQL Stored Procedures (RPCs) are heavily utilized to guarantee ACID compliance when dealing with credits:
*   `complete_deferred_job()`: Subtracts the parsed `cost`, updates the user's `user_credits` balance, logs a `credit_transactions` entry, and marks the job as `completed`—all in one locked transaction block.
*   `handle_new_user()`: Trigger function that gracefully provisions a `profiles` row and `100` initial `user_credits` for every new Supabase user signup.
*   `create_job_with_credits() / create_direct_job_with_credits()`: Rate-limit and synchronously deduct credits for immediate-block execution. Rate limits restrict users to 5-10 concurrent jobs.

---

## 3. AI Integration (Poyo API)

The platform has consolidated its generative AI models through a unified provider API referred to as **Poyo** (`api.poyo.ai`). 

All AI requests flow through `functions/generate-poyo/index.ts`, executing the `generatePoyo()` logic found in `_shared/providers/poyo.ts`.

### 3.1 Supported Models
*   **Images**: `nano-banana`, `nano-banana-2` (V2 supports HD resolutions).
*   **Videos**: `veo3.1-fast` and related `veo` models, as well as `sora`. Allows `img2video` using the `image_urls` and `duration` parameters.
*   **Text/Chat**: `gpt-4o`.

### 3.2 Dynamic Cost Engine
Jobs are dynamically priced based on the input payload:
*   **Base Costs**: 
    *   Text Models: `~5 credits`
    *   Standard Image (`nano-banana`): `10 credits`
    *   Premium Image (`nano-banana-2`): `15 credits`
    *   Base Video (`veo`): `20 credits`
    *   Premium Video (`sora`): `50 credits`
*   **Modifiers**: 
    *   +`10 credits` for `4K` resolution.
    *   +`2 credits` per additional second above the baseline `8-second` video length for Veo models.

### 3.3 Execution & Data Flow
The `deferredJobLifecycle.ts` utility facilitates a completely seamless user transaction without the danger of hanging edge functions taking raw payments without yielding results.

1.  **Request Initialized**: Target `job` is created directly as `running` and the parsed input calculates the estimated cost.
2.  **Provider Hand-off (`poyo.ts`)**: A payload formatted uniquely based on the specified model (e.g., enforcing `aspect_ratio`, `duration`) is passed to `https://api.poyo.ai/api/generate/submit`. A `task_id` is assigned.
3.  **Polling Loop**: The edge function polls `https://api.poyo.ai/api/generate/status/{taskId}` every 2 seconds, checking for `finished`, `succeeded`, or `failed`, with a strict `120-second` timeout threshold.
4.  **Agnostic Asset Ingestion**: Results output in varying raw structures (`files`, `result_url`, `videos`, etc.). An aggressive parsing script identifies generated assets and funnels them directly to `downloadAndUpload()` (`storageUtils.ts`).
5.  **Secure Storage**: Assets are downloaded from the Poyo endpoint as stream blobs and natively re-uploaded to the private StudioX Supabase Storage ecosystem.
6.  **Transactional Completion**: The PostgreSQL RPC `complete_deferred_job()` handles finalizing the credit deduction ONLY after results have successfully persisted to the user tier.
