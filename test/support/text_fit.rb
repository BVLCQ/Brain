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
        for (const match of node.textContent.matchAll(/\S{4,}/g)) {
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

  # At each phone width: no line of the scope runs past the edge (the scope's own closest `edge`, the card it sits
  # in), the card itself stays inside the window, no word splits, and no two text boxes of the scope intersect. The
  # width is set through the device metrics, since a window resize does not change an emulated phone's layout.
  # The override is undone when the measuring ends, in success and in failure alike, by giving back the viewport the
  # test had: the browser keeps an override until the next visit, and what a test measures after this helper is its
  # own screen, not the last width measured here.
  def assert_text_fits(scope, edge, widths: { 390 => 844, 360 => 780 })
    own = page.evaluate_script("[window.innerWidth, window.innerHeight]")
    widths.each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: true)
      check = page.evaluate_script(format(TEXT_FIT_JS, scope.to_json, edge.to_json, edge.to_json))
      assert_empty check["over"], "at #{width} px a line runs past the edge: #{check['over'].inspect}"
      assert_empty check["split"], "at #{width} px a word is split across lines: #{check['split'].inspect}"
      assert_empty check["overlap"], "at #{width} px two text boxes intersect: #{check['overlap'].inspect}"
    end
  ensure
    if own && page.driver.browser
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: own[0], height: own[1], deviceScaleFactor: 1, mobile: true)
    end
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
