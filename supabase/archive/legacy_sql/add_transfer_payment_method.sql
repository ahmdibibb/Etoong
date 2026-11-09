-- Migration: Add 'Transfer' to payment_method constraint
-- Date: 2026-04-28

-- Drop the old constraint
ALTER TABLE public.transactions 
DROP CONSTRAINT IF EXISTS transactions_payment_method_check;

-- Add new constraint with Transfer included
ALTER TABLE public.transactions 
ADD CONSTRAINT transactions_payment_method_check 
CHECK (payment_method IN ('Cash', 'EDC', 'Transfer'));
