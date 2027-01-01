# frozen_string_literal: true

describe_current do
  let(:app) { Karafka::Web::Ui::App }

  before do
    produce(TOPICS[0], Fixtures.consumers_states_file)
  end

  describe "#show" do
    context "when all that is needed is there" do
      before { get "status" }

      it do
        assert_ok
        assert_title("Status")
        assert_body(breadcrumbs)
        refute_body("The initial state of the consumers appears to")

        # Enhanced assertions based on actual status page content
        assert_body("Data Type")
        assert_body("Topic Name")

        # Version badges should be present
        assert_body("karafka #{Karafka::VERSION}")
        assert_body("karafka-web #{Karafka::Web::VERSION}")
        assert_body("badge-primary")

        # Status should show topic names in data table
        assert_body(topics_config.consumers.states.name)
        assert_body(topics_config.consumers.metrics.name)
        assert_body(topics_config.consumers.reports.name)
        assert_body(topics_config.errors.name)

        # Should show data type labels
        assert_body("Errors")
        assert_body("Consumers reports")
        assert_body("Consumers states")
        assert_body("Consumers metrics")

        # Should show alert boxes
        assert_body("Components info")
        assert_body("Routing topics presence")
        assert_body("alert-box-info")
        assert_body("alert-box-warning")
      end
    end

    context "when topics are missing" do
      before do
        topics_config.consumers.states.name = generate_topic_name
        topics_config.consumers.metrics.name = generate_topic_name
        topics_config.consumers.reports.name = generate_topic_name
        topics_config.errors.name = generate_topic_name

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)

        # Enhanced assertions - missing topics should still show the table structure
        assert_body("Data Type")
        assert_body("Topic Name")
        assert_body("Consumers states")
        assert_body("Consumers metrics")
        assert_body("Consumers reports")
        assert_body("Errors")

        # Version info should still be present
        assert_body("karafka #{Karafka::VERSION}")
        assert_body("badge-primary")

        # Alert boxes should still be present
        assert_body("Components info")
        assert_body("alert-box-info")

        assert_body("Halted")
        assert_body("Not checked: <strong>Web UI topics presence</strong> must pass first.")
        refute_body("Not checked: <strong>Partitions count</strong>")
        assert_body("bundle exec karafka-web migrate")
      end
    end

    context "when replication factor is less than 2 in production" do
      before do
        Karafka.env.stubs(:production?).returns(true)
        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Please ensure all those topics have a replication")
        assert_body("alert-box-warning")

        # Enhanced assertions - production warnings should have alert structure
        assert_body("alert-box-header")

        # Basic structure should still be there
        assert_body("Data Type")
        assert_body("Topic Name")
        assert_body("Components info")
        assert_body("badge-primary")
      end
    end

    context "when replication factor is less than 2 in non-production" do
      before { get "status" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body("Please ensure all those topics have a replication")
      end
    end

    context "when consumers states topic received corrupted data" do
      let(:states_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        # Corrupted on purpose
        produce(states_topic, "{")

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("The initial state of the consumers appears to")
      end
    end

    context "when consumers metrics topic received corrupted data" do
      let(:metrics_topic) { create_topic }

      before do
        topics_config.consumers.metrics.name = metrics_topic
        produce(metrics_topic, "{")

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("The initial state of the consumers metrics appears to")
      end
    end

    context "when accessing with query parameters" do
      before { get "status?debug=true&refresh=1" }

      it "ignores query parameters and shows normal status" do
        assert_ok
        assert_body(breadcrumbs)
      end
    end

    context "when cache clearing behavior" do
      before do
        # Make two requests to verify cache clearing
        get "status"
        get "status"
      end

      it "always shows fresh status" do
        assert_ok
      end
    end

    context "when displaying version information" do
      before { get "status" }

      it "shows Karafka and Web UI versions" do
        assert_ok
        assert_body(Karafka::VERSION)
        assert_body(Karafka::Web::VERSION)
      end
    end

    context "when Web UI is not enabled in karafka.rb" do
      before do
        Karafka::Web.config.stubs(:group_id).returns("non_existent_group")
        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Karafka Web-UI is not part of your")
        assert_body("alert-box-error")
      end
    end

    context "when connection to Kafka fails" do
      before do
        Karafka::Web::Ui::Models::Cluster::Info.stubs(:fetch).raises(Rdkafka::RdkafkaError.new(0))

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Web UI was not able to establish a connection")
        assert_body("alert-box-error")
      end
    end

    context "when states topic has wrong number of partitions" do
      let(:states_topic) { create_topic(partitions: 5) }

      before do
        topics_config.consumers.states.name = states_topic
        produce(states_topic, Fixtures.consumers_states_file)

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("need to be configured with")
        assert_body("exactly")
        assert_body("one partition")
      end
    end

    context "when no live processes are reporting" do
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        # Create state with no processes
        parsed_state = JSON.parse(Fixtures.consumers_states_file)
        parsed_state["processes"] = {}
        parsed_state["stats"]["processes"] = 0

        produce(states_topic, parsed_state.to_json)
        produce(metrics_topic, Fixtures.consumers_metrics_file)

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("There are no Karafka consumer processes actively reporting")
      end
    end

    context "when some routed topics are missing from Kafka cluster" do
      let(:non_existing_topic) { generate_topic_name }
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file)
        produce(metrics_topic, Fixtures.consumers_metrics_file)

        parsed = JSON.parse(Fixtures.consumers_reports_file)
        cg = parsed["consumer_groups"]["example_app6_app"]["subscription_groups"]["c4ca4238a0b9_0"]
        cg["topics"][reports_topic] = cg["topics"]["default"]
        cg["topics"][reports_topic]["name"] = reports_topic

        produce(reports_topic, parsed.to_json)

        topic_name = non_existing_topic

        draw_routes do
          consumer_group "user_group" do
            topic topic_name do
              consumer Karafka::BaseConsumer
            end
          end
        end

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("were not located in the Kafka cluster")
        assert_body(non_existing_topic)
        assert_body("alert-box-warning")
      end
    end

    context "when pro subscription is not active" do
      before do
        Karafka.stubs(:pro?).returns(false)
        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Karafka Pro subscription")
        assert_body("alert-box-warning")
      end
    end

    context "when the Web UI reports through a transactional app producer" do
      before do
        Karafka.stubs(:producer).returns(PRODUCERS.transactional)
        get "status"
      end

      it do
        assert_ok
        assert_body("Web UI producer")
        assert_body("reports through your transactional <code>Karafka.producer</code>")
        assert_body("#using-a-custom-web-ui-producer")
      end
    end

    context "when the Web UI reports through an idempotent app producer" do
      let(:idempotent_producer) do
        WaterDrop::Producer.new do |p_config|
          p_config.kafka = Karafka::Setup::AttributesMap.producer(Karafka::App.config.kafka.dup)
          p_config.kafka[:"enable.idempotence"] = true
          p_config.logger = Karafka::App.config.logger
        end
      end

      before do
        Karafka.stubs(:producer).returns(idempotent_producer)
        get "status"
      end

      after { idempotent_producer.close }

      it do
        assert_ok
        assert_body("reports through your idempotent <code>Karafka.producer</code>")
        assert_body("#using-a-custom-web-ui-producer")
      end
    end

    context "when a custom Web UI producer is configured" do
      before do
        Karafka.stubs(:producer).returns(PRODUCERS.transactional)
        Karafka::Web.config.stubs(:producer).returns(PRODUCERS.regular)
        get "status"
      end

      it do
        assert_ok
        assert_body("Web UI producer")
        refute_body("#using-a-custom-web-ui-producer")
      end
    end

    context "when consumers reports data is corrupted" do
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file)
        produce(metrics_topic, Fixtures.consumers_metrics_file)
        produce(reports_topic, "{")

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        # Corrupted reports data leads to failure in consumers_reports check
        assert_body("alert-box-error")
      end
    end

    context "when consumers reports were rejected at ingest" do
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        parsed_state = JSON.parse(Fixtures.consumers_states_file)
        parsed_state["rejected_reports"] = [
          {
            "process_id" => "rejected-process:1:1",
            "offset" => 17,
            "errors" => { "process.status" => "must be present" },
            "errors_count" => 25,
            "rejected_at" => Time.now.to_f
          },
          {
            # A report whose process id could not be read stores a null one
            "process_id" => nil,
            "offset" => 18,
            "errors" => { "schema_version" => "must be valid" },
            "errors_count" => 1,
            "rejected_at" => Time.now.to_f
          }
        ]

        produce(states_topic, parsed_state.to_json)
        produce(metrics_topic, Fixtures.consumers_metrics_file)

        parsed = JSON.parse(Fixtures.consumers_reports_file)
        cg = parsed["consumer_groups"]["example_app6_app"]["subscription_groups"]["c4ca4238a0b9_0"]
        cg["topics"][reports_topic] = cg["topics"]["default"]
        cg["topics"][reports_topic]["name"] = reports_topic

        produce(reports_topic, parsed.to_json)

        get "status"
      end

      it do
        assert_ok
        assert_body("Consumers reports validity")
        assert_body("Some consumers reports were rejected")
        assert_body("rejected-process:1:1")
        assert_body("<td>17</td>")
        assert_body(%(title="The report has no readable process id">N/A</span>))
        assert_body("<td>18</td>")
        assert_body("process.status")
        assert_body("must be present")
        assert_body("and 24 more")
      end
    end

    context "when consumers reports schema state is incompatible" do
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        # Create state with incompatible schema
        parsed_state = JSON.parse(Fixtures.consumers_states_file)
        parsed_state["schema_state"] = "incompatible"

        produce(states_topic, parsed_state.to_json)
        produce(metrics_topic, Fixtures.consumers_metrics_file)

        parsed = JSON.parse(Fixtures.consumers_reports_file)
        cg = parsed["consumer_groups"]["example_app6_app"]["subscription_groups"]["c4ca4238a0b9_0"]
        cg["topics"][reports_topic] = cg["topics"]["default"]
        cg["topics"][reports_topic]["name"] = reports_topic

        produce(reports_topic, parsed.to_json)

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Incompatible consumer reports detected")
        assert_body("alert-box-error")
      end

      it "halts the checks that depend on it" do
        halted = "Not checked: <strong>Consumers reports schema compatibility</strong> must pass"

        assert_equal(1, body.scan(halted).size)
        assert_match(
          %r{<span>\s*Consumers reports validity\s*</span>(?:(?!alert-box ).)*#{halted}}m,
          body
        )
      end
    end

    context "when consumers have incompatible schema versions" do
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file)
        produce(metrics_topic, Fixtures.consumers_metrics_file)

        # Create report with incompatible schema version. It must stay a well formed version:
        # a malformed one is rejected at ingest and never listed at all
        parsed = JSON.parse(Fixtures.consumers_reports_file)
        parsed["schema_version"] = "1.7.0"
        cg = parsed["consumer_groups"]["example_app6_app"]["subscription_groups"]["c4ca4238a0b9_0"]
        cg["topics"][reports_topic] = cg["topics"]["default"]
        cg["topics"][reports_topic]["name"] = reports_topic

        produce(reports_topic, parsed.to_json)

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Some consumers are using schema versions")
        assert_body("alert-box-warning")
      end
    end

    context "when consumers send reports in an older schema shape" do
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file)
        produce(metrics_topic, Fixtures.consumers_metrics_file)

        report = Fixtures.consumers_reports_json("v1.4.0")
        report[:dispatched_at] = Time.now.to_f

        produce(reports_topic, report.to_json)

        get "status"
      end

      it do
        assert_ok
        assert_body("Some consumers are using schema versions")
        assert_body("alert-box-warning")
        refute_body("no Karafka consumer processes actively reporting")
      end
    end

    context "when materializing lag is too high" do
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        # Create state with old dispatched_at to simulate lag
        parsed_state = JSON.parse(Fixtures.consumers_states_file)
        parsed_state["dispatched_at"] = Time.now.to_f - 30

        produce(states_topic, parsed_state.to_json)
        produce(metrics_topic, Fixtures.consumers_metrics_file)

        parsed = JSON.parse(Fixtures.consumers_reports_file)
        cg = parsed["consumer_groups"]["example_app6_app"]["subscription_groups"]["c4ca4238a0b9_0"]
        cg["topics"][reports_topic] = cg["topics"]["default"]
        cg["topics"][reports_topic]["name"] = reports_topic

        produce(reports_topic, parsed.to_json)

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("significant lag in materializing")
        assert_body("alert-box-error")
      end
    end

    context "when state calculation is not subscribed" do
      let(:states_topic) { create_topic }
      let(:metrics_topic) { create_topic }
      let(:reports_topic) { create_topic }

      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.metrics.name = metrics_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file)
        produce(metrics_topic, Fixtures.consumers_metrics_file)
        # Reports topic exists but process is not subscribed to it
        produce(reports_topic, Fixtures.consumers_reports_file)

        get "status"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("is subscribed to handle")
      end
    end
  end
end
