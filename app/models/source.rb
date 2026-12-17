# A source on Fontes (G-03): only listed sources are ever read. A windowed source looks back `<n>` hours, days or
# weeks, at most 14 days; documents and repositories are read on change instead (spec/07 §7). Adding, editing or
# removing a source is the present owner's (spec/07 §7; Brain 2's `watch` refused the agent and the nightly run,
# watch.py:400-403): an agent relays him, and an unattended run never changes what is read.
class Source < ApplicationRecord
  include Eventable, Refusable

  # Each kind is registered by an extension (N-02); until the extension core lands (P1-05), they are listed here.
  KINDS = %w[ gmail gcal slack jira drive drive-doc github granola ].freeze
  READ_ON_CHANGE = %w[ drive-doc github ].freeze
  # The extension that reads each kind (spec/07 §7), by which Fontes groups them (the owner's pick C of `cfg-fontes`).
  EXTENSIONS = { "gmail" => "google", "gcal" => "google", "drive" => "google", "drive-doc" => "google", "slack" => "slack",
    "jira" => "jira", "granola" => "granola", "github" => "git_repos" }.freeze
  # Brain 2's watch.KEY_RE: lowercase letters, digits, `.`, `_` and `-`, at most 64.
  KEY = /\A[a-z0-9][a-z0-9._-]{0,63}\z/
  EDITABLE = %w[ window read_tools enabled ].freeze
  # A windowed source with no window looks back a week (spec/07 §7: the first pull reads 7 days).
  DEFAULT_WINDOW = "7d"

  WINDOW = /\A(?<count>[1-9][0-9]*)(?<unit>[hdw])\z/
  WINDOW_UNITS = { "h" => 1.hour, "d" => 1.day, "w" => 1.week }.freeze
  LONGEST_WINDOW = 14.days

  acts :added, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { remove(prov:, source:) }
  acts :revised, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { revise(prov:, source:, **event.particulars["before"].symbolize_keys) }
  acts :removed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { restore(event.particulars["source"], prov:, source:) }

  validates :kind, inclusion: { in: KINDS }
  validates :key, presence: true, uniqueness: { scope: :kind }
  validates :consecutive_failures, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :window_within_reach, unless: :read_on_change?
  validate :read_tools_are_a_list

  class << self
    # Brain 2's `watch add`, validated before anything is written: a kind an extension reads, a key, and a window for a
    # windowed kind (a week when none is given).
    def add(kind:, key:, window: nil, read_tools: [], prov: nil, source: nil)
      require_owner_gate(:added, :owner_only)
      kind, key = kind.to_s.squish, key.to_s.squish
      raise refusal(:added, :kind_invalid, field: :kind, value: kind.first(40), kinds: KINDS.join(", ")) unless KINDS.include?(kind)
      raise refusal(:added, :key_invalid, field: :key, value: key.first(80)) unless KEY.match?(key)
      raise refusal(:added, :key_taken, field: :key, key:) if exists?(kind:, key:)

      record = new(kind:, key:, read_tools: clean_tools(read_tools))
      record.window = record.read_on_change? ? nil : (window.to_s.squish.presence || DEFAULT_WINDOW)
      record.refuse_invalid(:added)

      transaction do
        record.save!
        record.track_event :added, prov:, source:, particulars: { source: record.state }
        record
      end
    end

    def clean_tools(tools)
      Array(tools).map { it.to_s.squish }.compact_blank.uniq
    end

    private
      # A removed source, undone: the same source again, its read history starting over.
      def restore(state, prov: nil, source: nil)
        add(**state.slice("kind", "key", "window", "read_tools").symbolize_keys, prov:, source:)
      end
  end

  def read_on_change?
    kind.in?(READ_ON_CHANGE)
  end

  def extension
    EXTENSIONS[kind]
  end

  # Brain 2's `watch edit`: the window, the read tools (the whole list) and whether it is read at all. An edit that
  # changes nothing records nothing; its inverse is the edit back.
  def revise(prov: nil, source: nil, **changes)
    require_owner_gate(:revised, :owner_only)
    changes = changes.stringify_keys
    changes.assert_valid_keys(*EDITABLE)

    transaction do
      before = state
      self.window = changes["window"].to_s.squish.presence if changes.key?("window") && !read_on_change?
      self.read_tools = self.class.clean_tools(changes["read_tools"]) if changes.key?("read_tools")
      self.enabled = changes["enabled"] == true || changes["enabled"].to_s == "true" if changes.key?("enabled")
      refuse_invalid(:revised)

      if changed?
        save!
        after = state
        changed = before.keys.reject { before[it] == after[it] }
        track_event :revised, prov:, source:, particulars: { kind:, key:, before: before.slice(*changed).except("kind", "key"), after: after.slice(*changed).except("kind", "key") }
      end
    end

    self
  end

  # The owner takes the source off Fontes, so it is never read again. Its undo lists it again.
  def remove(prov: nil, source: nil)
    require_owner_gate(:removed, :owner_only)

    transaction do
      track_event :removed, prov:, source:, particulars: { source: state }
      destroy!
    end
  end

  # What the events record as its state.
  def state
    { "kind" => kind, "key" => key, "window" => window, "read_tools" => read_tools, "enabled" => enabled }
  end

  # A model refusal in Brain 2's words, named for the event it would have recorded.
  def refuse_invalid(verb)
    unless valid?
      field = errors.attribute_names.first
      key = { window: errors.details[:window]&.first&.dig(:error) == :too_long ? :window_too_long : :window_invalid, read_tools: :tools_invalid }.fetch(field, nil)
      raise key ? self.class.refusal(verb, key, field:, value: window.to_s.first(20)) : ActiveRecord::RecordInvalid.new(self)
    end
  end

  private
    def window_within_reach
      if (match = WINDOW.match(window.to_s))
        errors.add(:window, :too_long) if match[:count].to_i * WINDOW_UNITS[match[:unit]] > LONGEST_WINDOW
      else
        errors.add(:window, :invalid)
      end
    end

    def read_tools_are_a_list
      errors.add(:read_tools, :invalid) unless read_tools.is_a?(Array) && read_tools.all?(String)
    end
end
