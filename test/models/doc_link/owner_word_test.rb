require "test_helper"

# The rule of DocLink::OwnerWord held over sequences of acts nobody picked by hand (#71): every voice, two records, two
# documents in several spellings, documents that look alike and are not one, and every act that links, unlinks, lists, takes off, undoes or redoes. The seeds are
# fixed, so a failure prints the steps that lead to it and gives them again. What the owner decided is kept here from the
# acts themselves, never asked of the class under test.
class DocLink::OwnerWordTest < ActiveSupport::TestCase
  include TaskTestHelper

  # Long sequences over everything, many short ones over what an import may bring (#import_twice), and some over documents
  # that look alike.
  SEEDS = 1..12
  STEPS = 30
  IMPORTED_SEEDS = 1001..1050
  IMPORTED_STEPS = 7
  ALIKE_SEEDS = 2001..2050
  ALIKE_STEPS = 12
  RECORDS = %w[ PROC-0091 OPP-0092 ].freeze
  KEYS = %w[ 1abcdefghijklmnop 1qrstuvwxyzabcdef ].freeze
  DOCUMENTS = [ *KEYS.map { [ it, "https://docs.google.com/document/d/#{it}/edit", "https://drive.google.com/open?id=#{it}", "https://docs.google.com/document/d/%31#{it[1..]}/view" ] },
    %w[ SRC-0901 src-901 SRC-901 ] ].freeze
  # Each is a document of its own, one link each. In a DOUBTFUL family any may be another's other address, so what the
  # owner took off closes them all to an agent alone; in a TOLD_APART one, only itself.
  DOUBTFUL = [
    %w[ https://padaria.com/quadro#pedido-12 https://padaria.com/quadro#pedido-13 https://www.padaria.com/quadro/ ],
    %w[ https://mail.google.com/mail/u/0/#inbox/FMfcgzQXJWDsKmvPLNdbTRGvBcDfGhJk https://mail.google.com/mail/u/0/#all/FMfcgzQXJWDsKmvPLNdbTRGvBcDfGhJk ]
  ].freeze
  TOLD_APART = [
    %w[ https://mail.google.com/mail/u/0/#inbox/FMfcgzQXJWDsKmvPLNdbTRGvBcDfGhJk https://mail.google.com/mail/u/0/#inbox/FMfcgzQXKDkLmNpQrStVwXzBcDfGhJkL ],
    %w[ https://keep.google.com/#NOTE/1Y0Nek_bR7dQxWv3mKpLzTgHs https://keep.google.com/#NOTE/1Zq4pTnC-8sVyJf2hGdRwXkMb ],
    %w[ https://padaria.com/a%E7o.pdf https://padaria.com/ao.pdf ]
  ].freeze
  ALIKE = [ *DOUBTFUL, *TOLD_APART ].freeze
  PLACES = [ *DOCUMENTS, *ALIKE.flatten.uniq.map { [ it ] } ].freeze
  VOICES = %i[ owner owner owner relay agent agent unattended ].freeze
  ACTS = %i[ link link watch watch unlink unlink undo undo undo undo_together list take_off undo_source ].freeze
  HIS = %i[ owner relay ].freeze

  test "holds what the owner decided through any sequence of acts, whoever else acts" do
    acting_as(:owner) { %i[ processes opportunities google ].each { extensions(it).turn_on } }
    done = Hash.new(0)

    [ *SEEDS, *IMPORTED_SEEDS, *ALIKE_SEEDS ].each do |seed|
      ActiveRecord::Base.transaction(requires_new: true) do
        play Random.new(seed), done
        raise ActiveRecord::Rollback
      end
    end

    ACTS.uniq.each { |act| assert_operator HIS.sum { done[[ it, act ]] }, :>, 0, "the owner never got to #{act}: the sequences prove nothing of it" }
    assert_operator done[[ :relay, :watch ]], :>, 0
    %i[ agent unattended ].each do |voice|
      %i[ link unlink undo ].each { |act| assert_operator done[[ voice, act ]], :>, 0, "#{voice} never got to #{act} what is its own" }
      assert_operator done[[ voice, :refused ]], :>, 0
      %i[ watch list take_off undo_source ].each { |act| assert_equal 0, done[[ voice, act ]], "#{voice} did #{act}" }
    end
  end

  private
    def play(random, done)
      @decided, @off, @his, @taken_off, @steps = {}, Set.new, Set.new, nil, [ "seed #{random.seed}" ]
      @records, @documents, @acts, steps = RECORDS, PLACES, ACTS, STEPS
      case random.seed
      when IMPORTED_SEEDS then import_twice(random); steps = IMPORTED_STEPS
      when ALIKE_SEEDS then meet_alike(random); steps = ALIKE_STEPS
      end

      steps.times do
        voice, act = VOICES.sample(random:), @acts.sample(random:)
        @links, @sources = links, sources
        since = Event.maximum(:id).to_i

        result = perform(voice, act, random)
        next if result.nil?

        @steps << "#{voice} #{act} #{result}"
        done[[ voice, result == :refused ? :refused : act ]] += 1
        hold_the_page(since)
        remember(since) if voice.in?(HIS)
        hold_the_rule(voice, act)
      end
    end

    # What an import may bring and no act of Brain's makes: two rows of one document on a record, in two spellings, with no
    # event of Brain 3's to say whose they are. These sequences play the acts of a link alone, on that one document, so
    # that they meet on it, and they are short, since the second row goes once.
    def import_twice(random)
      @records, @documents, @acts = RECORDS.first(1), [ DOCUMENTS.sample(random:) ], %i[ link unlink undo ]
      @documents.sole.first(2).each { DocLink.create!(target_code: @records.sole, kind: "outro", ref: it, linked_on: Current.today) }
      @steps << "an import brought two rows of #{@documents.sole.first}"
    end

    # The acts of a link alone, on one record, over one family of documents that look alike.
    def meet_alike(random)
      family = ALIKE[random.seed % ALIKE.size]
      @records, @documents, @acts = RECORDS.first(1), family.map { [ it ] }, %i[ link link unlink undo ]
      @steps << "documents that look alike: #{family.join(" ")}"
    end

    # The act, or nil when there is nothing to do it to. A refusal is an answer; any other error fails the test.
    def perform(voice, act, random)
      by = provenance_of(voice)
      target, ref = @records.sample(random:), @documents.sample(random:).sample(random:)
      ref = DOCUMENTS.first(2).sample(random:).sample(random:) if act == :watch && @documents.many?

      subject =
        case act
        when :unlink then DocLink.order(:id).to_a.sample(random:)
        when :take_off then Source.order(:id).to_a.sample(random:)
        when :undo then undoable("DocLink").sample(random:)
        when :undo_source then undoable("Source").sample(random:)
        when :undo_together then @taken_off&.then { |ids| Event.find(ids) }
        else true
        end
      return if subject.blank?

      acting_as(voice) do
        case act
        when :link then DocLink.link(target:, kind: %w[ outro playbook ].sample(random:), ref:, **by).then { "#{target} #{ref}" }
        when :watch then DocLink.link(target:, kind: "playbook", ref:, watch: true, **by).then { "#{target} #{ref}" }
        when :unlink then subject.unlink(**by).then { "#{subject.target_code} #{subject.ref}" }
        when :list then KEYS.sample(random:).then { |key| Source.add(kind: "drive-doc", key:, **by).key }
        when :take_off then take_off(subject, by)
        when :undo, :undo_source then subject.undo(**by).then { "#{subject.action} ##{subject.id}" }
        when :undo_together then Event.undo_together(subject, **by).then { "Tirar" }
        end
      end
    rescue Brain::Error
      :refused
    end

    # Tirar on Fontes, and what its toast's Desfazer takes back whole.
    def take_off(source, by)
      since = Event.maximum(:id).to_i
      source.remove(**by)
      @taken_off = Event.where(id: (since + 1)..).ids
      source.key
    end

    def undoable(type)
      events = Event.where(eventable_type: type).order(:id).to_a
      states = Event.undo_states(events)
      events.select { states[it.id] == :undoable }
    end

    # What this act of the owner's decided: the links it left as they now are, and the sources he put or asked back by
    # himself, never one that came with a link.
    def remember(since)
      Event.where(id: (since + 1)..).order(:id).each do |event|
        case event.action
        when /\Adoc_/
          place = place_of(event.particulars.values_at("after", "before").compact.first)
          @decided[place] = links[place]
          event.action == "doc_unlinked" ? @off.add(place) : @off.delete(place)
        when "source_added"
          @his << event.particulars.dig("source", "key") if event.particulars["link"].nil?
        end
      end
    end

    # No document leaves a record but by an unlink of its own, and a link never turns into another document's.
    def hold_the_page(since)
      unlinked = Event.where(id: (since + 1)..).where(action: "doc_unlinked").pluck(:eventable_id)
      left = @links.flat_map { |place, rows| rows.map { it["id"] } - links[place].map { it["id"] } }
      assert_empty left - unlinked, story("a document left the record with nobody unlinking it")
    end

    def hold_the_rule(voice, act)
      if !voice.in?(HIS)
        assert_empty closed_places & (links.keys - @links.keys), story("linked what may be a document the owner took off")
        # Off a record, a document may only go further off: a second row of it is the agent's to take away, never to write.
        @decided.each do |place, rows|
          kept = @off.include?(place) ? (links[place] - rows).empty? : links[place] == rows
          assert kept, story("changed what the owner decided on #{place}: #{rows} is now #{links[place]}")
        end
        assert_equal @sources, sources, story("touched Fontes")
      end
      if act.in?(%i[ link watch unlink undo ])
        gone = @sources.keys - sources.keys
        assert_empty gone & @his.to_a, story("took a source the owner put or asked back")
      end
      DocLink.find_each { assert_equal it.watch, it.watched_source.present?, story("a watched link without its source, or the other way") }
      unwatched = Source.where.not(id: DocLink.select(:watched_source_id).where.not(watched_source_id: nil)).pluck(:key)
      assert_empty unwatched - @his.to_a, story("a source a link made is left with nothing watching it")
      links.each { |place, rows| assert_operator rows.size, :<=, [ @links[place].size, 1 ].max, story("one document linked twice on a record") }
    end

    # The places closed to an agent alone: each the owner took off, and whatever may be it.
    def closed_places
      @off.flat_map do |target, place|
        ref = PLACES[place].first
        families = DOUBTFUL.select { it.include?(ref) }.flatten
        [ ref, *families ].uniq.map { |alike| [ target, PLACES.index { it.include?(alike) } ] }
      end.uniq
    end

    def story(words)
      "#{words}\n  #{@steps.join("\n  ")}"
    end

    # The rows of each document on each record; none for one that is not linked.
    def links
      Hash.new([].freeze).merge(DocLink.order(:id).group_by { place_of("target" => it.target_code, "ref" => it.ref) }.transform_values { |rows| rows.map { it.attributes.except("updated_at") } })
    end

    def sources
      Source.order(:id).to_h { [ it.key, it.attributes.except("updated_at") ] }
    end

    def place_of(state)
      [ state["target"], PLACES.index { it.include?(state["ref"]) } ]
    end
end
