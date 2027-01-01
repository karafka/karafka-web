# Karafka Web Changelog

## 1.1.0 (Unreleased)
- **[EOL]** Drop Ruby 3.2 support; require Ruby 3.3+.
- **[Feature]** Add a **Publish message** capability to the Explorer (Pro) to produce new messages with an optional key, headers and a typed, uploaded or tombstone payload. Gated by the new `#publish?` policy, enabled by default (#956).
- **[Feature]** Add a **Delete messages up to this offset** action to the Explorer message view (Pro), with a confirmation showing the offset range that goes. Gated by the new `#delete_records?` policy, denied by default. Requires karafka `2.6.2`.
- **[Feature]** Aggregate the Health views per topic with drill-down to partitions, so they stay usable at scale. Thresholds are configurable under `config.ui.health.lags` (#112).
- **[Feature]** Add a **Delete Offsets** action (Pro) to the consumer group Topics page that deletes a consumer group's committed offsets for a topic. Gated by the new `ui.policies.consumer_groups` `#delete_offsets?` policy, denied by default. Requires karafka `2.6.2`.
- **[Feature]** Add a read-only Cluster **ACLs** tab (Pro) listing the ACL rules of the cluster with filtering and sorting by resource, pattern, principal, host, operation and permission.
- [Enhancement] Add a **Consumer Groups** view (Pro) under **Groups** listing every consumer group in the cluster with its state, also untracked ones, with overview, members (Karafka process links, KIP-848 target assignments), topics (lags, offsets deletion) and committed offsets pages.
- [Enhancement] Report the group member id of each subscription group and list it on a new consumer **Memberships** tab (Pro), one row per subscription group with its consumer group, member id, static membership id and state. Bumps the consumers reports schema to `1.8.0` and migrates older reports.
- [Enhancement] Show the source of each config value (dynamic topic, dynamic broker, static broker, default, ...) on the topic and broker configuration pages (Pro). Requires karafka `2.6.2`.
- [Enhancement] Show the Explorer publish, republish, download, export and delete actions disabled, with the reason in their title, when a policy denies them or the payload cannot be exported, instead of hiding them.
- [Enhancement] Explain every disabled action button (topics management, commanding, read-only configs, recurring tasks, process state) with the reason in its title, which a disabled button could not show before.
- [Enhancement] Keep every navigation and row action that cannot be used visible but disabled, with the reason in its title, instead of hiding it (e.g. Resume when nothing is paused, or the Consumers Controls and Commands tabs when commanding is off). Disabled tabs no longer link to a forbidden page.
- [Enhancement] Show the time and timestamp selectors on the Errors partition view, and scope its search to the partition, as in the Explorer.
- [Enhancement] Show a notice on the OSS Errors page when the errors topic has more than one partition, with the partition count, as it lists only partition 0.
- [Enhancement] Show the delivery outcome (persisted, possibly persisted or not persisted), latency and broker of failed producer deliveries in the error details, so it is clear whether a retry may duplicate the message. Requires karafka-rdkafka `0.31.0` or newer.
- [Enhancement] Produce scheduled-message cancellations with `acks: 1` so the broker confirms receipt.
- [Enhancement] Produce consumer commanding requests with `acks: 1` so the broker confirms receipt, and add a `Karafka::Web.producers` facade (#1241).
- [Enhancement] After republishing, redirect to the partition that received the copy (#1239).
- [Enhancement] Add `Karafka::Web.producer.acked`, an `acks: 1` producer variant, so user-initiated produces report the assigned offset (#956).
- [Enhancement] Add a per-broker partition **Distribution** view to the Cluster section (Pro) that flags over and under-loaded brokers (#962).
- [Enhancement] Read the Pro commands and scheduled-messages topics with the same Web UI kafka settings as the rest of the UI.
- [Enhancement] Tighten compaction on the `karafka_consumers_states` and `karafka_consumers_metrics` topics so superseded versions are removed sooner.
- [Enhancement] Skip the consumer commanding partition and topic checks in each fetch loop when no command is pending, avoiding a full assignment scan per loop (Pro).
- [Enhancement] Lower the overhead of tracking worker utilization. Each job's processing time now leaves the 60 s window up to one second earlier, so the reported utilization may be slightly lower (about 1.7% under steady load).
- [Enhancement] Link the Health lag counters worst-first: the Dashboard "Total lag" opens the Health topics sorted by lag, and each topic's "Max lag" shows the hot partition id and opens its partitions sorted by lag (Pro).
- [Enhancement] Show an informational Status page check when the Web UI reports through an idempotent or transactional `Karafka.producer` shared with the application, with a link to configuring a custom Web UI producer.
- [Enhancement] Speed up Web UI sorting on large data, most of all when sorting on an attribute the rows do not have.
- [Enhancement] Show error and thread backtraces as plain text instead of JSON-highlighted, with gem and Ruby frames muted so the application frames stand out.
- [Enhancement] Collapse the directory prefix shared by the absolute application paths of error and thread backtraces behind an ellipsis, with a toggle to show the full paths.
- [Enhancement] Link the Origin badge on the Pro Errors list to the Explorer: to the last offset of the failed batch when known, else to the partition, else to the topic.
- [Enhancement] Validate the Explorer republish form before producing: the target topic must exist, the target partition must be in range and the payload must suit the target topic's deserializer (skippable). Errors re-render the form (Pro) (#1244).
- [Enhancement] Read the watermark offsets of all the partitions shown on a Pro Explorer topic or Errors page in one admin call instead of one per partition.
- [Enhancement] Cache the errors topic partition count used for the errors count estimate, instead of fetching topic metadata on every Dashboard and consumers page view (#1458).
- [Enhancement] Name `bundle exec karafka-web migrate` as the fix on the Status page when Web UI topics or the Pro commands topic are missing, so the page tells how to create them.
- [Enhancement] Speed up the Explorer and scheduled-messages listings by no longer measuring allocations for each row, so their render time no longer grows with the size of the process heap (Pro).
- [Enhancement] Refresh the look of the Web UI, based on the daisyUI themes and the CoiPond design: a neutral light and dark palette, a bordered main panel with the breadcrumbs and controls in a top bar, a slimmer navigation, lighter tables, tinted badges, alerts and buttons, and more readable text. Charts, code blocks and the date picker follow the theme.
- [Enhancement] Use the Ubuntu Sans font, shipped with the gem, so the Web UI looks the same on every system.
- [Enhancement] Keep the navigation icons in place when it collapses, expands or is hovered, collapse it right on the click and keep its scroll position between pages.
- [Enhancement] Show throughput, lag, load and resources next to each other on the Dashboard, each with its charts behind tabs, instead of two charts across the whole page.
- [Enhancement] Show only the topics with the highest lag, longest LSO freezes and biggest growth on the Dashboard charts (Pro), so they stay readable with hundreds of topics.
- [Enhancement] Add search and sorting to the consumer **Memberships** tab (Pro).
- [Enhancement] Mark table rows that need attention in one way everywhere: with an amber or red line at their left edge. Cover also paused partitions on the consumer **Subscriptions** tab, consumer **Memberships**, the list of consumer groups, broker partitions, the replication tables and partitions without data.
- [Enhancement] Use one style for the page titles: lists have the same name as in the navigation, such as "Consumer Groups", and forms start with the action, such as "Delete Topic" and not "Removal Confirmation".
- [Enhancement] Name the thing on the page in the titles of the **Cluster** tabs, the recurring tasks and the errors, instead of only "Cluster", "Logs" or "Partition 0".
- [Enhancement] Rename the recurring tasks **Schedules** tab to **Schedule** and title the scheduled messages page "Scheduled Messages", so the two are not mixed up (Pro).
- [Enhancement] Move the **Resume All** and **Pause All** topic buttons of the Health **Overview** from the table header to above the table, like on the other pages (Pro).
- [Enhancement] Add a button that opens the partition in the Explorer to the Health **Overview** and the consumer **Subscriptions** tab (Pro).
- [Enhancement] Use the same colors for the same actions: resuming a partition is green like resuming a topic, and the seek command badge is blue like its button (Pro).
- [Enhancement] Separate the thousands of lags, message counts and memory with a space everywhere. Offsets and ids stay as they are, so they can be copied.
- [Enhancement] Keep the **Options** column of tables visible when a table is wider than the page.
- [Enhancement] Show the same details icon button in all the tables with rows that lead to another page. Many of them, such as consumers, jobs, brokers, partitions, consumer groups and Health topics (Pro), had only a link on a name or a number.
- [Change] Use the row line instead of a background for the LSO risk and do not mark disabled recurring tasks as a problem.
- [Fix] Show the lag and the stored offset of partitions without a committed offset as N/A and not as `-1` in the per-topic **Cluster Lags** and the consumer group **Committed Offsets** (Pro).
- [Fix] Do not list the same line twice in the charts tooltips.
- [Enhancement] Add a **Trends** tab to the Health topic pages (Pro) with the lag, messages produced and consumed per second, pace and LSO freezes of the topic over time and an estimate of when it catches up.
- [Change] Rename the light theme from `corporate` to `light`, as it now builds on the daisyUI `light` theme. A stored theme choice keeps working. Custom CSS that targets `[data-theme="corporate"]` needs to target `[data-theme="light"]`.
- [Change] Move the Pro Dead Letter Queue Topics view from `/dlq` to `/dead_letter_queues`. Old `/dlq` links redirect to the new path. Label its navigation item `DLQ`.
- [Change] Rename the `config.ui.dlq_patterns` setting to `config.ui.dead_letter_queue_patterns`. `config.ui.dlq_patterns` stays as an alias.
- [Change] Contract validation error messages now use the `must be ...` wording instead of `needs to be ...`, with shared `must be present` and `must be true or false` texts.
- [Change] Group the sidebar into **Applications**, **Kafka** and **Messages** sections that fold and stay as left, with Status and Support last, and add a **Groups** item (Pro) for the consumer groups view. Rename "Cron" to "Recurring Tasks" and "Schedules" to "Scheduled Messages".
- [Maintenance] Update the vendored `AirDatepicker` CSS to `3.6.0` to match the JS.
- [Maintenance] Stop the release when gem signing fails, instead of publishing the gem without a Sigstore attestation.
- [Maintenance] Package only the runtime files (`lib/`, `config/`, `bin/karafka-web`, `CHANGELOG.md`, `LICENSE` and `README.md`) in the gem to reduce the package size.
- [Fix] Stop `karafka server` with the Web UI from crashing at boot, and Web UI pages from failing, with `unknown keyword: quirks_mode` on Rails 7.2.0-7.2.3 or 8.0 with the json gem 3.
- [Fix] Export Explorer message payloads (Pro) with `Time` as ISO 8601 and `NaN`/`Infinity` as `null`, so the JSON export is the same with and without Rails and no longer fails on such payloads.
- [Fix] Open the Explorer search form (Pro) with its errors after a search with invalid criteria, as before the move to Tailwind, instead of leaving it closed.
- [Fix] Stop the first page visit after each full page load from stalling for 2 seconds while Turbo waited for a code highlighting stylesheet to load.
- [Fix] Apply the stored or system theme before the page renders instead of after it loads, so pages no longer flash in the light theme first.
- [Fix] Stop every page visit from keeping the previous page in browser memory, through the theme manager color scheme listener and the charts that were never destroyed. Long open Web UI tabs could grow and slow the browser down.
- [Fix] Link the single message pagination (Explorer, Errors) to the other message directly instead of through a redirect, which made Turbo render the page twice. Disabled pagination buttons link to the current page.
- [Fix] Apply the stored state of toggled sections (message metadata and utilization, backtrace paths, collapsed navigation) before Turbo renders a page, so they no longer show up in their default state first.
- [Fix] Keep the icon of an active action button readable on hover in the dark theme.
- [Fix] Link the Running breadcrumb of a consumer jobs page (Pro) to the running jobs instead of the pending ones.
- [Fix] Follow system dark and light mode changes until a theme is picked. The theme applied on each page load was stored as if picked, so the Web UI stopped following the system after the first visit.
- [Fix] Style links inside Status and other alert boxes so they stand out from the surrounding text instead of showing only on hover.
- [Fix] Log consumers reporter dispatch failures instead of crashing the process when `produce_many_sync` times out (#1336).
- [Fix] Sort Hash elements by key value even when the key name matches a `Hash` method.
- [Fix] Reject a new partition count that is not greater than the current one with a form error instead of a broker error (Pro).
- [Fix] Enrich each subscription group only once per consumer report.
- [Fix] Reject seek offsets and pause durations that are not whole numbers or overflow librdkafka limits with an error message, so the running consumer gets no command and no longer crashes on an overflow (Pro) (#1241).
- [Fix] Return 403 for partition and topic commanding requests when commanding is disabled.
- [Fix] Render tombstone messages on Web UI topics as a placeholder instead of failing the view.
- [Fix] Render foreign or malformed messages in the Errors views as a placeholder instead of failing the view (#1243).
- [Fix] Raise the `retention.ms` floor on the compacted consumer states and metrics topics to 1 month, so brokers that apply retention to compacted topics (e.g. Redpanda) keep the latest record.
- [Fix] Stop live polling from overwriting an unsubmitted search or filter input.
- [Fix] Report malformed partition count, replication factor and repartition values as form errors instead of truncating them.
- [Fix] Show admin client configuration errors in the topic creation and configuration forms instead of returning a 500.
- [Fix] Reject topic names Kafka does not accept (over 249 characters, characters other than letters, digits, `.`, `_` and `-`, or `.` / `..`) in the topic creation form with a form error instead of a broker error (Pro).
- [Fix] Reject a `config.ui.health.lags.skew_threshold` of `1` or less.
- [Fix] Correct the republish form label for the source-headers checkbox (Pro).
- [Fix] Hide internal topics from the per-topic config, distribution and removal pages when `internal_topics` visibility is off (Pro).
- [Fix] Refresh the Health topic partition count after a repartition.
- [Fix] Compare schema versions as semantic versions when running migrations.
- [Fix] Rebuild the Web UI producer variants after a fork.
- [Fix] Log producer tracking errors through the Karafka logger instead of printing them to stdout.
- [Fix] Flag Health lag skew against the average of a topic's other partitions, so small topics can be flagged too. This is more sensitive at the same `skew_threshold` (Pro).
- [Fix] Return 404 for unknown recurring tasks on trigger, enable and disable (Pro).
- [Fix] Stop the Explorer search "latest" start offset from collapsing to the beginning of the topic (Pro).
- [Fix] Return no results for an Explorer search scoped only to partitions that don't exist, instead of searching partition `0` (Pro).
- [Fix] Report the Health per-topic lag trend as N/A instead of `0` when a topic has no measurable partitions, so sorting by Trend no longer intermixes no-data topics with real zero trends (Pro).
- [Fix] List partitions in numeric id order in the Health cluster-lag drill-down.
- [Fix] Write the initial consumers states with `acks: 1` and retry the install/migrate data migration a few times when the just-written states are not yet readable, instead of aborting with `MissingConsumersMetricsError`.
- [Fix] Read the Web UI templates as UTF-8, so a C/POSIX locale (`LANG=C`) cannot make pages with non-ASCII characters return 500.
- [Fix] Stop the Dashboard current stats (processes, workers and others) from dropping for one flush after the Web UI's own consumer group rebalances.
- [Fix] Do not flush partial current stats when a Web UI processing consumer shuts down within one tracking interval of taking over the reports.
- [Fix] Sort the Health topic overview by process when the "Process ID" header is used, instead of by partition id (Pro).
- [Fix] Detect the OS from `RbConfig::CONFIG["host_os"]` instead of `RUBY_PLATFORM`, so Karafka Web loads on JRuby and reports its OS metrics (#847).
- [Fix] Require karafka-core `>= 2.6.6`, whose thread-safe tags stop a JRuby crash when the reporter serializes tags.
- [Fix] Republish the raw key and headers of the source message, like its payload, so custom key or headers deserializers no longer change the copy or fail the republish with a 500 (Pro).
- [Fix] Keep a dedicated Web UI producer (e.g. a non-idempotent one) in `karafka swarm` nodes instead of replacing it with the app producer.
- [Fix] Fix the "Configuraton" typo in the topic configuration page title (Pro).
- [Fix] Show the "Cluster" page title on the Cluster Replication page.
- [Fix] Do not live-poll the topic, messages and offsets deletion confirmation pages, so a rejected deletion error is not replaced by a refresh a few seconds later.
- [Fix] Center single buttons in table "Options" columns, so they no longer sit closer to the right cell edge than to the left one. Columns with different button counts per row stay right-aligned.
- [Fix] Center the "Options" label of table headers like the other headers, also when the buttons below it are right-aligned.
- [Fix] Return 404 for a topic name Kafka cannot have (over 249 characters, characters other than letters, digits, `.`, `_` and `-`, or `.` / `..`) in topic, Explorer and scheduled messages URLs. A name over 512 characters crashed the process on karafka-rdkafka `0.32.2` and older.
- [Fix] End error messages cut on the Errors list with an ellipsis and show the full message in their title.
- [Fix] Escape shortened values (process IDs, command arguments) and their title, which rendered as raw HTML.
- [Fix] Do not crash the Routing, DLQ and Explorer message (show and export) pages (Pro) when the routing defines a share group. The Routing page lists share group topics with a `share` type badge.
- [Fix] Do not count consumer reports again in the Web UI totals (messages, errors, retries, etc.) when the Web UI consumer consumes them again after a restart or rebalance that happened after the state was stored.
- [Fix] Reject an empty value in the topic configuration form with a form error instead of sending it to the broker (Pro) (#1241).
- [Fix] Encode the consumer group id in the topic and partition pause, resume and offset links (Pro), so a group id with `/`, `?`, `#`, a space or other special characters no longer breaks them.
- [Fix] Escape the content of Web UI badges, the error process ID on the Errors pages and the error, process and job tags, which rendered as raw HTML.
- [Fix] Show Health cluster lags of topics outside the Web UI routing that a routed consumer group has committed offsets for when `ui.visibility.active_topics_cluster_lags_only` is `false`. Requires karafka `2.6.2`.
- [Fix] Escape command fields in the commands metadata views.
- [Fix] Show the source key on the Explorer republish page as `[Filtered]` when the messages policy `#key?` denies it, as on the message page (Pro).
- [Fix] Do not link a partition of -1 or its offsets to the Explorer in the Pro error details (#1459).
- [Fix] Show the `Halted` label again on Status page checks that did not run, and name the failed check they wait for.
- [Fix] Show the incompatible command page instead of an error when a commands topic message has an unknown type (Pro).
- [Fix] Show the incompatible command row instead of an error on the commands index when a commands topic message has an unknown type (Pro).
- [Fix] Show the Status page routing topics presence warning even when nothing reports to the Web UI.
- [Fix] Report a validation error instead of raising `KeyError` when two Explorer search matchers have the same name (Pro).
- [Fix] Show the incompatible command row and page instead of an error when a commands topic message is a tombstone, a non-hash payload or has keys the views cannot read (Pro).
- [Fix] Accept partition and topic commands only in processes that own the partition or topic in the command's consumer group, so other processes no longer show them as accepted and later as `rebalance_rejected` or with no result (Pro).
- [Fix] Stop the Status page and the Health, pause and offset pages (Pro) from failing with a 500 when a consumer group starts or stops reporting while the page loads.
- [Fix] Remove the non-functional sort link from the LSO column on the consumer subscriptions page (Pro).
- [Fix] Skip a commands topic request whose payload is a tombstone, does not deserialize or is not a hash, or whose `matchers` is not a hash, instead of raising on it, so such a message no longer stalls command handling in the process (Pro).
- [Fix] Report a validation error instead of raising `NoMethodError` when an Explorer search matcher is not a class (Pro).
- [Fix] Show the incompatible command row and page instead of an error when a commands topic message cannot be deserialized, like invalid JSON or a corrupt zlib body (Pro).
- [Fix] Show the lag trend of a partition as `0` instead of a jump by about its whole lag when its lag was not known in the previous report, also in the Health topic trend (Pro).
- [Fix] Keep showing the processes that still report when the process materializing the Web UI state dies without a shutdown, instead of none until another process takes over.
- [Fix] Keep the allocation counts in the Utilization section of the Explorer message page available when karafka-rdkafka does not load the `objspace` library (Pro).
- [Fix] Make all the data of a topic with more than 25 partitions reachable by the Explorer topic view page links, stop reporting such a topic as empty when only some of its partitions are, and show the newest message of all the partitions in its recent view (Pro).
- [Fix] Do not show a message on two pages of the Explorer topic view when a page ends on a transaction marker or a compacted offset (Pro).
- [Fix] Skip partitions that end before the requested offset in the Explorer search from an offset, instead of searching them from the beginning (Pro).
- [Fix] Do not skip the rest of a partition in the Explorer search from an offset or a timestamp after a message with a timestamp from the future. Such a search covers messages written before it started (Pro).
- [Fix] Show the nearest page instead of an empty one without navigation when the requested offset in the Explorer, Errors, commands or recurring tasks logs is older or newer than all the available ones.
- [Fix] Show durations just under a minute, an hour or a day in the Explorer search Lookup Range (Pro) in their own unit, so 59.5 seconds no longer reads "0.0 days".
- [Fix] Wait for the broker to acknowledge the states that `karafka-web migrate` writes, so a rejected write stops it with an error and exit code 1. With a custom `acks: 0` producer, commanding, Explorer publishing and scheduled-message cancellations (Pro) are now acknowledged too.
- [Fix] Tint every Health and consumer partition row at LSO risk, instead of filling every second one with the full warning or error color (Pro).

## 1.0.1 (2026-08-24)
- **[Feature]** Add a keyword filtering box to the data-heavy Web UI listings, with a field selector on flat listings (Pro) (#1073).
- [Enhancement] Track producer errors from every WaterDrop producer, not only the Karafka and Web UI ones, without double-counting (#952).
- [Enhancement] Show which listeners and jobs were still active in the error details of a `ForcefulShutdownError` (#979).
- [Enhancement] Show replica and in-sync (ISR) broker ids instead of counts in the cluster and topic replication views, highlighting out-of-sync replicas (#1084).
- [Maintenance] Bump `simplecov` to `1.1.1` and stop parallel test workers from overwriting each other's coverage results (#1214).
- [Maintenance] Split `ApplicationHelper` into focused helper modules.
- [Fix] Force `border-collapse` on the data tables so their 1px cell borders no longer render doubled under daisyUI 5.7.
- [Fix] Make columns with a sort link actually sortable in the cluster replication, Pro broker config and health views.

## 1.0.0 (2026-08-05)
- **[Breaking]** Namespace the commanding pause configuration under `config.commanding.pause`: `config.commanding.pause_timeout` is removed in favor of `config.commanding.pause.timeout`.
- [Enhancement] Link the topic, partition and offset in the Explorer's single-message metadata table to the Explorer, matching the Errors detail view (#1179).
- [Enhancement] Link topics, partitions and offsets in the Errors detail view and Search results metadata to the Explorer (#1179).
- [Enhancement] Make `assert_ok` show the captured exception on a 500 instead of the generic error page body.
- [Enhancement] Remove the "support Karafka Pro" banner from OSS Web UI pages.
- [Enhancement] Declare the Web UI topics with Karafka's standalone `Karafka::App.declaratives.draw` API.
- [Enhancement] Add `Warning.process` block to the test helper to turn Ruby warnings originating from the project code into test failures.
- [Enhancement] Enable all opt-in Ruby warning categories in the test helper.
- [Enhancement] Estimate the errors count with a constant number of Kafka roundtrips instead of one per partition.
- [Enhancement] Allow for zero value in number of workers to support dynamic scaling of Karafka workers.
- [Enhancement] Show the live worker count from `Karafka::Server.workers.size`, reflecting dynamic thread pool scaling.
- [Enhancement] Track `poll_interval` (`max.poll.interval.ms`) per subscription group alongside `poll_age`. Consumer schema version bumped to 1.7.0.
- [Enhancement] Replace token-based CSRF protection with header-based `Sec-Fetch-Site` protection.
- [Enhancement] Include a spec file hash in generated test topic names (`it-{hash}-{uuid}`) for traceability.
- [Enhancement] Add a standardized `empty_state` helper and use it in every empty-list view.
- [Enhancement] Expand the internal `/ux` style-guide page to cover every UI component and add a reusable `ModalOpener` JS component.
- [Enhancement] Add an `assert_ok` test helper that prints the actual status and a body excerpt on failure.
- [Change] Require Karafka `>= 2.6.0.rc2` (was `>= 2.6.0.beta1`), which ships the nested `pause` routing DSL and the removal of the flat per-topic pause setters.
- [Change] Require Roda `>= 3.100` (previously `~> 3.69`).
- [Change] Use Karafka 2.6's group-type-agnostic `#group`/`group_id` accessors to prepare for share groups (KIP-932). Closes #1022.
- [Fix] Land the Explorer time-based lookup on the latest page for a time beyond the last message.
- [Fix] Declare the Web UI consumer topic pause strategy with the nested `pause(...)` routing DSL required by Karafka `2.6`. The custom backoff now applies only on Pro.
- [Fix] Link the committed offset in the global Jobs view to the Explorer (#1179).
- [Fix] Fix precision errors in process eviction timing and average utilization.
- [Fix] Fix intermittent CI-only Pro Explorer spec failures caused by a Ruby object-shape warning.
- [Fix] Harden the `wait_for_offset_visible` test helper to also poll the Web UI's own read path.
- [Fix] Fix two more flaky Pro Explorer `#recent` specs by replacing a fixed `sleep(0.1)` with a `wait_for_message` poll.
- [Fix] Wrap long page titles and breadcrumbs instead of forcing horizontal scrolling.
- [Fix] Stop long, unbreakable flash messages from overflowing their alert box.
- [Fix] Wrap long topic-tile names in the Pro Explorer, DLQ and Topics views and show the full name on hover.
- [Fix] Make the `create_topic` test helper wait until partitions are readable, removing a flaky spec 404.
- [Fix] Stop the array paginator from offering a "Next" link to an empty page when the last page is exactly full.
- [Fix] Compute the dashboard average batch size with float division so it is no longer floored (e.g. 1000 messages over 47 batches now charts as `21.28`, not `21`).
- [Fix] Include `waiting` jobs in the dashboard "Pending" counter.
- [Fix] Remove the `:performance` object-shape warning from `Status::Context`.
- [Fix] Silence the Ruby 3.4 `strict_unused_block` warning on delegated producer calls.
- [Fix] Remove `cgi` as no longer needed.
- [Fix] Exclude `test/` directory from gem releases to reduce package size.
- [Fix] Update LinksValidator regexes to match the new `it-{hash}-{uuid}` test topic names, fixing test-order dependent spec failures.
- [Fix] Fix alerts formatting for the distribution view.
- [Fix] Show the raw payload with a warning instead of a 500 in the Pro Explorer when a JSON payload contains invalid UTF-8.
- [Fix] Return 404 instead of a 500 from the Pro Explorer JSON export when a payload cannot be serialized, and hide the export button for such messages.
- [Fix] Fix a batch of styling inconsistencies found in the #906 audit.
- [Fix] Align the Health, Recurring Tasks and Scheduled Messages tabs and headings with the shared styles (#906).
- [Fix] Replace the last `.row-table` with the standard `.data-table` and remove the unused CSS.
- [Fix] Fix unreadable active outline buttons, such as the dashboard time-range selector, in both themes.
- [Fix] Fix a flaky Pro Explorer spec by replacing the `produce` helper's fixed `sleep(0.1)` with a `wait_for_offset_visible` poll.
- [Fix] Render Pro-gated elements in OSS as disabled buttons with an "Available in Karafka Pro" tooltip instead of navigating to the upsell page. Closes #1106.
- [Fix] Add `rel="noopener noreferrer"` to every `target="_blank"` link, closing a reverse tabnabbing vector.
- [Fix] Fix a flaky Pro Explorer `#recent` spec.

## 0.11.6 (2026-02-01)
- **[Feature]** Pause or resume all partitions of a topic at once across all consumer processes from the Health Overview page (Pro).
- [Enhancement] Speed up the partition command tracker during rebalances on topics with many partitions.
- [Enhancement] Report and display the `group.instance.id` (static membership ID) per subscription group. Consumer schema version bumped to 1.6.0.
- [Enhancement] Show `min.insync.replicas` and fault tolerance warnings on the topic replication page (Pro).
- [Enhancement] Add `.options` CSS class to keep table columns with action buttons at a stable width.
- [Enhancement] Add a commands topic presence status check that warns Pro users when the `karafka_consumers_commands` topic, required for commanding, is missing.
- [Enhancement] Disable "Quiet All" and "Stop All" buttons when only swarm or embedded consumers are running (Pro). These commands only work on standalone consumer processes.
- [Enhancement] Use a fire-and-forget (`acks: 0`) producer variant for Web UI reporting, falling back to the original producer when it is idempotent or transactional.
- [Fix] Fix session keys to use strings instead of symbols for compatibility with Roda's session management.
- [Fix] Fix actions and selector alignment in explorer and errors views by wrapping col-span elements in proper grid container.
- [Refactor] Split the Status model into individual check classes with declared dependencies.

## 0.11.5 (2025-11-14)
- [Enhancement] Utilize newly released Roda session management `:env_key` to isolate Karafka Web session from the main application session.

## 0.11.4 (2025-11-01)
- [Enhancement] Show placeholder rows for partitions with no data during rebalances in the health view. Consumer reports now include `partitions_cnt`; the consumer schema version is bumped to 1.5.0 (breaking change).
- [Enhancement] Report UI errors from Roda/Puma web processes to the Kafka errors topic, asynchronously, through a dedicated listener.
- [Enhancement] Require Karafka 2.5.2 at minimum and migrate from string-based execution mode comparisons to the new ExecutionMode object API.
- [Enhancement] Increase Web UI processing consumer backoff time to 30 seconds when encountering incompatible schema errors to prevent error spam during rolling upgrades.
- [Enhancement] Add a unique `id` field to error reports to track duplicate errors. Error schema version bumped to 1.2.0; the Web UI still reads the older 1.0.0 and 1.1.0 formats.
- [Enhancement] Add container-aware metrics for Docker/Kubernetes: the Web UI reports container memory limits from cgroups (v1 and v2) instead of host metrics.
- [Enhancement] Add per-message migration of consumer reports, so reports from karafka-web ≤ v0.8.2 (schema 1.2.x, `process[:name]`) still in Kafka work with schema 1.3.0+ (`process[:id]`).
- [Change] Reduce `max_messages` for consumer reports processing from 1000 to 200 to lower memory usage in large deployments.
- [Fix] Fix the "OS memory used" metric on Linux, which reported RSS instead of the memory used by all processes (or all container processes), matching macOS.
- [Fix] Fix the `undefined method 'to_sym' for nil` crash on consumer reports from schema < 1.3.0 (karafka-web ≤ v0.8.2) that use `process[:name]`. They are now migrated to the current schema.
- [Refactor] Split the Sampler metrics collection into `Metrics::*` classes and the consumer groups enrichment into `Enrichers::*` classes.
- [Testing] Add Docker-based integration tests for container metrics collection (cgroup v1/v2 detection, memory limits and fallbacks).

## 0.11.3 (2025-09-29)
- [Enhancement] Upgrade DaisyUI to 5.1.
- [Change] Remove Ruby `3.1` support according to the EOL schedule.
- [Change] Normalize how libs and dependencies are required (no functional change for the end user)
- [Fix] Fix a case where the states JSON would contain multiple entries for the same processes causing `JSON.parse` with `allow_duplicate_key: false` to fail.
- [Fix] Fix incorrect reference to `IncompatibleSchemaError`.

## 0.11.2 (2025-08-18)
- [Enhancement] Make sure that TTL counters related `#inspect` are thread-safe.
- [Change] Add new CI action to trigger auto-doc refresh.
- [Change] Update daisyUI to `5.0.50`

## 0.11.1 (2025-06-23)
- [Fix] Extremely high error turnover from hundreds of partitions can cause a deadlock in the reporter for transactional Web producer.

## 0.11.0 (2025-06-15)
- **[Feature]** Provide ability to pause/resume partitions on running consumers via the UI (Pro).
- **[Feature]** Provide ability to edit offsets of running consumers (Pro).
- **[Feature]** Support consumers that have mismatching schema in the Status page.
- **[Feature]** Provide ability to navigate to a timestamp in the Explorer (Pro).
- **[Feature]** Provide ability to create and delete topics from the Web UI (Pro).
- **[Feature]** Provide ability to manage topics configuration from the Web UI (Pro).
- **[Feature]** Provide ability to manage topics partitioning from the Web UI (Pro).
- **[Feature]** Provide ability to inject custom CSS and JS to adjust the Web UI.
- [Enhancement] Support KIP-82 (header values of arrays).
- [Enhancement] Include crawl-based link validator to the CI to ensure no dead links are generated.
- [Enhancement] Allow for custom links in the navigation (Pro).
- [Enhancement] Optimize topic specific lookups (Pro).
- [Enhancement] Replace simple in-process metadata cache with user tracking version for multi-process deployments improvements.
- [Enhancement] Move web ui topics configuration into config.
- [Enhancement] Upgrade DaisyUI to 5.0 and Tailwind to 4.0.
- [Enhancement] Make consumer sampler/stats gathering compatible across debian/alpine/wolfi OSes (chen-anders)
- [Enhancement] Promote consumers lags statistics chart to OSS.
- [Enhancement] Promote consumers RSS statistics chart to OSS.
- [Enhancement] Remove state cache usage that complicated ability to manage topics.
- [Enhancement] Improve flash messages.
- [Enhancement] Improve handling of post-submit redirects.
- [Enhancement] Provide better support for fully transactional consumers.
- [Enhancement] Error out when `#setup` is called after `#enable!`.
- [Enhancement] Use more performant Kafka API calls to describe topics.
- [Enhancement] Inject `.action-NAME` and `.controller-NAME` body classes for usage with custom CSS and JS.
- [Enhancement] Improve error handling in the commanding iterator listener (Pro).
- [Enhancement] Introduce `trace_id` to the errors tracked for DLQ correlation (if in use) (Pro).
- [Enhancement] Normalize how topics with partitions data is being displayed (`topic-[0,1,2]` etc).
- [Change] Do not fully hide config-disabled features but make them disabled.
- [Change] Remove per-consumer process duplicated details from Subscriptions and Jobs tabs.
- [Change] Move to trusted-publishers and remove signing since no longer needed.
- [Refactor] Make sure all temporary topics have a `it-` prefix in their name.
- [Refactor] Introduce a `bin/verify_topics_naming` script to ensure proper test topics naming convention.
- [Fix] Closest time based lookup redirect fails.
- [Fix] Fi incorrect error type in commanding listener from `web.controlling.controller.error` to `web.commanding.listener.error` (Pro).
- [Fix] Topic named messages collides with the explorer routes.
- [Fix] Fix a case where live poll button enabling would not immediately start refreshes.
- [Fix] Fix negative message deserialization allocation stats.
- [Fix] Fix incorrect background color in some of the alert notices.
- [Fix] Support dark mode in error pages.
- [Fix] Fix incorrect names in some of the tables headers.
- [Fix] Normalize position of commanding buttons in regards to other UI elements.
- [Fix] Fix incorrect indentation of some of the info messages.
- [Fix] Fix tables headers inconsistent alignments.
- [Fix] Fix incorrect warning box header color in the dark mode.
- [Fix] Fix missing breadcrumbs on the consumers overview page.
- [Fix] Fix a case where disabled buttons would be enabled back too early.
- [Fix] The recent page breadcrumbs and offset id are not refreshed on change.
- [Fix] Direct URL access with too big partition causes librdkafka crash.
- [Fix] Fix incorrect breadcrumbs for pending consumer jobs.
- [Fix] Allow for using default search matchers in Karafka Web UI topics including Errors.
- [Fix] Ensure that when flashes or alerts are visible, pages are not auto-refreshed (would cause them to dissapear).
- [Fix] Time selector in the explorer does not disappear after clicking out.
- [Fix] Tombstone message presentation epoch doesn't make sense.
- [Fix] Fix incorrectly displayed "No jobs" alert info.
- [Fix] Previous / next navigation in the explorer does not work when moving to transactional checkpoints.
- [Fix] Errors explorer does not work with transactional produced data.
- [Fix] Errors explorer in OSS does not have pagination.
- [Maintenance] Require `karafka-core` `>= 2.4.8` and `karafka` `>= 2.4.16`.
- [Maintenance] Update `AirDatepicker` to `3.6.0`.

## 0.10.4 (2024-11-26)
- **[Breaking]** Drop Ruby `3.0` support according to the EOL schedule.
- [Enhancement] Extract producers tracking `sync_threshold` into an internal config.
- [Enhancement] Support complex Pro license loading strategies (Pro).
- [Enhancement] Change default `retention.ms` for the metrics topic to support Redpanda Cloud defaults (#450).
- [Enhancement] Include subscription group id in the consumers error tracking metadata.
- [Enhancement] Collect metadata details of low level client errors when error tracking.
- [Enhancement] Collect metadata details of low level listener errors when error tracking.
- [Fix] Toggle menu button post-turbo refresh stops working.

## 0.10.3 (2024-09-17)
- **[Feature]** Introduce ability to brand Web UI with environment (Pro).
- [Enhancement] Provide assignment status in the routing (Pro).
- [Enhancement] Support schedule cancellation via Web UI.
- [Enhancement] Rename "probing" to "tracing" to better reflect what this commanding option does.
- [Fix] Fix not working primary and secondary alert styles.

## 0.10.2 (2024-09-03)
- **[Feature]** Support Future Messages management (Pro).
- [Enhancement] Do not live-reload when form active.
- [Fix] Undefined method `deep_merge` for an instance of Hash.
- [Fix] Prevent live-polling on elements wrapped in a button.
- [Fix] Fix errors extractor failure on first message-less tick / eofed

## 0.10.1 (2024-08-23)
- **[Feature]** Support Recurring Tasks management (Pro).
- [Enhancement] Optimize command buttons so they occupy less space.
- [Enhancement] Improve tables headers capitalization.
- [Enhancement] Prevent live-polling when user hovers over actionable links to mitigate race conditions.
- [Fix] Fix partial lack of tables hover in daily mode.
- [Fix] Fix lack of tables hover in dark mode.
- [Fix] Normalize various tables types styling.
- [Fix] Fix ranges selectors position on wide screens.

## 0.10.0 (2024-08-19)
- **[Breaking]** Rename and reorganize visibility filter to policies engine since it is not only about visibility.
- **[Feature]** Replace Bootstrap with with tailwind + DaisyUI.
- **[Feature]** Redesign the UI and move navigation to the left to make space for future features.
- **[Feature]** Support per request policies for inspection and operations limitation.
- **[Feature]** Provide Search capabilities in the Explorer (Pro).
- **[Feature]** Provide dark mode.
- [Enhancement] Set `enable.partition.eof` to `false` for Web UI consumer group as it is not needed.
- [Enhancement] Allow for configuration of extra `kafka` scope options for the Web UI consumer group.
- [Enhancement] Support Karafka `#eofed` consumer action.
- [Enhancement] Provide topics watermarks inspection page (Pro).
- [Enhancement] Use Turbo to improve usability.
- [Enhancement] Round poll age reporting to precision of 2 reducing the payload size.
- [Enhancement] Round utilization reporting to precision of 2 reducing the payload size.
- [Enhancement] Validate states materialization lag in the status view.
- [Enhancement] Promote topics data pace to OSS.
- [Enhancement] Rename and normalize dashboard tabs.
- [Enhancement] Enable live data polling on the first visit so it does not have to be enabled manually.
- [Enhancement] Allow disabling ability to republish messages via policies.
- [Enhancement] Display raw numerical timestamp alongside message time.
- [Enhancement] Support `/topics` root redirect.
- [Enhancement] Prevent explorer from displaying too big payloads (bigger than 1MB by default)
- [Enhancement] Include deserialization object allocation stats.
- [Enhancement] Improve how charts with many topics work.
- [Enhancement] Count and display executed jobs independently from processed batches.
- [Enhancement] Prevent karafka-web from being configured before karafka is configured.
- [Enhancement] Use `ostruct` from RubyGems in testing.
- [Enhancement] Indicate in the status reporting whether Karafka is OSS or Pro.
- [Enhancement] Ship JS and CSS assets using Brotli and Gzip when possible.
- [Enhancement] Introduce a `/ux` page to ease with styling improvements and components management.
- [Enhancement] disallow usage of `<script>` blocks to prevent XSS.
- [Enhancement] Display full subscription group information in the Routing view, including injectable defaults.
- [Enhancement] Report Karafka consumer server execution mode.
- [Enhancement] Expose `sync_threshold` consumer tracking config to allow aligning of error-intense applications.
- [Refactor] Optimize subscription group data tracking flow.
- [Refactor] Namespace migrations so migrations related to each topic data are in an independent directory.
- [Refactor] Use errors for deny flow so request denials can occur from the inspection layer.
- [Maintenance] Require `karafka` `2.4.7` due to fixes and API changes.
- [Fix] Disallow quiet and stop commands for swarm workers.
- [Fix] Disallow quiet and stop commands for embedded workers.
- [Fix] Fix invalid deserialization metadata display in the per-message Explorer view.
- [Fix] Fix a case where started page refresh would update content despite limiters being in place.
- [Fix] Ruby 3.4.0 preview1 - No such file or directory.
- [Fix] Fix the live poll button state flickering when disabled.
- [Fix] Pace computation does not compensate for partial data reported.
- [Fix] DLQ parent topics get classified as DLQ in the Web.
- [Fix] Add missing space in the attempt label.
- [Fix] Fix lack of highlight of "Consumers" navigation when in the "Commands" tab.
- [Fix] Fix not working page reporting in breadcrumbs.
- [Fix] Fix invalid redirect when trying to view particular errors partition time location.
- [Fix] Fix several UI inconsistencies.
- [Fix] License identifier `LGPL-3.0` is deprecated for SPDX (#2177).
- [Fix] Do not include prettifying the payload for visibility in the resource computation cost.

## 0.9.2 (2025-09-19)
- [Fix] Fix BaseController caller action name extraction.

## 0.9.1 (2024-05-03)
- [Fix] OSS `lag_stored` for not-subscribed consumers causes Web UI to crash.

## 0.9.0 (2024-04-26)
- **[Breaking]** Drop Ruby `2.7` support.
- **[Feature]** Provide ability to stop and quiet running consumers (Pro).
- **[Feature]** Provide ability to probe (get backtraces) of any running consumer (Pro).
- **[Feature]** Provide cluster lags in Health (Pro).
- **[Feature]** Provide ability to inspect cluster nodes configuration (Pro).
- **[Feature]** Provide ability to inspect cluster topics configuration (Pro).
- **[Feature]** Provide messages distribution graph statistics for topics (Pro).
- [Enhancement] Provide first offset in the OSS jobs tab.
- [Enhancement] Support failover for custom deserialization of headers and key in the explorer (Pro).
- [Enhancement] Support failover for custom deserialization of headers and key in the explorer (Pro).
- [Enhancement] Limit length of `key` presented in the list view of the explorer.
- [Enhancement] Improve responsiveness on big screens by increasing max width.
- [Enhancement] Auto-qualify topics with dlq/dead_letter case insensitive name components to DLQ view.
- [Enhancement] Make tables responsive.
- [Enhancement] Provide page titles for ease of navigation.
- [Change] Rename Cluster => Topics to Cluster => Replication to better align with what is shows.
- [Change] Make support messages more entertaining.
- [Change] Rename `processing.consumer_group` to `admin.group_id` for consistency with Karafka.
- [Refactor] Normalize what is process name and process id.
- [Refactor] Create one `pro/` namespace for all Web related sub-modules.
- [Refactor] Extract alerts into a common component.
- [Refactor] Generalize charts generation.
- [Fix] Fix invalid return when paginating with offsets.
- [Fix] Improve responsiveness of summary in the consumers view for lower resolutions.
- [Fix] Align pages titles format.
- [Fix] Fix missing link from lag counter to Health.
- [Fix] Fix a case where on mobile charts would not load correctly.
- [Fix] Fix cases where long consumer names would break UI.
- [Fix] Explorer deserializer wrongly selected for pattern matched topics.
- [Fix] Fix 404 error page invalid recommendation of `install` instead of `migrate`.
- [Fix] Fix dangling `console.log`.
- [Fix] Fix a case where consumer assignments would not be truncated on the consumers view.

## 0.8.2 (2024-02-16)
- [Enhancement] Defer scheduler background thread creation until needed allowing for forks.
- [Enhancement] Tag forks with fork indication + ppid reference when operating in swarm.
- [Fix] Fix issue where Health tabs would not be visible when no data reported.
- [Fix] Stopped processes subscriptions lacks indicator of no groups.
- [Fix] Terminated process state not supported in the web ui.
- [Fix] Rebalance reason can be empty on a SG when no network.

## 0.8.1 (2024-02-01)
- [Enhancement] Introduce "Lags" health view.
- [Enhancement] Remove "Stored Lag" and "Committed Offset" from Health Overview due to Lags Tab.
- [Enhancement] Report lag on consumers that did not yet marked offsets.
- [Enhancement] Use more accurate lag reporting that compensates for lack of stored lag.
- [Fix] When first message after process start is crashed without DLQ lag is not reported.
- [Fix] Wrong order of enabled injection causes fresh install to crash.

## 0.8.0 (2024-01-26)
- **[Feature]** Provide ability to sort table data for part of the views (note: not all attributes can be sorted due to technical limitations of sub-components fetching from Kafka).
- **[Feature]** Track and report pause timeouts via "Changes" view in Health.
- **[Feature]** Introduce pending jobs visibility alongside of running jobs both in total and per process.
- **[Feature]** Introduce states migrations for seamless upgrades.
- **[Feature]** Introduce "Data transfers" chart with data received and data sent to the cluster.
- **[Feature]** Introduce ability to download raw payloads.
- **[Feature]** Introduce ability to download deserialized message payload as JSON.
- [Enhancement] Support reporting of standby and active listeners for connection multiplexed subscription groups.
- [Enhancement] Support Periodic Jobs reporting.
- [Enhancement] Support multiplexed subscription groups.
- [Enhancement] Split cluster info into two tabs, one for brokers and one for topics with partitions.
- [Enhancement] Track pending jobs. Pending jobs are jobs that are not yet scheduled for execution by advanced schedulers.
- [Enhancement] Rename "Enqueued" to "Pending" to support jobs that are not yet enqueued but within a scheduler.
- [Enhancement] Make sure only running jobs are displayed in running jobs
- [Enhancement] Improve jobs related breadcrumbs
- [Enhancement] Display errors backtraces in OSS.
- [Enhancement] Display concurrency graph in OSS.
- [Enhancement] Support time ranges for graphs in OSS.
- [Enhancement] Report last poll time for each subscription group.
- [Enhancement] Show last poll time per consumer instance.
- [Enhancement] Display number of jobs in a particular process jobs view.
- [Enhancement] Promote "Batches" chart to OSS.
- [Enhancement] Promote "Utilization" chart to OSS.
- [Enhancement] Allow for explicit disabling of the Web UI tracking.
- [Fix] Web UI will keep reporting status even when not activated as long as required and in routes.
- [Fix] Fix times precisions that could be incorrectly reported by 1 second in few places.
- [Fix] Fix random order in Consumers groups Health view.
- [Change] Rename "Busy" to "Running" to align with "Running Jobs".
- [Change] Rename "Active subscriptions" to "Subscriptions" as process subscriptions are always active.
- [Maintenance] Introduce granular subscription group contracts.

## 0.7.10 (2023-10-31)
- [Fix] Max LSO chart does not work as expected (#201)

## 0.7.9 (2023-10-25)
- [Enhancement] Allow for `Karafka::Web.producer` reconfiguration from the default (`Karafka.producer`).
- [Change] Rely on `karafka-core` `>=` `2.2.4` to support lazy loaded custom web producer.

## 0.7.8 (2023-10-24)
- [Enhancement] Support transactional producer usage with Web UI.
- [Fix] Prevent a scenario where an ongoing transactional producer would have stats emitted and an error that could not have been dispatched because of the transaction, creating a dead-lock.
- [Fix] Make sure that the `recent` displays the most recent non-compacted, non-system message.
- [Fix] Improve the `recent` message display to compensate for aborted transactions.
- [Fix] Fix `ReferenceError: response is not defined` that occurs when Web UI returns refresh non 200.

## 0.7.7 (2023-10-20)
- [Fix] Remove `thor` as a CLI engine due to breaking changes.

## 0.7.6 (2023-10-10)
- [Fix] Fix nested SASL/SAML data visible in the routing details (#173)

## 0.7.5 (2023-09-29)
- [Enhancement] Update order of topics creation for the setup of Web to support zero-downtime setup of Web in running Karafka projects.
- [Enhancement] Add space delimiter to counters numbers to make them look better.
- [Improvement] Normalize per-process job tables and health tables structure (topic name on top).
- [Fix] Fix a case where charts aggregated data would not include all topics.
- [Fix] Make sure, that most recent per partition data for Health is never overwritten by an old state from a previous partition owner.
- [Fix] Cache assets for 1 year instead of 7 days.
- [Fix] Remove source maps pointing to non-existing locations.
- [Maintenance] Include license and copyrights notice for `timeago.js` that was missing in the JS min file. 
- [Refactor] Rename `ui.show_internal_topics` to `ui.visibility.internal_topics_display`

## 0.7.4 (2023-09-19)
- [Improvement] Skip aggregations on process reports with older schemas during upgrades to lower the risk of breaking upgrades.
- [Fix] Fix not working `ps` for macOS.

## 0.7.3 (2023-09-18)
- [Improvement] Mitigate a case where a race-condition during upgrade would crash data.

## 0.7.2 (2023-09-18) 
- [Improvement] Display hidden by accident errors for OSS metrics.
- [Improvement] Use a five second cache for non-production environments to improve dev experience.
- [Improvement] Limit number of partitions listed on the Consumers view if they exceed 10 to improve readability and indicate, that there are more in OSS similar to Pro.
- [Improvement] Squash processes reports based on the key instead of payload skipping deserialization for duplicated reports.
- [Improvement] Make sure, that the Karafka topics present data can be deserialized and report on the status page if not.
- [Fix] Extensive data-poll on processes despite no processes being available.

## 0.7.1 (2023-09-15)
- [Improvement] Limit number of partitions listed on the Consumers view if they exceed 10 to improve readability and indicate, that there are more in Pro.
- [Improvement] Make sure, that small messages size (less than 100 bytes) is correctly displayed.
- [Fix] Validate refresh time.
- [Fix] Fix invalid message payload size display (KB instead of B, etc).

## 0.7.0 (2023-09-14)
- **[Feature]** Introduce graphs.
- **[Feature]** Introduce historical metrics storage.
- **[Feature]** Introduce per-topic data exploration in the Explorer.
- **[Feature]** Introduce per-topic and per-partition most recent message view with live reload.
- **[Feature]** Introduce a new per-process inspection view called "Details" ti display all process real-time aggregated data.
- **[Feature]** Introduce `bundle exec karafka-web migrate` that can be used to bootstrap the proper topics and initial data in environments where Karafka Web-UI should be used but is missing the initial setup.
- **[Feature]** Replace `decrypt` with a pluggable API for deciding which topics data to display.
- **[Feature]** Make sure, that the karafka server process that is materializing UI states is not processing any data having unsupported (newer) schemas. This state will be also visible in the status page.
- **[Feature]** Provide ability to reproduce a given message to the same topic partition with all the details from the per message explorer view.
- **[Feature]** Provide "surrounding" navigation link that allows to view the given message in the context of its surrounding. Useful for debugging of failures where the batch context may be relevant.
- **[Feature]** Allow for time based lookups per topic partition.
- **[Feature]** Introduce Offsets Health inspection view for frozen LSO lookups with `lso_threshold` configuration option.
- [Improvement] Support pattern subscriptions details in the routing view both by displaying the pattern as well as expanded routing details.
- [Improvement] Collect total number of threads per process for the process details view.
- [Improvement] Normalize naming of metrics to better reflect what they do (in reports and in the Web UI).
- [Improvement] Link error reported first and last offset to the explorer.
- [Improvement] Expand routing details to compensate for nested values in declarative topics.
- [Improvement] Include last rebalance age in the health view per consumer group.
- [Improvement] Provide previous / next navigation when viewing particular messages in the explorer.
- [Improvement] Provide previous / next navigation when viewing particular errors.
- [Improvement] Link all explorable offsets to the explorer.
- [Improvement] Extend status page checks to ensure, that it detects a case when Web-UI is not part of `karafka.rb` but still referenced in routes.
- [Improvement] Extend status page checks to ensure, that it detects a case where there is no initial consumers metrics in Kafka topic.
- [Improvement] Report Rails version when viewing status page (if Rails used).
- [Improvement] List Web UI topics names on the status page in the info section.
- [Improvement] Start versioning the materialized states schemas.
- [Improvement] Drastically improve the consumers view performance.
- [Improvement] Ship versioned assets to prevent invalid assets loading due to cache.
- [Improvement] Use `Cache-Control` to cache all the static assets.
- [Improvement] Link `counters` counter to jobs page.
- [Improvement] Include a sticky footer with the most important links and copyrights.
- [Improvement] Store lag in counters for performance improvement and historical metrics.
- [Improvement] Introduce in-memory cluster state cached to improve performance.
- [Improvement] Switch to offset based pagination instead of per-page pagination.
- [Improvement] Avoid double-reading of watermark offsets for explorer and errors display.
- [Improvement] When no params needed for a page, do not include empty params.
- [Improvement] Do not include page when page is 1 in the url.
- [Improvement] Align descriptions for the status page, to reflect that state check happens for consumers initial state.
- [Improvement] Report bytesize of raw payload when viewing message in the explorer.
- [Improvement] Use zlib compression for Karafka Web UI topics reports (all). Reduces space needed from 50 to 91%.
- [Improvement] Rename lag to lag stored in counters to reflect what it does.
- [Improvement] Collect both stored lag and lag.
- [Improvement] Introduce states and metrics schema validation.
- [Improvement] Prevent locking in sampler for time of OS data aggregation.
- [Improvement] Collect and report number of messages in particular jobs.
- [Improvement] Limit segment size for Web topics to ensure, that Web-UI does not drain resources.
- [Improvement] Introduce cookie based sessions management for future usage.
- [Improvement] Introduce config validation.
- [Improvement] Provide flash messages support.
- [Improvement] Use replication factor of two by default (if not overridden) for Web UI topics when there is more than one broker.
- [Improvement] Show a warning when replication factor of 1 is used for Web UI topics in production.
- [Improvement] Collect extra additional metrics useful for hanging transactions detection.
- [Improvement] Reorganize how the Health view looks.
- [Improvement] Hide all private Kafka topics by default in the explorer. Configurable with `show_internal_topics` config setting.
- [Fix] Return 402 status instead of 500 on Pro features that are not available in OSS.
- [Fix] Fix a case where errors would not be visible without Rails due to the `String#first` usage.
- [Fix] Fix a case where live-poll would be disabled but would still update data.
- [Fix] Fix a case where states materializing consumer would update state too often.
- [Fix] Fix a bug when rapid non-initialized shutdown could mess up the metrics.
- [Fix] Fix a case where upon multiple rebalances, part of the states materialization could be lost.
- [Fix] Make sure, that the flushing interval computation division happens with float.
- [Fix] Fix a case where app client id change could force web-ui to recompute the metrics.
- [Fix] Make sure, that when re-using same Karafka Web-UI topics as a different up, all states and reports are not recomputed back.
- [Fix] Fix headers size inconsistency between Health and Routing.
- [Fix] Fix invalid padding on status page.
- [Fix] Fix a case where root mounted Karafka Web-UI would not work.
- [Fix] Fix a case where upon hitting a too high page of consumers we would inform that no consumers are reporting instead of information that this page does not contain any reporting.
- [Refactor] Limit usage of UI models for data intense computation to speed up states materialization under load.
- [Refactor] Reorganize pagination engine to support offset based pagination.
- [Refactor] Use Roda `custom_block_results` plugin for controllers results handling.
- [Maintenance] Require `karafka` `2.2.0` due to fixes in the Iterator API and routing API extensions.

## 0.6.3 (2023-07-22)
- [Fix] Remove files from 0.7.0 accidentally added to the release.

## 0.6.2 (2023-07-22)
- [Fix] Fix extensive CPU usage when using HPET clock instead of TSC due to interrupt frequency.

## 0.6.1 (2023-06-25)
- [Improvement] Include the karafka-web version in the status page tags.
- [Improvement] Report `karafka-web` version that is running in particular processes.
- [Improvement] Display `karafka-web` version in the per-process view.
- [Improvement] Report in the web-ui a scenario, where getting cluster info takes more than 500ms as a warning to make people realize, that operating with Kafka with extensive latencies is not recommended.
- [Improvement] Continue the status assessment flow on warnings.
- [Fix] Do not recommend running a server as a way to bootstrap the initial state.
- [Fix] Ensure in the report contract, that `karafka-core`, `karafka-web`, `rdkafka` and `librdkafka` are validated.

## 0.6.0 (2023-06-13)
- **[Feature]** Introduce producers errors tracking.
- [Improvement] Display the error origin as a badge to align with consumers view topic assignments.
- [Improvement] Collect more job metrics for future usage.
- [Improvement] Normalize order of job columns on multiple views.
- [Improvement] Improve pagination by providing a "Go to first page" fast button.
- [Improvement] Provide more explicit info in the consumers view when no consumers running.
- [Improvement] Validate error reporting with unified error contract.
- [Improvement] Use estimated errors count for counters presentation taken from the errors topic instead of materialization via consumers states to allow for producers errors tracking.
- [Improvement] Introduce `schema_version` to error reports.
- [Improvement] Do not display the dispatched error message offset in the breadcrumb and title as it was confused with the error message content.
- [Improvement] Display `error_class` value wrapped with code tag.
- [Improvement] Display error `type` value wrapped with label tag.
- [Improvement] Include a blurred backtrace for non-Pro error inspection as a form of indication of this Pro feature.
- [Fix] Fix invalid arrows style in the pagination.
- [Fix] Fix missing empty `Process name` value in the errors index view.
- [Fix] Fix potential empty dispatch of consumer metrics.
- [Fix] Remove confusing part about real time resources from the "Pro feature" page.
- [Refactor] Cleanup common components for errors extraction.
- [Refactor] Remove not used and redundant partials.
- [Maintenance] Require `karafka` `2.1.4` due to fixes in metrics usage for workless flows.

## 0.5.2 (2023-05-22)
- [Improvement] Label ActiveJob consumers jobs with `active_job` tag.
- [Improvement] Label Virtual Partitions consumers with `virtual` tag.
- [Improvement] Label Long Running Jobs with `long_running_job` tag.
- [Improvement] Label collapsed Virtual Partition with `collapsed` tag.
- [Improvement] Display consumer tags always below the consumer class name in Jobs/Consumer Jobs views.
- [Improvement] Add label with the attempt count on work being retried.

## 0.5.1 (2023-04-16)
- [Fix] Use CSP header matching Sidekiq one to ensure styles and js loading (#55)

## 0.5.0 (2023-04-13)
- [Improvement] Report job `-1001` offsets as `N/A` as in all the other places.
- [Fix] Fix misspelling of word `committed`.
- [Fix] Shutdown and revocation jobs statistics extraction crashes when idle initialized without messages (#53)

## 0.4.1 (2023-04-12)
- [Improvement] Replace the "x time ago" in the code explorer with an exact date (`2023-04-12 10:16:48.596 +0200 `).
- [Improvement] When hovering over a message timestamp, a label with raw numeric timestamp will be presented.
- [Improvement] Do not skip reporting on partitions subscribed that never received any messages.
- [Fix] Skip reporting data on subscriptions that were revoked and not only stopped by us.

## 0.4.0 (2023-04-07)
- [Improvement] Include active jobs and active partitions subscriptions count in the per-process tab navigation.
- [Improvement] Include subscription groups names in the per-process subscriptions view.
- [Fix] Add missing support for using multiple subscription groups within a single consumer group.
- [Fix] Mask SASL credentials in topic routing view (#46)

## 0.3.1 (2023-03-27)
- [Fix] Add missing retention policy for states topic.
- [Fix] Fix display of compacted messages placeholders for offsets lower than low watermark.
- [Fix] Fix invalid pagination per page count.

## 0.3.0 (2023-03-27)
- **[Feature]** Support paginating over compacted topics partitions.
- [Improvement] Display watermark offsets in the errors view.
- [Improvement] Display informative message when partition is empty due to a retention policy.
- [Improvement] Display informative message when partition is empty instead of displaying nothing.
- [Improvement] Display current watermark offsets in the Explorer when viewing list of messages from a given partition.
- [Improvement] Report extra debug info in the status section.
- [Improvement] Report not only `Karafka` and `WaterDrop` versions but also `Karafka::Core`, `Rdkafka` and `librdkafka` versions.
- [Improvement] Small CSS improvements.
- [Improvement] Provide nicer info when errors topic does not contain any errors or was compacted.
- [Improvement] Improve listing of errors including compacted once.
- [Fix] Fix pagination for compacted indexes that would display despite no data being available below the low watermark offset.
- [Fix] Fix a case where reading from a compacted offset would return no data despite data being available.
- [Fix] Fix a case where explorer pagination would suggest more pages for compacted topics.
- [Fix] Fix incorrect support of compacted partitions and partitions with low watermark offset other than 0.
- [Fix] Display `N/A` instead of `-1` and `-1001` on lag stored and stored offset for consumer processes that did not mark any messages as consumed yet in the per consumer view.
- [Maintenance] Remove compatibility fallbacks for job and process tags (#1342)
- [Maintenance] Extract base sampler for tracking and web.

## 0.2.5 (2023-03-17)
- [Fix] Critical instrumentation async errors intercepted by Web don't have JID for job removal (#1366)

## 0.2.4 (2023-03-14)
- [Improvement] Paginate topics list in cluster info on every 100 partitions.
- [Improvement] Provide current page in the pagination.
- [Improvement] Report usage of Karafka Pro on the status page view.
- [Fix] Add missing three months limit on errors storage.
- [Maintenance] Exclude Karafka Web UI topics from declarative topics.

## 0.2.3 (2023-03-04)
- [Improvement] Snapshot current consumer tags upon consumer errors.
- [Improvement] Optimize exception message extraction from errors.
- [Improvement] Slightly change error reporting structure (backwards compatible) to collect process tags on errors and to align with other reports.

## 0.2.2 (2023-02-25)
- [Fix] Fix status page reference in Pro.

## 0.2.1 (2023-02-24)
- [Fix] Fix format incompatibility between 0.1.x and 0.2.x data formats. This will allow for the 0.2 Web UI to work with 0.1.x reporting.

## 0.2.0 (2023-02-24)
- **[Feature]** Introduce ability to tag `Karafka::Process` to display process-centric tags in the Web UI.
- **[Feature]** Introduce ability to tag consumer instances to display consumption-centric tags in the Web UI.
- **[Feature]** Introduce a /status page that can validate the setup and tell what is missing (#1318)
- [Improvement] Allow for disabling the consumer subscription from Web for multi-tenant Web UI usage (#1331)
- [Improvement] Make sure that states and reports are always dispatched to the partition `0`. This should prevent UI from not fully working when someone accidentally creates more partitions than expected.
- [Fix] Fix a bug where bootstrapping would create two initial states.
- [Fix] Fix a case, where errors listener would try to force encoding on a frozen error message.

## 0.1.3 (2023-02-14)
- Skip topics creation if web topics already exist (do not raise error)
- Support ability to provide replication factor in the install command
- Provide ability to reset the state with a `reset` command. It will remove and re-create the topics.
- Provide ability to uninstall the web via the CLI `uninstall` command
- Remove the `Karafka::Web.bootstrap!` method as the install should happen via `bundle exec karafka-web install`

## 0.1.2 (2023-02-10)
- Provide more comprehensive info when lag stored and stored offset are not available.
- Setup rspec scaffold.

## 0.1.1 (2023-01-30)
- Rename `Karafka::Web.bootstrap_topics!` to `Karafka::Web.bootstrap!` and expand it with the zero state injection.
- Require Karafka `2.0.28` due to some instrumentation fixes.
- Provide an auto-installer under the `bundle exec karafka-web install` command.

## 0.1.0
- Initial code of the Web and Web Pro.
