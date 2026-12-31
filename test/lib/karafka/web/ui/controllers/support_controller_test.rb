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
    let(:unfolded_groups) do
      body.scan(/<details\s+data-nav-group="(\w+)"([^>]*)>/).filter_map do |title, attributes|
        title if attributes.match?(/\bopen\b/)
      end
    end

    before { get "support" }

    it "expect to group the items into sections with the Pro ones gated" do
      assert_ok
      assert_body('<span class="sidebar-nav-item-label">Applications</span>')
      assert_body('<span class="sidebar-nav-item-label">Kafka</span>')
      assert_body('<span class="sidebar-nav-item-label">Messages</span>')
      assert_body('<span class="sidebar-nav-item-label">Groups</span>')
      assert_body('<span class="sidebar-nav-item-label">Recurring Tasks</span>')
      assert_body('<span class="sidebar-nav-item-label">Scheduled Messages</span>')
      refute_body(">Cron<")
      refute_body(">Schedules<")
      refute_body('href="/consumer_groups"')
    end

    it "expect to render all the groups unfolded" do
      assert_equal(%w[Applications Kafka Messages], unfolded_groups)
    end

    context "when some groups were folded" do
      before do
        set_cookie "karafka_nav_folded=Applications%2CMessages"
        get "support"
      end

      it { assert_equal(%w[Kafka], unfolded_groups) }
    end

    context "when the folded groups cookie is malformed" do
      before do
        set_cookie "karafka_nav_folded=%FF%2CKafka"
        get "support"
      end

      it "expect to ignore what is not a group" do
        assert_ok
        assert_equal(%w[Applications Messages], unfolded_groups)
      end
    end
  end
end
