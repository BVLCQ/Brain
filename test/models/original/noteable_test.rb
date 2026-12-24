require "test_helper"

# The quick note (`inbox.note`, P3-12b): what the owner types is one original of kind `notes` in the inbox, its file the
# text itself, its name the first line. The same bytes are one original (E-16), and the captured event's undo discards
# the note, as the drop's Desfazer does.
class Original::NoteableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "writes a text note as an inbox original of kind notes" do
    travel_to Time.utc(2026, 12, 18, 10) do
      acting_as(:owner) do
        note = Original.note(text: "Forno a lenha custa 18% menos na instalação")

        assert_equal [ "notes", "inbox", "enviado" ], [ note.kind, note.status, note.origin ]
        assert_equal "nota-forno-a-lenha-custa-18-menos-na-instalacao-2026-12-18.md", note.file.filename.to_s
        assert_equal "Forno a lenha custa 18% menos na instalação\n", note.file.download.force_encoding("UTF-8")
        assert note.previously_new_record?
        assert_nil note.discard_reason
      end
    end
  end

  test "keeps accents and the day in its name, and ends the text with a newline" do
    travel_to Time.utc(2026, 12, 18, 10) do
      acting_as(:owner) { @note = Original.note(text: "Conferir fermentação com o Heitor-demo\nsegunda linha") }
    end

    assert_equal "nota-conferir-fermentacao-com-o-heitor-demo-2026-12-18.md", @note.file.filename.to_s
    assert_equal "Conferir fermentação com o Heitor-demo\nsegunda linha\n", @note.file.download.force_encoding("UTF-8")
  end

  test "refuses a blank note, in the model's own words" do
    [ "", " ", "\n", " \u2028 ", "  \u0085 " ].each do |blank|
      error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Original.note(text: blank) } }
      assert_match(/original_captured: a nota está vazia/, error.message, blank.inspect)
    end
    assert_empty Original.where(kind: "notes")
  end

  test "the same note twice is one original, which records nothing the second time (E-16)" do
    acting_as(:owner) { Original.note(text: "Pesar a farinha antes de amassar") }

    assert_no_difference [ -> { Original.count }, -> { Event.count } ] do
      acting_as(:owner) { @again = Original.note(text: "Pesar a farinha antes de amassar") }
    end

    assert_not_predicate @again, :previously_new_record?
  end

  test "an agent alone writes one with its provenance, and its undo discards it like a drop's" do
    travel_to Time.utc(2026, 12, 18, 10) do
      acting_as(:agent) { @note = Original.note(text: "O agente anotou o que o dono disse", **provenance_of(:agent)) }

      event = @note.events.sole
      assert_equal [ "agent", "observado", "SRC-0001" ], [ event.presence, event.prov, event.source ]

      assert_difference -> { Event.count }, 1 do
        acting_as(:agent) { event.undo(**provenance_of(:agent)) }
      end

      assert_equal "descartado", @note.reload.status
      assert_not_nil @note.discard_reason
    end
  end

  test "names a note whose first line has no letter the name can keep by a digest of its own" do
    travel_to Time.utc(2026, 12, 18, 10) do
      acting_as(:owner) do
        @one = Original.note(text: "私はパンが好きです")
        @two = Original.note(text: "きょうも焼きたてを買った")
        @again = Original.note(text: "私はパンが好きです")
      end
    end

    assert_match(/\Anota-[0-9a-f]{8}-2026-12-18\.md\z/, @one.file.filename.to_s)
    assert_match(/\Anota-[0-9a-f]{8}-2026-12-18\.md\z/, @two.file.filename.to_s)
    assert_not_equal @one.file.filename.to_s, @two.file.filename.to_s
    assert_equal @one, @again, "the same bytes are one original (E-16)"
  end

  test "an unattended run writes one like any fact" do
    travel_to Time.utc(2026, 12, 18, 10) do
      acting_as(:unattended) { @note = Original.note(text: "Rotina da noite: nada novo") }
      assert_equal "inbox", @note.status
    end
  end
end
