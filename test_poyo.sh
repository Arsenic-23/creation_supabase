#!/bin/bash

# Configuration
API_URL="http://127.0.0.1:54321/functions/v1/generate-poyo"
ANON_KEY="YOUR_SUPABASE_ANON_KEY" # Replace with your actual anon key if needed

echo "----------------------------------------"
echo "Testing Poyo (Standard Image)..."
echo "----------------------------------------"
curl -X POST "$API_URL" \
  -H "Authorization: Bearer $ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "nano-banana",
    "prompt": "A futuristic cyberpunk city with neon lights and rain, high detail",
    "size": "1024x1024"
  }'

echo -e "\n\n----------------------------------------"
echo "Testing Poyo 2 (Pro Image)..."
echo "----------------------------------------"
curl -X POST "$API_URL" \
  -H "Authorization: Bearer $ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "nano-banana-2",
    "prompt": "A hyper-realistic close-up portrait of a warrior, cinematic lighting",
    "resolution": "2K"
  }'

echo -e "\n\n----------------------------------------"
echo "Testing Poyo VEO 3.1 (Video)..."
echo "----------------------------------------"
curl -X POST "$API_URL" \
  -H "Authorization: Bearer $ANON_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "veo3.1-fast",
    "prompt": "Cinematic drone shot flying over a waterfalls in a lush jungle, 4k",
    "duration": 8,
    "aspect_ratio": "16:9"
  }'

echo -e "\n\nDone."
