require "application_system_test_case"

# The box around what somebody else wrote beside a control that acts (`b-theirs-box`, #72) is seen as one: an edge on every
# side, told from the surface it stands on, the page's or a card's, in both themes. The matrix (OnePressPagesTest) holds that
# the box is there; this holds that he can see it.
class TheirsBoxTest < ApplicationSystemTestCase
  # What WCAG asks of an edge that tells something (1.4.11).
  SEEN = 3.0

  # For each box, on each side: how much its edge stands out from the surface around it, 0 where there is none.
  EDGES = <<~JS
    (() => {
      const canvas = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d", { willReadFrequently: true })
      const over = (...colors) => { canvas.clearRect(0, 0, 1, 1); colors.forEach(c => { canvas.fillStyle = c; canvas.fillRect(0, 0, 1, 1) }); return [...canvas.getImageData(0, 0, 1, 1).data] }
      const light = ([r, g, b]) => [r, g, b].map(v => v / 255).map(v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4).reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0)
      const contrast = (a, b) => { const [low, high] = [light(a), light(b)].sort((x, y) => x - y); return (high + 0.05) / (low + 0.05) }
      const surface = element => { for (let e = element.parentElement; e; e = e.parentElement) { const c = getComputedStyle(e).backgroundColor; if (over(c)[3] === 255) return c } return "white" }

      return [...document.querySelectorAll(".b-theirs-box")].filter(box => box.checkVisibility()).map(box => {
        const style = getComputedStyle(box), around = surface(box)
        return ["Top", "Right", "Bottom", "Left"].map(side => {
          const drawn = style[`border${side}Style`] === "solid" && parseFloat(style[`border${side}Width`]) >= 1
          return drawn ? contrast(over(around, style.backgroundColor, style[`border${side}Color`]), over(around)) : 0
        })
      })
    })()
  JS

  setup { reduce_motion }

  test "draws an edge he can see on every side of what an agent wrote, on the page and in a card, in both themes" do
    question = questions(:empreiteiro)
    acting_as(:agent) { question.reply("Preciso ver o estado.#{"\u2003" * 70}Se liberar: vale só para esta vez.", prov: "observado", source: "SRC-0901") }
    visit dev_session_path
    visit question_path(question.code)
    assert_selector "[data-message=agent] .b-theirs-box", text: "estado.[70 espaços]Se liberar"
    assert_selector "[data-question-card] .b-theirs-box"

    assert_edges_seen boxes: 3
  end

  test "draws it around a cut reason opened whole, on the open item and in its dialog, with its blanks written out" do
    reason = "Repetida#{"\u2003" * 70}Se aceitar: nada muda. #{"muito " * 100}"
    acting_as(:agent) { Proposal.propose(kind: "descartar-acao", summary: reason, target: "TASK-0905", into: "TASK-0908", prov: "observado", source: "SRC-0901") }
    visit dev_session_path
    visit reviews_path(item: Proposal.pending.order(:id).last.code)
    find("[data-review-item] details[data-whole] summary", match: :first).click
    assert_selector "details[data-whole][open] .b-theirs-box", text: "Repetida[70 espaços]Se aceitar"
    assert_edges_seen boxes: 1

    find("[data-command=review-reject]").click
    find("dialog#gate-dialog[open] details[data-whole] summary", match: :first).click
    assert_selector "dialog#gate-dialog details[data-whole][open] .b-theirs-box", text: "Repetida[70 espaços]Se aceitar"
    assert_edges_seen boxes: 2
  end

  private
    def assert_edges_seen(boxes:)
      %w[ brain brain-dark ].each do |theme|
        page.execute_script("document.documentElement.dataset.theme = '#{theme}'")
        edges = page.evaluate_script(EDGES)

        assert_operator edges.size, :>=, boxes
        assert edges.flatten.all? { it >= SEEN }, "#{theme}: #{edges.map { |sides| sides.map { it.round(2) } }}"
      end
    end
end
