# The demo's card on Boas-vindas, its band, and its tabs' names (P-17, P8-04l).
module DemoHelper
  # The tab's name. The demo's says so first: beside his own Brain's tab, both would read "Início".
  def page_title
    title = content_for(:title) || t("app_name", default: "Brain")
    Demo.inside? ? t("demo.page_title", title:) : title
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
