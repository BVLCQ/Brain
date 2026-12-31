require "test_helper"

# Where Brain's own scripts make HTML of a string (docs/engineering/testing.md §5). Each is named here with why no text of the owner's or of
# an agent's can reach it as HTML; anything else draws with textContent, a template's clone or replaceChildren.
class HtmlSinksTest < ActiveSupport::TestCase
  ALLOWED = {
    "app/javascript/controllers/combobox_controller.js" => "the options the server drew and escaped, from the field's own address",
    "app/views/phones/show.html.erb" => "read and never drawn: whether the pairing page now shows something else"
  }.freeze
  # A property set (by its name, in brackets, or as a key of an object to assign) or a function called, `?.` too. It reads one line at a time, and
  # knows no other name for either: `const write = document.write` is for who reviews the diff.
  SINK = /\b(?:innerHTML|outerHTML|srcdoc)["'`]?\]?\s*(?:(?:\+|\|\||&&|\?\?)?=(?![=>])|:)|
    \b(?:insertAdjacentHTML|createContextualFragment|parseFromString|setHTMLUnsafe|parseHTMLUnsafe|renderStreamMessage|execCommand|eval|Function)["'`]?\]?\s*(?:\?\.)?\(|
    \bdocument(?:\.|\?\.|\[["'`])write|["'`]javascript:/x

  test "makes HTML of a string only where it is named, once in each" do
    found = files.flat_map { |path| File.foreach(path).grep(SINK).map { Pathname(path).relative_path_from(Rails.root).to_s } }

    assert_equal ALLOWED.keys.sort, found.sort
  end

  test "sees the ways of writing one that a line can show, and none in what only reads" do
    [ "a.innerHTML = b", "a.innerHTML += b", "a.innerHTML ||= b", "a.innerHTML ??= b", "a.innerHTML &&= b", "a.outerHTML=b", "a['innerHTML'] = b", 'a["outerHTML"] = b',
      "Object.assign(a, { innerHTML: b })", "Object.assign(a, { 'innerHTML': b })", "a.insertAdjacentHTML('x', b)", "a.insertAdjacentHTML?.('x', b)", "a['insertAdjacentHTML'](b, c)",
      "new DOMParser().parseFromString(b, c)", "document.write(b)", "document.writeln(b)", "document['write'](b)", "range.createContextualFragment(b)", "a.setHTMLUnsafe(b)",
      "frame.srcdoc = b", "eval(b)", "new Function(b)", "Function(b)", "Turbo.renderStreamMessage(b)", "a.href = 'javascript:' + b" ].each { assert_match SINK, it }
    [ "a.innerHTML", "a.innerHTML === b", "a.innerHTML == b", "a.innerHTML !== b", "b(a.innerHTML)", "a.textContent = b", "retrieval(b)", "function (b) {", "isFunction(b)" ].each { assert_no_match SINK, it }
  end

  private
    def files = Dir[Rails.root.join("{app,extensions}/**/*.{js,erb}"), Rails.root.join("lib/**/*.js"), Rails.root.join("public/**/*.html")]
end
