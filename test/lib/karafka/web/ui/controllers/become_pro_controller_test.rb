# frozen_string_literal: true

describe_current do
  let(:app) { Karafka::Web::Ui::App }

  describe "#show" do
    before { get "health/overview" }

    it do
      assert_equal(402, response.status)
      assert_body("This feature is available only to")
    end
  end

  describe "#show for the consumer groups paths" do
    %w[
      consumer_groups
      consumer_groups/my-group
      consumer_groups/my-group/overview
    ].each do |path|
      context "when visiting #{path}" do
        before { get path }

        it do
          assert_equal(402, response.status)
          assert_body("This feature is available only to")
        end
      end
    end
  end
end
