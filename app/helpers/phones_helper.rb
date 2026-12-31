# Configurações › Celular in words: a phone's standing and last use, and the QR of the address that lets one in.
module PhonesHelper
  # Fewer days than this and the page says when the phone goes out by itself.
  SOON = 7

  # What the way's extension says beside a press of his: its words are Brain's when it ships with Brain, and marked as somebody's when not.
  def way_words(text) = text && (@phones.offer.official ? text : theirs(text))

  # Its title inside a sentence, told apart the same way.
  def way_name(offer) = offer.official ? offer.title : Gate::Line.theirs(offer.title).to_s

  # `in`, `unused` (out by itself, after so long without use) or `shut` (by a copy that was restored).
  def phone_standing(device)
    if device.let_in? then "in"
    elsif device.status == "autorizado" then "unused"
    else "shut"
    end
  end

  def phone_said(device)
    standing = phone_standing(device)
    days = device.session_ends_at ? ((device.session_ends_at - Time.current) / 1.day).ceil : 0
    ends = standing != "in" ? standing : days > SOON ? "far" : "soon"

    [ t("used", scope: "configurations.phones.said", at: phone_day(device.last_used_at || device.created_at)),
      t("since", scope: "configurations.phones.said", day: relative_day(device.created_at.in_time_zone(Current.zone).to_date)),
      t(ends, scope: "configurations.phones.said", count: days, days: Device::Access::UNUSED_FOR.in_days.to_i) ].join(" · ")
  end

  # Drawn dark on light in both themes, which a camera needs. It is a picture for the camera alone: what it says is written beside it.
  def phone_qr(address)
    code = Phone::Qr.new(address)
    tag.div class: "w-56 shrink-0 rounded-box border border-base-300 bg-base-100 p-1 text-base-content", data: { theme: "brain", phones_qr: true } do
      tag.svg tag.path(d: code.path), viewBox: "0 0 #{code.side} #{code.side}", class: "h-auto w-full fill-current", role: "img", aria: { label: t("configurations.phones.qr") }, "shape-rendering": "crispEdges"
    end
  end

  # What the pages with no stylesheet need of the two themes (layouts/phone), read where the colours live.
  COLOURS = %w[ color-scheme --color-base-100 --color-base-200 --color-base-300 --color-base-content --color-primary --color-primary-content --color-error --brain-field-edge --brain-muted ].freeze

  def phone_colours
    light, dark = PhonesHelper.colours
    ":root { #{light} } @media (prefers-color-scheme: dark) { :root { #{dark} } }"
  end

  def self.colours
    @colours ||= Rails.root.join("app/assets/tailwind/themes.css").read.scan(/^@plugin [^{]+\{(.*?)^\}/m).map do |(theme)|
      COLOURS.map { |name| "#{name}: #{theme[/^\s*#{name}: ([^;]+);/, 1]};" }.join(" ")
    end
  end

  private
    def phone_day(time)
      at = time.in_time_zone(Current.zone)
      at.to_date == Current.today ? t("configurations.phones.said.today", time: at.strftime("%H:%M")) : relative_day(at.to_date)
    end
end
