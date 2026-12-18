# frozen_string_literal: true

describe_current do
  {
    consumers_reports: described_class::CONSUMERS_REPORTS_VERSION,
    consumers_states: described_class::CONSUMERS_STATES_VERSION,
    consumers_metrics: described_class::CONSUMERS_METRICS_VERSION
  }.each do |type, version|
    context "when about #{type}" do
      let(:migrations) do
        described_class::Migrations::Base
          .sorted_descendants
          .select { |migration_class| migration_class.type == type }
      end

      it { refute_empty(migrations) }

      # The current version must sit at or past the end of every migration of its type, so a new
      # migration never ships without a matching version bump
      it { assert(migrations.none? { |migration_class| migration_class.applicable?(version) }) }
    end
  end
end
