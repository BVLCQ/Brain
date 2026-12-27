require "test_helper"

# The pages the web server gives when Rails cannot: files, so no locale reaches them, and still in his language (B-11).
class ErrorPagesTest < ActiveSupport::TestCase
  PAGES = Rails.root.glob("public/[0-9][0-9][0-9]*.html")

  test "are in Portuguese, from the title to the text" do
    assert_equal %w[ 400 404 406-unsupported-browser 422 500 ], PAGES.map { it.basename(".html").to_s }.sort

    PAGES.each do |page|
      html = Nokogiri::HTML5(page.read)
      words = "#{html.at_css("title").text} #{html.at_css("main article").text}"

      assert_equal "pt-BR", html.at_css("html")["lang"], page.basename
      assert_empty html.css("svg path:not(#error-id)"), "a sentence drawn in the picture, which no reader and no translation sees"
      assert_match(/ \(#{page.basename.to_s[/\A\d+/]}\)\z/, html.at_css("title").text)
      assert_no_match(/\b(the|you|your|page|browser|server|please|sorry|application)\b/i, words, page.basename)
    end
  end
end
