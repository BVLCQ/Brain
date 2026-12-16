# The one icon set: Heroicons v2.2.0, outline 24, vendored in app/assets/images/icons/ (ui-style.md §9). Icons are
# inlined so they take the text colour, and read once per boot.
module IconsHelper
  ICONS = Dir[Rails.root.join("app/assets/images/icons/*.svg")].to_h do |path|
    # The vendored files are trusted, unmodified Heroicons; only their <path> elements are kept.
    [ File.basename(path, ".svg"), File.read(path)[%r{<svg[^>]*>(.*)</svg>}m, 1].strip.html_safe ]
  end.freeze

  # Decorative unless labelled: an icon without `label:` sits next to visible text and is hidden from screen readers.
  def icon(name, label: nil, **options)
    paths = ICONS.fetch(name.to_s) { raise ArgumentError, "no vendored icon named #{name.inspect}" }
    accessible = label ? { role: "img", aria: { label: label } } : { aria: { hidden: true } }

    tag.svg paths, xmlns: "http://www.w3.org/2000/svg", viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
      "stroke-width": "1.5", **accessible, **options
  end
end
