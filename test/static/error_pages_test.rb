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
      assert_empty html.css("svg, img, script, link"), "#{page.basename}: a page that comes when the server cannot answer asks it for no other file"
      assert_match(/ \(#{page.basename.to_s[/\A\d+/]}\)\z/, html.at_css("title").text)
      assert_no_match(/\b(the|you|your|page|browser|server|please|sorry|application)\b/i, words, page.basename)
    end
  end

  test "say what to do next, in plain words, with no command and a way back where there is one" do
    PAGES.each do |page|
      article = Nokogiri::HTML5(page.read).at_css("main article")

      assert_equal 1, article.css("h1").size, page.basename
      assert_match(/\b(?:Volte|Atualize|abra|tente)\b/, article.css("p").last.text, page.basename)
      assert_no_match(/[!—]|`|\bbrain [a-z]+ [a-z]|bin\/|--\w/, article.text, page.basename)
      # Início answers a browser that is too old with this same page.
      assert_equal (page.basename.to_s.start_with?("406") ? [] : [ "/" ]), article.css("a").map { it["href"] }, page.basename
    end
  end

  # Files that no stylesheet reaches, so the colours are written in them (ui-style.md §1.2): the themes' own values, light and
  # dark, each under its token's name.
  test "wear Brain's two themes, the same in every page" do
    light, dark = Rails.root.join("app/assets/tailwind/themes.css").read.scan(/@plugin "[^"]*theme[^"]*" \{(.*?)\n\}/m).flatten
    styles = PAGES.map { Nokogiri::HTML5(it.read).at_css("style").text }.uniq
    assert_equal 1, styles.size, "the five pages share one style"

    blocks = styles.sole.scan(/:root \{(.*?)\}/m).flatten
    assert_equal 2, blocks.size
    [ light, dark ].zip(blocks).each do |theme, block|
      written = block.scan(/--([\w-]+): (#\h+);/)
      assert_operator written.size, :>=, 7
      written.each { |name, value| assert_match(/--(?:color|brain)-#{name}: #{value};/, theme, name) }
    end
    assert_empty styles.sole.gsub(/:root \{.*?\}/m, "").scan(/#\h{3,8}\b|\brgba?\(|\bhsla?\(/), "every other colour is one of those"
    assert_match "@media (prefers-color-scheme: dark)", styles.sole
  end
end
