class Rule::ActionExecutor::SetTransactionKind < Rule::ActionExecutor
  # funds_movement and cc_payment never belong in Uncategorized and should not
  # keep a spending or income category. investment_contribution is included so
  # a leftover classifier or rule category does not stay attached. loan_payment
  # and standard keep their category, matching Sure's existing kind handling.
  CLEAR_CATEGORY_KINDS = %w[funds_movement cc_payment investment_contribution].freeze

  def label
    I18n.t("rules.actions.set_transaction_kind.label")
  end

  def type
    "select"
  end

  def options
    Transaction.kinds.keys.map do |kind|
      [ I18n.t("rules.actions.transaction_kinds.#{kind}"), kind ]
    end
  end

  def claimed_attributes
    [ :kind ]
  end

  def actionable?(value)
    Transaction.kinds.key?(value)
  end

  def execute(transaction_scope, value: nil, ignore_attribute_locks: false, rule_run: nil)
    return 0 unless Transaction.kinds.key?(value)

    count_modified_resources(transaction_scope) do |txn|
      modified = false

      if txn.kind != value
        modified = txn.enrich_attribute(
          :kind,
          value,
          source: "rule",
          ignore_locks: ignore_attribute_locks
        ) || modified
      end

      if txn.kind == value && CLEAR_CATEGORY_KINDS.include?(value) && txn.category_id.present?
        modified = txn.enrich_attribute(
          :category_id,
          nil,
          source: "rule",
          ignore_locks: ignore_attribute_locks
        ) || modified
      end

      modified
    end
  end
end
