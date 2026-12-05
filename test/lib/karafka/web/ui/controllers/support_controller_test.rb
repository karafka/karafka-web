# frozen_string_literal: true

describe_current do
  let(:app) { Karafka::Web::Ui::App }

  describe "#show" do
    before { get "support" }

    it do
      assert_ok
      assert_body(breadcrumbs)
      assert_body("Karafka Pro")
    end
  end

  describe "navigation" do
    before { get "support" }

    it "expect to group the items into sections with the Pro ones gated" do
      assert_ok
      assert_body('<li class="sidebar-nav-section">Applications</li>')
      assert_body('<li class="sidebar-nav-section">Kafka</li>')
      assert_body('<li class="sidebar-nav-section">Messages</li>')
      assert_body('<span class="sidebar-nav-item-label">Groups</span>')
      assert_body('<span class="sidebar-nav-item-label">Recurring Tasks</span>')
      assert_body('<span class="sidebar-nav-item-label">Scheduled Messages</span>')
      refute_body(">Cron<")
      refute_body(">Schedules<")
      refute_body('href="/consumer_groups"')
    end
  end
end
