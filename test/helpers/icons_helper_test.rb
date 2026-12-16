require "test_helper"

class IconsHelperTest < ActionView::TestCase
  test "inlines a vendored Heroicon that takes the text colour" do
    svg = Nokogiri::HTML5.fragment(icon("home", class: "size-6")).at_css("svg")

    assert_equal "size-6", svg["class"]
    assert_equal "currentColor", svg["stroke"]
    assert_equal "0 0 24 24", svg["viewBox"]
    assert svg.at_css("path[d]")
  end

  test "hides a decorative icon from assistive technology" do
    svg = Nokogiri::HTML5.fragment(icon("clock")).at_css("svg")

    assert_equal "true", svg["aria-hidden"]
    assert_nil svg["aria-label"]
  end

  test "names a labelled icon as an image" do
    svg = Nokogiri::HTML5.fragment(icon("magnifying-glass", label: "Buscar <já>")).at_css("svg")

    assert_equal "img", svg["role"]
    assert_equal "Buscar <já>", svg["aria-label"]
    assert_nil svg["aria-hidden"]
  end

  test "refuses a name with no vendored icon" do
    [ "rocket", "../layouts/application", "", "home.svg" ].each do |name|
      assert_raises(ArgumentError, name) { icon(name) }
    end
  end
end
