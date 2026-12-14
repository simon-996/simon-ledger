USE simon_ledger;

-- Existing rows and legacy clients keep participating in settlement. Only an
-- explicit RECORD_ONLY choice keeps a row in the ledger's expense/income totals
-- and category stats while removing it from member balances, shared-wallet debt
-- and pairwise settlements.
ALTER TABLE ledger_transaction
    ADD COLUMN accounting_mode VARCHAR(16) NOT NULL DEFAULT 'SETTLE' AFTER split_mode;
