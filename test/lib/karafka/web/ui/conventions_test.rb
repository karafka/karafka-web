# frozen_string_literal: true

# Checks the templates and styles against the rules that a text search can verify. The rest of the
# rules, with the reasons for them, is on the "Web UI Conventions" page of the Karafka wiki.
describe "Web UI conventions" do
  web_root = Karafka::Web.gem_root.join("lib", "karafka", "web")

  options_cell = %r{<td[^>]*class="[^"]*\boptions\b[^"]*"[^>]*>.*?</td>}m
  color = /(?<!href=")(?<![&\w])#(?:\h{8}|\h{6}|\h{3,4})\b|\b(?:rgba?|hsla?|oklch|oklab)\(/

  # Finds matches of the pattern only inside of the Options cells
  in_options = lambda do |pattern|
    lambda do |content|
      content.to_enum(:scan, options_cell).flat_map do
        cell = Regexp.last_match
        cell[0].to_enum(:scan, pattern).map { cell.begin(0) + Regexp.last_match.begin(0) }
      end
    end
  end

  anywhere = lambda do |pattern|
    ->(content) { content.to_enum(:scan, pattern).map { Regexp.last_match.begin(0) } }
  end

  # Each rule returns positions of what breaks it. The examples prove that it finds anything.
  view_rules = {
    "use #row_state instead of the status-row-* classes" => {
      find: anywhere.call(/status-row-\w+/),
      bad: '<tr class="status-row-error">',
      good: '<tr class="<%= row_state(:error) %>">'
    },
    "use only icons in the Options column, with #details_button for details" => {
      find: in_options.call(/\w*link_button\w*[\s(]+["'](?!#\{icon)|>\s*Details\s*</),
      bad: %(<td class="options"><%== link_button_primary_sm 'Details', path %></td>),
      good: '<td class="options"><%== details_button path %></td>'
    },
    "give each button in the Options column a title" => {
      find: in_options.call(
        /<(?:a|button)\b(?=[^>]*\bbtn\b)(?![^>]*\btitle=)|(?<!action_)link_button(?:(?!title:|%>).)*%>/m
      ),
      bad: '<td class="options"><a href="#x" class="btn btn-sm"></a></td>',
      good: '<td class="options"><a href="#x" class="btn btn-sm" title="Edit"></a></td>'
    },
    "use the title attribute instead of styled tooltips" => {
      find: anywhere.call(/data-tip=|class="[^"]*\btooltip\b/),
      bad: '<span class="tooltip" data-tip="Hint">',
      good: '<span title="Hint">'
    },
    "use theme variables instead of color values" => {
      find: anywhere.call(color),
      bad: '<div style="color: #ff0000">',
      good: '<a href="#add">&#9662;</a>'
    }
  }

  # Blanks comments, so they are not checked, but keeps the line numbers
  without_comments = lambda do |content, pattern|
    content.gsub(pattern) { |comment| comment.gsub(/[^\n]/, " ") }
  end

  relative = ->(path) { Pathname.new(path).relative_path_from(web_root).to_s }

  views = Dir[web_root.join("{ui,pro/ui}", "views", "**", "*.erb")].sort.to_h do |path|
    [relative.call(path), without_comments.call(File.read(path), /<%#.*?%>/m)]
  end

  # The theme file is the one place with color values
  styles_root = web_root.join("ui", "public", "stylesheets")
  styles_paths = Dir[styles_root.join("libs", "components", "*.css")].sort
  styles_paths << styles_root.join("application.css").to_s

  styles = styles_paths.to_h do |path|
    [relative.call(path), without_comments.call(File.read(path), %r{/\*.*?\*/}m)]
  end

  offenses = lambda do |files, find|
    files.flat_map do |path, content|
      find.call(content).map { |position| "#{path}:#{content[0...position].count("\n") + 1}" }
    end
  end

  it "expect to have files to check" do
    assert_operator(views.size, :>, 100)
    assert_operator(styles.size, :>, 5)
  end

  view_rules.each do |rule, details|
    it "expect the views to #{rule}" do
      assert_empty(offenses.call(views, details[:find]), "Please #{rule}")
    end

    it "expect to detect views that do not #{rule}" do
      refute_empty(details[:find].call(details[:bad]))
      assert_empty(details[:find].call(details[:good]))
    end
  end

  it "expect the styles to use theme variables instead of color values" do
    assert_empty(
      offenses.call(styles, anywhere.call(color)),
      "Please use theme variables and define new colors in themes.css"
    )
  end

  # The error pages are not a part of the regular layout and have a big heading of their own
  it "expect each page to have a title" do
    pages = views.reject do |path, _|
      name = File.basename(path)

      name.start_with?("_") || name == "layout.erb" || path.include?("/shared/exceptions/")
    end

    untitled = pages.reject { |_, content| content.include?("view_title") }.keys

    assert_empty(untitled, "Please set the title of the page with #view_title")
  end
end
