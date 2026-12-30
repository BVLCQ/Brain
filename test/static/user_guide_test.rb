require "test_helper"
require_relative "no_command_strings_test"

# The user guide (docs/guia, P10-03) stays true to the app: no command line (L-07), every text it quotes from the
# screen is one the app has, every link and picture resolves, and the only people in it are the demo's (A-07).
#
# A text of the screen is written **“Nova tarefa”** in the guide, and nothing else is written so.
class UserGuideTest < ActiveSupport::TestCase
  GUIDE = Rails.root.join("docs/guia")
  LOCALES = %w[ config/locales/**/*.yml extensions/*/config/locales/**/*.yml extensions/*/locales/**/*.yml ].freeze
  MANIFESTS = "extensions/*/extension.yml"

  QUOTED = /\*\*“(.+?)”\*\*/
  # Bold with no mark. One a colon follows is a word being explained (**Porta**: …), not a button.
  BOLD = /\*\*([^*“”]+)\*\*(?!:)/
  LINK = /(!?)\[([^\]]*)\]\(([^)\s]+)\)/
  CODE = /`|~~~|<(?:code|pre|kbd)\b|\A(?: {4,}|\t)(?![-*\d])\S/

  # What an interpolated text needs in letters of its own before it can vouch for a quoted one: “%{value} GB” would for anything.
  OWN_LETTERS = 8

  CAST = DemoContent::CAST.map { it.fetch(:slug) }.freeze
  PICTURES = 12
  PICTURE_BYTES = 150.kilobytes

  test "keeps command lines and code out of the guide" do
    assert_no_offences "a command line, a path, a flag or a code block (L-07)" do |line|
      prose = line.gsub(LINK, '\2')
      prose if prose.match?(CODE) || prose.match?(NoCommandStringsTest::COMMAND)
    end
  end

  test "quotes only what the app shows" do
    assert_no_offences "quoted from the screen, and in no locale file" do |line|
      line.scan(QUOTED).flatten.reject { shown?(it) }.presence
    end
  end

  test "marks a text of the screen that stands in bold" do
    assert_no_offences "in bold and on the screen: write it **“…”**, so the check above reads it" do |line|
      line.gsub(QUOTED, "“”").scan(BOLD).flatten.select { texts.include?(it) }.presence
    end
  end

  test "leaves no quote of the screen half marked" do
    assert_no_offences "a bold quote the check above does not read: write **“…”** on one line" do |line|
      rest = line.gsub(QUOTED, "")
      rest if rest.match?(/\*\*“|”\*\*|\*\*"/)
    end
  end

  test "links only to pages, headings and pictures that exist" do
    assert_no_offences "a link or a picture that leads nowhere" do |line, page|
      line.scan(LINK).filter_map { |_, _, target| target unless target.start_with?("https://") || leads_somewhere?(target, page) }.presence
    end
  end

  test "describes every picture, keeps them few and small, and uses them all" do
    assert_no_offences "a picture with no description" do |line|
      line.scan(LINK).filter_map { |picture, text, target| target if picture == "!" && text.blank? }.presence
    end

    pictures = GUIDE.glob("imagens/*")
    used = pages.flat_map { |page| page.read.scan(LINK).filter_map { |picture, _, target| page.dirname.join(target) if picture == "!" } }

    assert_operator pictures.size, :<=, PICTURES
    assert_empty pictures.select { it.size > PICTURE_BYTES }.map { relative(it) }, "pictures over 150 KB"
    assert_empty (pictures - used).map { relative(it) }, "pictures no page shows"
  end

  test "opens every page from the index" do
    index = GUIDE.join("README.md").read.scan(LINK).map(&:last)

    assert_operator pages.size, :>, 1
    assert_empty pages.map { it.basename.to_s } - index - [ "README.md" ], "pages the index does not link"
  end

  test "names nobody but the demo's cast" do
    assert_no_offences "a person who is not in the demo, or one of the cast without -demo (A-07)" do |line|
      strangers = line.scan(/[\p{L}\p{N}]+-demo\b/).reject { CAST.include?(I18n.transliterate(it).downcase) }
      bare = line.scan(/\b(?:#{first_names.join("|")})\b(?!-demo)/i)
      (strangers + bare + line.scan(/\S+@\S+\.\S+/)).presence
    end
  end

  private
    def pages
      GUIDE.glob("**/*.md").sort
    end

    def assert_no_offences(what)
      offences = pages.flat_map do |page|
        page.each_line.with_index(1).filter_map do |line, number|
          if (found = yield(line.chomp, page))
            "#{relative(page)}:#{number}: #{Array(found).join(" · ")}"
          end
        end
      end

      assert_predicate pages, :any?
      assert_empty offences, what
    end

    def shown?(text)
      texts.include?(text) || patterns.any? { it.match?(text) }
    end

    def texts
      @texts ||= (locale_texts + manifests).to_set
    end

    def patterns
      @patterns ||= locale_texts.filter_map do |text|
        parts = text.split(/%\{\w+\}/, -1)
        Regexp.new("\\A#{parts.map { Regexp.escape(it) }.join(".+")}\\z") if parts.many? && parts.join.scan(/\p{L}/).size >= OWN_LETTERS
      end
    end

    def locale_texts
      @locale_texts ||= LOCALES.flat_map { Rails.root.glob(it) }.flat_map { leaves(YAML.load_file(it, aliases: true)) }
    end

    # An extension's name on the screen is its manifest's title.
    def manifests
      Rails.root.glob(MANIFESTS).map { YAML.load_file(it).fetch("title") }
    end

    def leaves(tree)
      case tree
      when Hash then tree.values.flat_map { leaves(it) }
      when Array then tree.flat_map { leaves(it) }
      else [ tree.to_s ]
      end
    end

    def leads_somewhere?(target, page)
      path, anchor = target.split("#", 2)
      file = path.blank? ? page : page.dirname.join(path)

      file.file? && (anchor.nil? || anchors(file).include?(anchor))
    end

    # As GitHub and Forgejo make them: lower case, no punctuation, a hyphen for each space.
    def anchors(file)
      file.read.scan(/^\#{1,6} (.+)$/).flatten.map { it.downcase.gsub(/[^\p{L}\p{N}\s_-]/, "").strip.tr(" ", "-") }
    end

    def first_names
      CAST.filter_map { it.delete_suffix("-demo") if it.end_with?("-demo") }.flat_map { [ it, it.sub("sonia", "sônia") ] }.uniq
    end

    def relative(path)
      path.relative_path_from(Rails.root).to_s
    end
end
