require "test_helper"

class Rule::ActionExecutor::SetTransactionKindTest < ActiveSupport::TestCase
  include EntriesTestHelper

  setup do
    @rule = rules(:one)
    @executor = Rule::ActionExecutor::SetTransactionKind.new(@rule)
    @account = accounts(:depository)
    @category = categories(:food_and_drink)
  end

  test "options lists every transaction kind with a human label" do
    options = @executor.options

    assert_equal Transaction.kinds.keys.sort, options.map(&:last).sort
    assert_equal "Set transaction type", @executor.label
    assert_includes options, [ "Transfer", "funds_movement" ]
    assert_includes options, [ "Credit card payment", "cc_payment" ]
    assert_includes options, [ "Investment contribution", "investment_contribution" ]
    assert_includes options, [ "Loan payment", "loan_payment" ]
    assert_includes options, [ "Standard", "standard" ]
  end

  test "sets kind without creating a transfer or counterpart transaction" do
    entry = create_transaction(account: @account, amount: 42, name: "Card payment", category: @category)
    transaction = entry.transaction

    assert_no_difference [ "Transfer.count", "Transaction.count", "Entry.count" ] do
      modified = @executor.execute(Transaction.where(id: transaction.id), value: "cc_payment")
      assert_equal 1, modified
    end

    transaction.reload
    assert_equal "cc_payment", transaction.kind
    assert_nil transaction.category_id
    assert_nil transaction.transfer
  end

  test "clears category for funds_movement, cc_payment, and investment_contribution" do
    %w[funds_movement cc_payment investment_contribution].each do |kind|
      entry = create_transaction(account: @account, amount: 25, name: "Kind #{kind}", category: @category)

      @executor.execute(Transaction.where(id: entry.transaction.id), value: kind)

      entry.transaction.reload
      assert_equal kind, entry.transaction.kind
      assert_nil entry.transaction.category_id, "#{kind} should clear category_id"
    end
  end

  test "keeps category for loan_payment, standard, and one_time" do
    %w[loan_payment standard one_time].each do |kind|
      entry = create_transaction(account: @account, amount: 25, name: "Keep #{kind}", category: @category)
      entry.transaction.update!(kind: "funds_movement")

      @executor.execute(Transaction.where(id: entry.transaction.id), value: kind)

      entry.transaction.reload
      assert_equal kind, entry.transaction.kind
      assert_equal @category.id, entry.transaction.category_id, "#{kind} should keep category_id"
    end
  end

  test "clears a leftover category when kind is already the target" do
    entry = create_transaction(account: @account, amount: 18, name: "Already transfer", category: @category, kind: "funds_movement")

    modified = @executor.execute(Transaction.where(id: entry.transaction.id), value: "funds_movement")

    assert_equal 1, modified
    assert_nil entry.transaction.reload.category_id
  end

  test "ignores invalid kinds" do
    entry = create_transaction(account: @account, amount: 18, name: "Invalid kind", category: @category)

    assert_equal 0, @executor.execute(Transaction.where(id: entry.transaction.id), value: "not_a_kind")
    entry.transaction.reload
    assert_equal "standard", entry.transaction.kind
    assert_equal @category.id, entry.transaction.category_id
  end

  test "does not change a locked kind" do
    entry = create_transaction(account: @account, amount: 18, name: "Locked kind", category: @category)
    entry.transaction.lock_attr!(:kind)

    @executor.execute(Transaction.where(id: entry.transaction.id), value: "cc_payment")

    entry.transaction.reload
    assert_equal "standard", entry.transaction.kind
    assert_equal @category.id, entry.transaction.category_id
  end

  test "overrides a locked kind when ignore_attribute_locks" do
    entry = create_transaction(account: @account, amount: 18, name: "Reapply kind", category: @category)
    entry.transaction.lock_attr!(:kind)

    @executor.execute(Transaction.where(id: entry.transaction.id), value: "cc_payment", ignore_attribute_locks: true)

    entry.transaction.reload
    assert_equal "cc_payment", entry.transaction.kind
    assert_nil entry.transaction.category_id
  end
end
