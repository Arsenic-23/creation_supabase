-- Add order_index column to template_inputs table
ALTER TABLE template_inputs 
ADD COLUMN IF NOT EXISTS order_index INTEGER DEFAULT 0;
