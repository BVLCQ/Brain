# The demo's card on Boas-vindas, its band, and its tabs' names (P-17, P8-04l).
module DemoHelper
  # The tab's name. The demo's says so first: beside his own Brain's tab, both would read "Início". What is open over the page comes before
  # the page's own name, since a screen reader says the title first and the form has the focus (WCAG 2.4.2).
  def page_title
    over = (@gate || @form)&.title || content_for(:dialog_title)
    title = safe_join([ over, content_for(:title) || t("app_name", default: "Brain") ].compact_blank, " · ")
    Demo.inside? ? t("demo.page_title_html", title:) : title
  end

  # What the card's poll compares, so the page is drawn again when the demo's state or step changes.
  def demo_signature(state, step)
    [ state || "none", *step ].join("-")
  end

  # When the demo ends by itself: the time, with its day when that is not today.
  def demo_end(demo)
    demo.ends_at&.then do |at|
      t(at.to_date == Current.today ? "demo.ends.today" : "demo.ends.other_day", day: day_label(at.to_date), time: at.strftime("%H:%M"))
    end
  end
end
