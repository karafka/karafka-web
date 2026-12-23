# frozen_string_literal: true

describe_current do
  let(:config) { Karafka::Web.config }

  describe "#internal_topics?" do
    it "expect the boot config value" do
      assert_equal(config.ui.visibility.internal_topics, described_class.internal_topics?)
    end
  end

  describe "#active_topics_cluster_lags_only?" do
    it "expect the boot config value" do
      assert_equal(
        config.ui.visibility.active_topics_cluster_lags_only,
        described_class.active_topics_cluster_lags_only?
      )
    end
  end

  describe "#per_page" do
    it "expect the boot config value" do
      assert_equal(config.ui.per_page, described_class.per_page)
    end
  end

  describe "#lso_threshold" do
    it "expect the boot config value" do
      assert_equal(config.ui.lso_threshold, described_class.lso_threshold)
    end
  end

  describe "#max_visible_payload_size" do
    it "expect the boot config value" do
      assert_equal(config.ui.max_visible_payload_size, described_class.max_visible_payload_size)
    end
  end
end
