require "test_helper"

# Under the mouse a white box never takes base-200, the page's own colour: its edge vanished and it with it (issue 442, P-29; ui-style.md
# §5). It takes `b-lift`, a stronger edge and a shadow. What has no surface of its own, a row inside a white card, keeps base-200.
class HoverSurfaceTest < ActiveSupport::TestCase
  MARKUP = %w[ app/views/**/*.erb app/helpers/**/*.rb extensions/*/app/views/**/*.erb extensions/*/app/helpers/**/*.rb ].freeze
  GROUND = /(?<![\w-])hover:bg-base-200(?![\w\/-])/
  WHITE = /(?<![\w:-])bg-base-100(?![\w\/-])/
  # A number (`stat`) shows the white of its row, which another line writes.
  NUMBER = /["\s]stat["\s]/
  # An area's two numbers sit inside its white card, in a row with no surface of its own.
  INSIDE_A_CARD = %w[ extensions/opportunities/app/views/opportunities/pages/_areas.html.erb ].freeze

  # A whole tag of ERB, or a whole tag of HTML with the ERB in it, whatever its lines.
  TAG = /<%(?:(?!%>).)*%>|<[a-z](?:<%(?:(?!%>).)*%>|"(?:<%(?:(?!%>).)*%>|[^"])*"|[^">])*>/m
  # A helper's method, whose tag is a call over some lines.
  METHOD = /^ *def .*?(?=^ *def |\z)/m
  # A rule about `b-lift`, with what is nested in it.
  LIFT = /[^{};]*\.b-lift(?![\w-])[^{};]*(?<body>\{(?:[^{}]|\g<body>)*\})/

  test "never paints a white box with the page's own colour under the mouse" do
    offences = MARKUP.flat_map { Dir[Rails.root.join(it)] }.flat_map do |path|
      name = Pathname(path).relative_path_from(Rails.root).to_s
      vanishing(File.read(path), name.end_with?(".rb") ? METHOD : TAG, number: INSIDE_A_CARD.exclude?(name)).map { "#{name}:#{it}" }
    end

    assert_empty offences, "use b-lift: base-200 is the page's own colour (ui-style.md §5)"
  end

  test "never paints a lifted box with the page's own colour" do
    rules = lifts(Rails.root.join("app/assets/tailwind/brain.css").read)

    assert_operator rules.size, :>=, 3, "the rules of b-lift are read"
    assert_empty rules.grep(/base-200/), "b-lift keeps the box's own white (ui-style.md §5)"
  end

  test "catches a white box and a number, over some lines too, and lets a row inside a card through" do
    assert_equal [ 1 ], vanishing(%(<%= link_to path, class: "card bg-base-100 p-3 hover:bg-base-200" do %>))
    assert_equal [ 1 ], vanishing(%(<%= link_to path, class: "stat hover:bg-base-200" do %>))
    assert_equal [ 2 ], vanishing(%(<p>\n<%= link_to path, class: class_names("card bg-base-100",\n  "hover:bg-base-200": open) do %>))
    assert_equal [ 1 ], vanishing(%(<li data-action="click->a#b" class="card bg-base-100\n  <%= "p-3" if a > b %>\n  hover:bg-base-200">))
    assert_equal [ 2 ], vanishing(%(\n  def row\n    tag.div class: [ "bg-base-100",\n      "hover:bg-base-200" ]\n  end\n), METHOD)

    assert_empty vanishing(%(<%= link_to path, class: "rounded-field px-2 hover:bg-base-200" do %>))
    assert_empty vanishing(%(<%= link_to path, class: "b-lift card bg-base-100" do %>))
    assert_empty vanishing(%(<div class="card bg-base-100">\n  <a class="hover:bg-base-200">))
  end

  test "catches the page's colour in a rule of b-lift, wherever it is nested" do
    assert_equal 1, lifts(".b-lift { @media (hover: hover) { &.stat:hover { background-color: var(--color-base-200); } } }").grep(/base-200/).size
    assert_equal 1, lifts(".b-lift.stat:hover { background-color: var(--color-base-200); }").grep(/base-200/).size
    assert_empty lifts(".b-lift { color: red; } .b-row:hover { background-color: var(--color-base-200); }").grep(/base-200/)
  end

  private
    # The line each such tag begins on.
    def vanishing(text, piece = TAG, number: true)
      text.to_enum(:scan, piece).map { Regexp.last_match }.select { vanishes?(it[0], number:) }.map { it.pre_match.count("\n") + 1 }
    end

    def vanishes?(tag, number:)
      tag.match?(GROUND) && (tag.match?(WHITE) || number && tag.match?(NUMBER))
    end

    def lifts(css)
      css.to_enum(:scan, LIFT).map { Regexp.last_match[:body] }
    end
end
