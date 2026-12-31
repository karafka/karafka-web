# frozen_string_literal: true

describe_current do
  let(:app) { Karafka::Web::Ui::App }

  describe "#show" do
    before { get "ux" }

    it do
      assert_ok
      assert_body(breadcrumbs)
      assert_body(%(title="Details"))
      assert_body("status-row-warning")
      assert_body("status-row-error")
    end
  end
end
