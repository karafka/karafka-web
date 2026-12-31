# frozen_string_literal: true

describe_current do
  include Karafka::Web::Ui::Helpers::BadgesHelper
  include described_class

  describe "#row_state" do
    it "expect the worst severity to win" do
      assert_equal("", row_state)
      assert_equal("", row_state(nil, nil))
      assert_equal("status-row-warning", row_state(nil, :warning))
      assert_equal("status-row-error", row_state(:warning, :error, nil))
    end
  end

  describe "#badge_severity" do
    it "expect only badges of problems to have a severity" do
      assert_equal(:error, badge_severity("badge-error"))
      assert_equal(:warning, badge_severity("badge-warning"))
      assert_nil(badge_severity("badge-success"))
      assert_nil(badge_severity("badge-secondary"))
    end
  end

  describe "#process_row_state" do
    it "expect to mark processes that are not running" do
      {
        "initialized" => "",
        "supervising" => "",
        "running" => "",
        "quieting" => "status-row-warning",
        "quiet" => "status-row-warning",
        "stopping" => "status-row-warning",
        "stopped" => "status-row-error"
      }.each { |status, row| assert_equal(row, process_row_state(stub(status: status))) }
    end
  end

  describe "#replication_row_state" do
    it "expect to mark only partitions with a problem" do
      {
        { leader: 1, replicas: [1, 2], isrs: [2, 1] } => "",
        { leader: 1, replicas: [1, 2], isrs: [1] } => "status-row-warning",
        { leader: -1, replicas: [1, 2], isrs: [] } => "status-row-error"
      }.each { |partition, row| assert_equal(row, replication_row_state(partition)) }
    end
  end
end
