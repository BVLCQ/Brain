require "test_helper"
require_relative "../support/generated"

# What he types for a day and for an effort (E-15), under generated input (P10-01b): whatever it is, the answer is a day, a number of
# minutes, nothing, or a refusal in words, at once; what Brain writes it reads back; and the way it was typed changes nothing.
class TypedTextGeneratedTest < ActiveSupport::TestCase
  include Generated

  DAYS = [ "hoje", "amanhã", "amanha\u0303", "HOJE", "seg", "sexta-feira", "Terça", "sábado", "+3d", "+", "999", "d", "20/10", "29/02", "31/04", "/", "2027", "2026-12-20", "0000-01-01", "9999-12-31", "1582-10-10", "-feira" ].freeze
  EFFORTS = [ "90m", "2h", "1h30", "45 min", "1d", "365d", "h", "m", "min", "30", "0", "9" * 30, "1,5", "-" ].freeze
  SPACES = [ " ", "\t", "\n", "\r\n", "\u0085", "\u00A0", "\u2007", "\u202F", "\u2028", "\u2029", "\u3000" ].freeze

  test "answers a day, nothing or a refusal in words, whatever is typed" do
    for_generated(400, ->(random) { strange_text(random, DAYS, most: 5) }) do |text|
      assert_answers(text, Date) { DueDate.parse(text) }
      assert_shown "due", text
    end
  end

  test "answers minutes, nothing or a refusal in words, whatever is typed" do
    for_generated(400, ->(random) { strange_text(random, EFFORTS, most: 5) }) do |text|
      assert_answers(text, Integer) { Effort.parse(text) }
      assert_shown "effort", text
    end
  end

  test "reads back every day and every effort as Brain writes them" do
    for_generated(300, ->(random) { [ random.rand(3_652_425), random.rand(0..[ 59, Effort::MAX_MINUTES ].sample(random:)) ] }) do |days, minutes|
      day = Date.new(0) + days
      written = [ day.iso8601, day.strftime("%d/%m/%Y"), *(day.strftime("%d/%m") if day.year == Current.today.year) ]

      assert_equal [ day ], written.map { DueDate.parse(it) }.uniq
      assert_equal day, Task.new(due_on: day).tap { it.due_on = it.due_on_for_database }.due_on
      assert_equal minutes, Effort.parse(Effort.format(minutes))
      assert_equal minutes, Effort.parse(Form::Preview.read("effort", minutes.to_s).label)
    end
  end

  test "reads the same in any case, either form of the accents and any space around" do
    from = ->(random) { [ [ DAYS, EFFORTS ].flatten.sample(random:), SPACES.sample(random.rand(3), random:).join, SPACES.sample(random.rand(3), random:).join, %i[ upcase downcase swapcase capitalize ].sample(random:), %i[ nfc nfd ].sample(random:) ] }

    for_generated(300, from) do |plain, before, after, letters, form|
      typed = "#{before}#{plain.public_send(letters).unicode_normalize(form)}#{after}"
      [ DueDate, Effort ].each { |reader| assert_equal answer_of(reader, plain), answer_of(reader, typed) }
    end
  end

  test "counts from the day it is where he is, at any instant of any zone" do
    zones = ActiveSupport::TimeZone.all
    from = ->(random) { [ random.rand(zones.size), random.rand(4_000_000_000), random.rand(1000), DueDate::WEEKDAYS.keys.sample(random:) ] }

    for_generated(200, from) do |zone, seconds, ahead, weekday|
      Current.set(zone: zones[zone]) do
        travel_to Time.at(seconds) do
          today = Time.at(seconds).in_time_zone(zones[zone]).to_date
          assert_equal [ today, today + 1, today + ahead ], [ "hoje", "amanhã", "+#{ahead}d" ].map { DueDate.parse(it) }
          assert_includes 1..7, (DueDate.parse(weekday) - today).to_i
        end
      end
    end
  end

  test "finds the days written in a text of his, and no other, without falling" do
    pieces = [ "até", "dia", "1/2", "31/12", "29/02/2028", "2027-02-30", "2027-03-01", "5 de março", "1o de fev. 2027", " de ", ".", "/", "-", "12.3.27", "99", "não" ]
    for_generated(200, ->(random) { strange_text(random, pieces, most: 10) }) do |text|
      source = Setup::PlanDraft::Source.new(text.scrub)

      assert_includes [ true, false ], source.names?(Date.new(2027, 3, 1))
      assert_includes [ true, false ], source.says?("5 de março") && source.denies?("dia")
    end
  end

  private
    def answer_of(reader, text)
      reader.parse(text) || :nothing
    rescue Brain::Error::Validation
      :refused
    end

    def assert_answers(text, kind)
      answer = yield
      assert answer.nil? || answer.is_a?(kind), "answered #{answer.inspect}"
    rescue Brain::Error::Validation => refusal
      assert_says refusal.message
      assert refusal.details.to_json
    end

    def assert_shown(kind, text)
      read = Form::Preview.read(kind, text)
      assert_says read.label
      assert read.to_h.to_json
    end

    def assert_says(words)
      assert words.valid_encoding? && words.present?, "said #{words.inspect}"
    end
end
