require "test_helper"

# One page width (docs/design/ui-style.md §5, the owner's P-19): the shell's content column, Tarefas' width, holds every
# page, the Core's and the extensions'. A page never sets a width of its own, so no view narrows or widens its body to a
# page-sized cap; cards, dialogs and fields keep their own smaller widths.
class PageWidthTest < ActiveSupport::TestCase
  LAYOUT = Rails.root.join("app/views/layouts/application.html.erb")
  BRAIN_CSS = Rails.root.join("app/assets/tailwind/brain.css")
  MARKUP = %w[
    app/views/**/*.erb
    app/helpers/**/*.rb
    extensions/*/app/views/**/*.erb
    extensions/*/app/helpers/**/*.rb
  ].freeze
  # The places a page-sized cap belongs: the shell's column itself, the setup wizard's frame and the styleguide (layouts
  # of their own, outside the shell), an exported file (read outside Brain, with no shell) and a dialog's width, which is
  # the dialog's and not the page's.
  ALLOWED = %w[
    app/views/layouts/application.html.erb
    app/views/layouts/setup.html.erb
    app/views/styleguides/show.html.erb
    app/views/exports/page.html.erb
    app/views/configurations/extension_offers/show.html.erb
    app/views/configurations/extensions/deactivations/new.html.erb
    app/views/configurations/extensions/installations/new.html.erb
  ].freeze
  PAGE_CAP = /(?<![\w-])(?:[\w-]+:)*max-w-(?:[3-7]xl|screen(?:-[\w]+)?)(?![\w-])/

  test "holds every page in the shell's one column, Tarefas' width" do
    assert_match(/<main id="main" class="[^"]*\bw-full max-w-6xl\b/, LAYOUT.read)
  end

  test "sets no page-sized width in any page, the Core's or an extension's" do
    offences = files.reject { ALLOWED.include?(it.relative_path_from(Rails.root).to_s) }.flat_map do |path|
      path.each_line.with_index(1).flat_map do |text, line|
        text.scan(PAGE_CAP).map { "#{path.relative_path_from(Rails.root)}:#{line}: #{it}" }
      end
    end

    assert_empty offences, "a page sets its own width; the shell's column is the only one (ui-style.md §5)"
  end

  test "keeps the scrollbar's gutter, so a page that scrolls sits where one that does not" do
    assert_match(/:root\s*\{\s*scrollbar-gutter:\s*stable;\s*\}/, BRAIN_CSS.read)
  end

  test "holds an extension's page to the column" do
    assert_match(/\[data-extension-page\] > :not\(\[data-empty\]\)\s*\{\s*max-width:\s*none;\s*margin-inline:\s*0;\s*\}/, BRAIN_CSS.read)
  end

  test "catches page-sized caps and lets card widths through" do
    [ 'class="flex max-w-4xl"', 'class="lg:max-w-5xl"', 'class="max-w-screen-xl"', 'class="max-w-7xl"' ].each do |sample|
      assert_match PAGE_CAP, sample, "missed #{sample}"
    end
    [ 'class="card max-w-2xl"', 'class="max-w-xl"', 'class="max-w-[85%]"', 'class="max-w-full"', 'class="max-w-md"' ].each do |sample|
      assert_no_match PAGE_CAP, sample, "flagged #{sample}"
    end
  end

  private
    def files
      MARKUP.flat_map { Dir[Rails.root.join(it)] }.map { Pathname(it) }.uniq
    end
end
