# Icons: Heroicons (vendored)

- **Set:** Heroicons, outline, 24 px (`optimized/24/outline/`), the one icon set (docs/design/ui-style.md §9).
- **Version:** v2.2.0, from github.com/tailwindlabs/heroicons at that tag.
- **Licence:** MIT (`LICENSE`, unmodified).
- **Rule:** only the icons a view uses are vendored, unmodified. `icon("name")` (`app/helpers/icons_helper.rb`) inlines
  them so they take the text colour; an icon carries a text label next to it or `label:`.
