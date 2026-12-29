# A quick note no agent has read. The fixtures' facts name SRC-0001 and SRC-0002 as their source, the codes the first originals a test
# makes would take, so the note's comes after the fixtures' own.
module QuickNotes
  def quick_note(text = "Pesar a farinha antes de amassar", by: :owner)
    IdSequence.claim("SRC-0950")
    acting_as(by) { Original.note(text:, **(by == :owner ? {} : provenance_of(by))) }
  end
end
