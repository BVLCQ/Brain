require "test_helper"

# The b-* layer stays small and every selector is used (docs/design/ui-style.md §6): a b-* class brain.css defines that
# no view, helper or Stimulus controller applies is a phantom, and is deleted.
class BSelectorsReferencedTest < ActiveSupport::TestCase
  BRAIN_CSS = Rails.root.join("app/assets/tailwind/brain.css")
  USERS = %w[
    app/views/**/*.erb
    app/helpers/**/*.rb
    app/javascript/**/*.js
    extensions/*/app/views/**/*.erb
    extensions/*/app/helpers/**/*.rb
    extensions/*/app/javascript/**/*.js
  ].freeze
  B_CLASS = /(?<![\w-])b-[a-z0-9]+(?:-[a-z0-9]+)*(?![\w-])/

  test "defines the b-* layer in brain.css" do
    assert_includes defined_selectors, "b-code"
  end

  test "applies every b-* selector brain.css defines" do
    used = used_classes

    assert_empty defined_selectors - used, "b-* selectors no view, helper or controller applies (ui-style.md §6)"
  end

  test "defines every b-* class the views apply" do
    assert_empty used_classes - defined_selectors, "b-* classes applied but defined nowhere in brain.css"
  end

  private
    def defined_selectors
      BRAIN_CSS.read.gsub(%r{/\*.*?\*/}m, "").scan(/\.(b-[a-z0-9-]+)/).flatten.uniq
    end

    def used_classes
      USERS.flat_map { Dir[Rails.root.join(it)] }.flat_map { File.read(it).scan(B_CLASS) }.uniq
    end
end
