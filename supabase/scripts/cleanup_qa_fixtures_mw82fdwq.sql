-- Cleanup Script for QA Fixtures Run mw82fdwq
-- Target: Supabase Etoong Dev (yxqfxlcduvbfbfyrpvbg)
-- Safety: Exact ID Allowlist + Strict Row Count Assertion + Full Rollback on Mismatch

BEGIN;

DO $$
DECLARE
  v_count INT;
BEGIN
  -- 1. PRECHECK: Ensure all target records exist before deletion
  -- Check transaction_items
  SELECT count(*) INTO v_count FROM public.transaction_items WHERE id = '808b2b4e-2c3f-41b4-91ce-4354e1a2bd50';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Precheck failed: transaction_item 808b2b4e not found'; END IF;

  -- Check transactions
  SELECT count(*) INTO v_count FROM public.transactions WHERE id = 'bd6f8068-9593-49b2-a524-f4c02d934b00';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Precheck failed: transaction bd6f8068 not found'; END IF;

  -- Check stock_movements
  SELECT count(*) INTO v_count FROM public.stock_movements WHERE id IN ('266e550e-62a1-4768-8f38-ddf8594938fd', 'd20cee5d-5eea-497e-addf-ab2c3f700e75', 'f36e8d5f-0f98-4af7-a40b-6eb714a9b04e');
  IF v_count <> 3 THEN RAISE EXCEPTION 'Precheck failed: stock_movements count mismatch (expected 3, got %)', v_count; END IF;

  -- Check products
  SELECT count(*) INTO v_count FROM public.products WHERE id IN ('7a71e852-a364-45e5-a061-8303dca227e0', '9ebc848b-c944-46ff-83a7-13e88fcc86c2');
  IF v_count <> 2 THEN RAISE EXCEPTION 'Precheck failed: products count mismatch (expected 2, got %)', v_count; END IF;

  -- Check store_activity_log
  SELECT count(*) INTO v_count FROM public.store_activity_log WHERE id = 'cffc5709-7368-4bb4-8041-f45881375131';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Precheck failed: store_activity_log not found'; END IF;

  -- Check rpc_idempotency
  SELECT count(*) INTO v_count FROM public.rpc_idempotency WHERE id IN ('664e96a4-6aa7-4708-96a6-5d3b389d650e', 'd4705480-d3f5-4c80-8217-f6b33ca796bb');
  IF v_count <> 2 THEN RAISE EXCEPTION 'Precheck failed: rpc_idempotency count mismatch (expected 2, got %)', v_count; END IF;

  -- Check saved_order_sync_operations
  SELECT count(*) INTO v_count FROM public.saved_order_sync_operations WHERE store_id = '531b1945-6dbe-4ae4-a772-6ca5834a06cd' AND operation_id IN ('sync-op-qa-mw82fdwq', 'sync-op-qa-mw82fdwq-conflict', 'sync-op-qa-mw82fdwq-del');
  IF v_count <> 3 THEN RAISE EXCEPTION 'Precheck failed: saved_order_sync_operations mismatch (expected 3, got %)', v_count; END IF;

  -- Check saved_orders
  SELECT count(*) INTO v_count FROM public.saved_orders WHERE id = 'b3704c13-7e38-4362-98c5-f37ba81d75c4';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Precheck failed: saved_orders not found'; END IF;

  -- Check cash_shifts
  SELECT count(*) INTO v_count FROM public.cash_shifts WHERE id = '26234c14-b1d1-4c59-990a-12e829846b01';
  IF v_count <> 1 THEN RAISE EXCEPTION 'Precheck failed: cash_shifts not found'; END IF;

  -- Check store_members
  SELECT count(*) INTO v_count FROM public.store_members WHERE id IN ('d4e857db-d17e-4d56-a4a5-2fcaa5026501', '267d0785-d9b5-422f-aaa9-61f3e4e51548', '4bcb37c1-3c59-4c47-809e-3e9bf5eac303', '502511a9-6912-4ab0-ab1d-53b109e29ee3', '349addf5-1be6-41da-a61a-a68f2e44627c', 'e05f9df6-eb24-489d-9ac1-2df9a160e0b5');
  IF v_count <> 6 THEN RAISE EXCEPTION 'Precheck failed: store_members mismatch (expected 6, got %)', v_count; END IF;

  -- Check stores
  SELECT count(*) INTO v_count FROM public.stores WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
  IF v_count <> 4 THEN RAISE EXCEPTION 'Precheck failed: stores mismatch (expected 4, got %)', v_count; END IF;

  -- Check organization_members
  SELECT count(*) INTO v_count FROM public.organization_members WHERE organization_id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
  IF v_count <> 4 THEN RAISE EXCEPTION 'Precheck failed: organization_members mismatch (expected 4, got %)', v_count; END IF;

  -- Check organizations
  SELECT count(*) INTO v_count FROM public.organizations WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
  IF v_count <> 4 THEN RAISE EXCEPTION 'Precheck failed: organizations mismatch (expected 4, got %)', v_count; END IF;

  -- Check profiles
  SELECT count(*) INTO v_count FROM public.profiles WHERE id IN ('531b1945-6dbe-4ae4-a772-6ca5834a06cd', '732e4734-f314-49d4-8ef9-d0ab5ecc5f58', '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4', '6b1a32fc-b556-4965-9aee-09f5318e13ee');
  IF v_count <> 4 THEN RAISE EXCEPTION 'Precheck failed: profiles mismatch (expected 4, got %)', v_count; END IF;

  -- 2. STEPWISE DELETION (Exact FK-Safe Dependency Order)

  -- Step 1: transaction_items
  DELETE FROM public.transaction_items
  WHERE id = '808b2b4e-2c3f-41b4-91ce-4354e1a2bd50'
    AND transaction_id = 'bd6f8068-9593-49b2-a524-f4c02d934b00';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN RAISE EXCEPTION 'Step 1 failed: expected 1 row deleted from transaction_items, got %', v_count; END IF;

  -- Step 2: transactions
  DELETE FROM public.transactions
  WHERE id = 'bd6f8068-9593-49b2-a524-f4c02d934b00'
    AND invoice_number = 'INV-QA-A-mw82fdwq'
    AND store_id = '531b1945-6dbe-4ae4-a772-6ca5834a06cd';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN RAISE EXCEPTION 'Step 2 failed: expected 1 row deleted from transactions, got %', v_count; END IF;

  -- Step 3: stock_movements
  DELETE FROM public.stock_movements
  WHERE id IN (
    '266e550e-62a1-4768-8f38-ddf8594938fd',
    'd20cee5d-5eea-497e-addf-ab2c3f700e75',
    'f36e8d5f-0f98-4af7-a40b-6eb714a9b04e'
  )
  AND product_id IN (
    '7a71e852-a364-45e5-a061-8303dca227e0',
    '9ebc848b-c944-46ff-83a7-13e88fcc86c2'
  );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 3 THEN RAISE EXCEPTION 'Step 3 failed: expected 3 rows deleted from stock_movements, got %', v_count; END IF;

  -- Step 4: products
  DELETE FROM public.products
  WHERE id IN (
    '7a71e852-a364-45e5-a061-8303dca227e0',
    '9ebc848b-c944-46ff-83a7-13e88fcc86c2'
  )
  AND store_id IN (
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd',
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4'
  );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 2 THEN RAISE EXCEPTION 'Step 4 failed: expected 2 rows deleted from products, got %', v_count; END IF;

  -- Step 5: store_activity_log
  DELETE FROM public.store_activity_log
  WHERE id = 'cffc5709-7368-4bb4-8041-f45881375131'
    AND store_id = '531b1945-6dbe-4ae4-a772-6ca5834a06cd';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN RAISE EXCEPTION 'Step 5 failed: expected 1 row deleted from store_activity_log, got %', v_count; END IF;

  -- Step 6: rpc_idempotency
  DELETE FROM public.rpc_idempotency
  WHERE id IN (
    '664e96a4-6aa7-4708-96a6-5d3b389d650e',
    'd4705480-d3f5-4c80-8217-f6b33ca796bb'
  )
  AND store_id = '531b1945-6dbe-4ae4-a772-6ca5834a06cd';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 2 THEN RAISE EXCEPTION 'Step 6 failed: expected 2 rows deleted from rpc_idempotency, got %', v_count; END IF;

  -- Step 7: saved_order_sync_operations
  DELETE FROM public.saved_order_sync_operations
  WHERE store_id = '531b1945-6dbe-4ae4-a772-6ca5834a06cd'
    AND user_id = '732e4734-f314-49d4-8ef9-d0ab5ecc5f58'
    AND operation_id IN (
      'sync-op-qa-mw82fdwq',
      'sync-op-qa-mw82fdwq-conflict',
      'sync-op-qa-mw82fdwq-del'
    );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 3 THEN RAISE EXCEPTION 'Step 7 failed: expected 3 rows deleted from saved_order_sync_operations, got %', v_count; END IF;

  -- Step 8: saved_orders
  DELETE FROM public.saved_orders
  WHERE id = 'b3704c13-7e38-4362-98c5-f37ba81d75c4'
    AND store_id = '531b1945-6dbe-4ae4-a772-6ca5834a06cd';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN RAISE EXCEPTION 'Step 8 failed: expected 1 row deleted from saved_orders, got %', v_count; END IF;

  -- Step 9: cash_shifts
  DELETE FROM public.cash_shifts
  WHERE id = '26234c14-b1d1-4c59-990a-12e829846b01'
    AND store_id = '531b1945-6dbe-4ae4-a772-6ca5834a06cd';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN RAISE EXCEPTION 'Step 9 failed: expected 1 row deleted from cash_shifts, got %', v_count; END IF;

  -- Step 10: store_members
  DELETE FROM public.store_members
  WHERE id IN (
    'd4e857db-d17e-4d56-a4a5-2fcaa5026501',
    '267d0785-d9b5-422f-aaa9-61f3e4e51548',
    '4bcb37c1-3c59-4c47-809e-3e9bf5eac303',
    '502511a9-6912-4ab0-ab1d-53b109e29ee3',
    '349addf5-1be6-41da-a61a-a68f2e44627c',
    'e05f9df6-eb24-489d-9ac1-2df9a160e0b5'
  );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 6 THEN RAISE EXCEPTION 'Step 10 failed: expected 6 rows deleted from store_members, got %', v_count; END IF;

  -- Step 11: nullify store_id on profiles
  UPDATE public.profiles
  SET store_id = NULL
  WHERE id IN (
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd',
    '732e4734-f314-49d4-8ef9-d0ab5ecc5f58',
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4',
    '6b1a32fc-b556-4965-9aee-09f5318e13ee'
  );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 4 THEN RAISE EXCEPTION 'Step 11 failed: expected 4 profiles updated, got %', v_count; END IF;

  -- Step 12: stores
  DELETE FROM public.stores
  WHERE id IN (
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd',
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4',
    '732e4734-f314-49d4-8ef9-d0ab5ecc5f58',
    '6b1a32fc-b556-4965-9aee-09f5318e13ee'
  );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 4 THEN RAISE EXCEPTION 'Step 12 failed: expected 4 stores deleted, got %', v_count; END IF;

  -- Step 13: organization_members
  DELETE FROM public.organization_members
  WHERE organization_id IN (
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd',
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4',
    '732e4734-f314-49d4-8ef9-d0ab5ecc5f58',
    '6b1a32fc-b556-4965-9aee-09f5318e13ee'
  );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 4 THEN RAISE EXCEPTION 'Step 13 failed: expected 4 organization_members deleted, got %', v_count; END IF;

  -- Step 14: organizations
  DELETE FROM public.organizations
  WHERE id IN (
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd',
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4',
    '732e4734-f314-49d4-8ef9-d0ab5ecc5f58',
    '6b1a32fc-b556-4965-9aee-09f5318e13ee'
  );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 4 THEN RAISE EXCEPTION 'Step 14 failed: expected 4 organizations deleted, got %', v_count; END IF;

  -- Step 15: profiles
  DELETE FROM public.profiles
  WHERE id IN (
    '531b1945-6dbe-4ae4-a772-6ca5834a06cd',
    '732e4734-f314-49d4-8ef9-d0ab5ecc5f58',
    '3bb4bc65-d719-4fcd-8d67-ea9569bda3e4',
    '6b1a32fc-b556-4965-9aee-09f5318e13ee'
  );
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 4 THEN RAISE EXCEPTION 'Step 15 failed: expected 4 profiles deleted, got %', v_count; END IF;

  RAISE NOTICE 'QA fixture cleanup in public schema completed successfully (37 rows deleted, 4 rows updated).';
END $$;

COMMIT;
