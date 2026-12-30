# Brain's answer to a line cut off at a card's edge or a label drawn over another text (P3-12b's phone test, made
# shared by P5-10b): every text node of the scope is measured with Range#getClientRects against the edge box, and
# every pair of text boxes of the scope is checked for intersection. Measured at 390 and again at 360, for wider
# phone fonts. A fixed overlay of the shell (the toasts, E-11) is not a text of the scope, and is not measured here.
module TextFit
  TEXT_FIT_JS = <<~JS
    (function() {
      const scope = document.querySelector(%s);
      const edge = (scope.closest(%s) || document.querySelector(%s)).getBoundingClientRect();
      const out = { over: [], split: [], overlap: [] }, boxes = [];
      if (edge.right > window.innerWidth + 0.5) out.over.push("the card itself runs past the window: " + Math.round(edge.right));
      const walker = document.createTreeWalker(scope, NodeFilter.SHOW_TEXT);
      let node;
      while ((node = walker.nextNode())) {
        if (!node.textContent.trim()) continue;
        const range = document.createRange();
        range.selectNodeContents(node);
        for (const rect of range.getClientRects()) {
          if (rect.width <= 0 || rect.height <= 0) continue;
          if (rect.right > edge.right + 0.5) out.over.push(node.textContent.trim().slice(0, 40));
          boxes.push([node.textContent.trim().slice(0, 30), rect]);
        }
        for (const match of node.textContent.matchAll(/\\S{4,}/g)) {
          const word = document.createRange();
          word.setStart(node, match.index);
          word.setEnd(node, match.index + match[0].length);
          if (word.getClientRects().length <= 1) continue;
          let at = match.index, whole = true;
          for (const part of match[0].split(/(?<=-)/)) {
            const partRange = document.createRange();
            partRange.setStart(node, at);
            partRange.setEnd(node, at + part.length);
            if (partRange.getClientRects().length !== 1) { whole = false; break; }
            at += part.length;
          }
          if (!whole) out.split.push(match[0]);
        }
      }
      for (const [a, ra] of boxes) for (const [b, rb] of boxes) {
        if (a !== b && ra.left < rb.right && rb.left < ra.right && ra.top < rb.bottom && rb.top < ra.bottom) out.overlap.push([a, b]);
      }
      return { over: out.over, split: out.split, overlap: out.overlap };
    })()
  JS

  WIDTHS = { 390 => 844, 360 => 780 }.freeze

  # At each phone width: no line of the scope runs past the edge (the scope's own closest `edge`, the card it sits
  # in), the card itself stays inside the window, no word splits, and no two text boxes of the scope intersect.
  def assert_text_fits(scope, edge, widths: WIDTHS)
    at_phone_widths(widths) do |width|
      check = page.evaluate_script(format(TEXT_FIT_JS, scope.to_json, edge.to_json, edge.to_json))
      assert_empty check["over"], "at #{width} px a line runs past the edge: #{check['over'].inspect}"
      assert_empty check["split"], "at #{width} px a word is split across lines: #{check['split'].inspect}"
      assert_empty check["overlap"], "at #{width} px two text boxes intersect: #{check['overlap'].inspect}"
    end
  end

  # The page laid out at each width in turn. The width is set through the device metrics, since a window resize does not
  # change an emulated phone's layout, and the page is asked for it back.
  # The override is undone when the measuring ends, in success and in failure alike: the browser keeps one for every test
  # after this, and no resize of the window changes the page under it. A phone's own screen is an override too, so it is
  # given back; a computer's window is let go.
  def at_phone_widths(widths = WIDTHS)
    own = page.evaluate_script("[window.innerWidth, window.innerHeight]")
    widths.each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: true)
      assert_equal width, page.evaluate_script("window.innerWidth"), "the page is laid out at the width asked for"
      yield width
    end
  ensure
    if own && own[0] >= 500
      page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    elsif own
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: own[0], height: own[1], deviceScaleFactor: 1, mobile: true)
    end
  end

  # The page's words, while the block measures, in the widest letters a computer may draw them in: one with no interface font,
  # as CI's image, falls to Liberation Mono. Courier New, on every Mac, is as wide to the pixel.
  WIDE_LETTERS = %(body { font-family: "Liberation Mono", "Courier New", monospace !important })
  # This computer's own letters, each 0.12em further from the next.
  SPACED_LETTERS = "* { letter-spacing: 0.12em !important }"

  def with_wide_letters(letters = WIDE_LETTERS)
    page.execute_script(<<~JS, letters)
      window.wideLetters = new CSSStyleSheet()
      wideLetters.replaceSync(arguments[0])
      document.adoptedStyleSheets.push(wideLetters)
    JS
    yield
  ensure
    page.execute_script("document.adoptedStyleSheets = document.adoptedStyleSheets.filter((sheet) => sheet !== window.wideLetters)")
  end

  # Every control of the scope stands whole inside the screen, and inside any box of its own that scrolls sideways, at each
  # phone width, with this computer's letters and with the widest ones (#396).
  def assert_controls_in_reach(scope)
    at_phone_widths do |width|
      assert_no_control_past scope, "at #{width} px"
      with_wide_letters { assert_no_control_past scope, "at #{width} px, in wide letters" }
    end
  end

  def assert_no_control_past(scope, where)
    controls, past = page.evaluate_script(<<~JS, scope)
      ((scope) => {
        const controls = [ ...document.querySelectorAll(`${scope} :is(a, button, input:not([type=hidden]), select, summary)`) ].filter((control) => control.checkVisibility())
        const past = controls.filter((control) => {
          const { left, right } = control.getBoundingClientRect()
          let from = 0, to = innerWidth
          for (let box = control.parentElement; box; box = box.parentElement) {
            if (getComputedStyle(box).overflowX === "visible") continue
            const edges = box.getBoundingClientRect()
            from = Math.max(from, edges.left)
            to = Math.min(to, edges.right)
          }
          // A join lays its parts one pixel over each other.
          return left < from - 1 || right > to + 1
        })
        return [ controls.length, past.map((control) => control.outerHTML.slice(0, 120)) ]
      })(arguments[0])
    JS
    assert_operator controls, :>, 0, "#{scope} has controls"
    assert_empty past, "#{scope}, #{where}"
  end

  # The strip fades at the side its `data-more` names.
  def assert_shaded(strip)
    assert_match(/linear-gradient/, find(strip).evaluate_script("getComputedStyle(this).maskImage"))
  end

  # Every part of a table's rows (a word, a code, a button) stands inside the window, and none is cut in a box of its own,
  # with this computer's letters and with wider ones, as CI's Linux draws them.
  def assert_rows_fit(scope)
    assert_page_settled
    %w[ normal 0.12em ].each do |spacing|
      past = page.evaluate_script(<<~JS, "#{scope} tbody tr", spacing)
        ((rows, spacing) => {
          const letters = new CSSStyleSheet()
          letters.replaceSync(`* { letter-spacing: ${spacing} !important; transition: none !important }`)
          document.adoptedStyleSheets.push(letters)
          const past = [ ...document.querySelectorAll(`${rows}, ${rows} *`) ].filter((part) => {
            const { left, right } = part.getBoundingClientRect()
            const cut = getComputedStyle(part).display !== "inline" && part.scrollWidth > part.clientWidth + 1
            return part.checkVisibility() && (left < 0 || right > innerWidth || cut)
          }).map((part) => part.outerHTML.slice(0, 120))
          document.adoptedStyleSheets.pop()
          return past
        })(arguments[0], arguments[1])
      JS
      assert_empty past, "#{scope}, letter spacing #{spacing}"
    end
  end
end
