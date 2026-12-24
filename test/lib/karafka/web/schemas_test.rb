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

      # A migration with `versions_until` above the current version would also run on data that is
      # already in the current version
      it { assert(migrations.none? { |migration_class| migration_class.applicable?(version) }) }
    end
  end
end
