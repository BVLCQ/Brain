# A source on Fontes (G-03): only listed sources are ever read. A windowed source looks back `<n>` hours, days or
# weeks, at most 14 days; documents and repositories are read on change instead (spec/07 §7). Adding, editing or
# removing a source is the present owner's (spec/07 §7; Brain 2's `watch` refused the agent and the nightly run,
# watch.py:400-403): an agent relays him, and an unattended run never changes what is read.
#
# Where a read starts is Brain's to say, never the agent's (Brain 2's `watch since`; ADR-0019): the first read looks
# back over the window, every later one starts at the last good read less two hours, and none reaches past 14 days.
# How each read went is the agent's report (`brain_sources.report`, Brain 2's `snapshot --empty` and `--fail`), which
# any presence gives, Auto-sync above all: a good read, with news or none, moves the last read and clears the failures;
# a failed one counts, and two in a row put the source on Saúde.
class Source < ApplicationRecord
  include Eventable, Refusable

  # The Core's kinds (spec/07 §7). Each kind is registered by an extension (N-02): the loaded extensions' kinds join
  # these, with their default read tools and the hard signal they feed (P4-12, spec/11 §3), and P4-13 moves the Core's
  # into their extensions. The Core list stays until then.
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
  # A read starts this long before the last good one, so what arrived while it ran is read again (Brain 2's AUTO_OVERLAP).
  OVERLAP = 2.hours

  # How a read went: news, a window with nothing new (a good read, not a failure), or a failure with its message.
  OUTCOMES = %w[ novidades sem_novidade falhou ].freeze
  # Brain 2 kept 500 characters of an error (repos.py:340).
  ERROR_LIMIT = 500
  # A credential inside an address (`https://user:token@host`, a password with an `@` in it too) never reaches the error
  # kept (repos.py:42), nor one a connector names (`Bearer …`, `token=…`, `api_key: …`), nor a Slack token (`xoxb-…`).
  USERINFO = %r{(\b[a-z][a-z0-9+.-]*://)[^/\s]+@}i
  NAMED_SECRET = /\b(token|access_token|api[_-]?key|key|secret|client_secret|password|passwd|pwd)(\s*[=:]\s*)[^\s&,;]+/i
  BEARER = /\b(bearer|basic)(\s+)[A-Za-z0-9._~+\/=-]+/i
  SLACK_TOKEN = /\bxox[a-z]-[A-Za-z0-9-]+/
  SECRET_SHOWN = "***"

  # The kind of a watched document (DocLink), keyed by its Drive id, which is no short name of the owner's (KEY).
  WATCHED_KIND = "drive-doc"
  # The events that put a source on Fontes: the last one says whose it is.
  LISTINGS = %w[ source_added source_listed ].freeze

  # The door that creates its own sources, and their kinds (spec/06 §7): the opportunity door's root folder and each
  # registered one-pager.
  DOOR_SOURCES = { "opportunity_drive" => %w[ drive drive-doc ] }.freeze

  acts :added, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { remove(prov:, source:) }
  acts :revised, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { revise(prov:, source:, **event.particulars["before"].symbolize_keys) }
  acts :removed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { restore(event, prov:, source:) }
  # A read happened, or failed: what the agent saw, never undone (the command says why).
  acts :read, :failed, as: :fact
  # A door listed one of its own sources (spec/06 §7): the owner's consent is the door's switch; he takes it off.
  acts :listed, as: :fact, undo: ->(_event, prov: nil, source: nil, **) { remove(prov:, source:) }

  validates :kind, inclusion: { in: ->(_) { kinds } }
  validates :key, presence: true, uniqueness: { scope: :kind }
  validates :consecutive_failures, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :window_within_reach, unless: :read_on_change?
  validate :read_tools_are_a_list

  class << self
    # Every kind Fontes knows: the Core's, and those the loaded extensions registered — on or off, so a source of an
    # extension that went off is still a valid row, its events read, its undo whole (R14). What the extension being off
    # stops is the read (`extension_on?`), never the record.
    def kinds
      KINDS | Brain::Extensions.registry.entries(:source_kind).map(&:key)
    end

    # The kinds Fontes offers now: the Core's, and those of the extensions that are on — what the form lists and the
    # commands' schemas name (O-05). A kind of an extension that is off stays known (`kinds`), for the rows it has;
    # none new is taken while it is off.
    def offered_kinds
      KINDS | Brain::Extensions.slots(:source_kind).map(&:key)
    end

    # The extensions Fontes groups its sources by (the owner's pick C of `cfg-fontes`): the Core's mapping, then those
    # of the loaded extensions that registered a kind.
    def extensions
      (EXTENSIONS.values | Brain::Extensions.registry.entries(:source_kind).map(&:extension)).uniq
    end

    # The read tools a source of this kind starts with, when its listing gives none: the kind's registered default. A
    # kind the Core holds starts with none, as it always has.
    def default_tools(kind)
      entry = Brain::Extensions.registry.entries(:source_kind).find { it.key == kind.to_s }
      entry ? entry.attributes[:read_tools] : []
    end
    # Brain 2's `watch add`, validated before anything is written: a kind an extension reads, a key, and a window for a
    # windowed kind (a week when none is given).
    def add(kind:, key:, window: nil, read_tools: [], prov: nil, source: nil)
      require_owner_gate(:added, :owner_only)
      enlist(listing(:added, kind:, key:, window:, read_tools:), prov:, source:)
    end

    # A door's own source (spec/06 §7): the opportunity door lists the root folder and each one-pager it registers, in
    # any presence, because the owner approved the door when he switched it on. Only the door's extension does, while
    # the door is open, and only of the door's kinds. It only lists: a source already on Fontes under that kind and key
    # is answered as it is, never re-pointed nor turned back on, which stays the owner's; one only a link had put there
    # is the door's too from then on, so no unlink takes it.
    def list_for_door(door, kind:, key:, extension:)
      door, kind = door.to_s, kind.to_s
      setting = DoorSetting.find_by(door:)
      unless DOOR_SOURCES.fetch(door, []).include?(kind) && DoorSetting.declared.fetch(door, door) == extension.to_s && setting&.open?
        raise refusal(:listed, :door_closed, field: :kind, door:, kind: kind.first(40))
      end

      record = find_by(kind:, key: key.to_s.squish) || listing(:listed, kind:, key:)
      if record.new_record? || record.made_by_link?
        transaction do
          record.save!
          record.track_event :listed, prov: "sistema", source: door, particulars: { source: record.state, door: }
        end
      end

      record
    end

    # The source a watched link reads its document by (#71; Brain 2's watch.link_playbook): the one on Fontes, as it is,
    # or a new one, whose `source_added` names the record of the link that made it. Listing it is the owner's, as ever.
    # `again` is an undo: a source that went comes back on its own row, as it last stood (off stays off).
    def watch_document(key, link:, again: false, prov: nil, source: nil)
      require_owner_gate(:added, :owner_only)
      standing = find_by(kind: WATCHED_KIND, key:)
      return standing if standing

      removed = last_removal(WATCHED_KIND, key) if again
      Current.set(undoing: nil) do
        removed ? bring_back(removed, link:, prov:, source:) : enlist(listing(:added, kind: WATCHED_KIND, key:, short: false), link:, prov:, source:)
      end
    end

    def clean_tools(tools)
      Array(tools).map { it.to_s.squish }.compact_blank.uniq
    end

    # The source a report names by its key, and by its kind when two kinds share the key. Nil when none is listed.
    def for_key(key, kind: nil)
      found = where(key: key.to_s, **{ kind: kind.presence }.compact).to_a
      raise refusal(:read, :key_ambiguous, field: :kind, key: key.to_s.first(80), kinds: found.map(&:kind).sort.join(", ")) if found.size > 1

      found.first
    end

    # The record whose link put this source on Fontes, by the event that last listed it (up to `before`); nil when the
    # owner or a door did, or when no event says: only what a link is known to have made goes with it.
    def maker_of(id, before: nil)
      listings = Event.where(eventable_type: polymorphic_name, eventable_id: id, action: LISTINGS)
      listings = listings.where(id: ...before.id) if before
      listings.order(:id).last&.particulars&.dig("link")
    end

    private
      # A removed source, undone: the same source again on its own row (ids are never reused, AUTOINCREMENT), so its
      # earlier events still reach it, as it was, its read history starting over.
      #
      # Whose it is comes back too: one a link had made and the owner took off is the link's again. One that went with its
      # link and that he puts back by itself is his from then on: he asked for the source, with no link to hold it.
      def restore(event, prov: nil, source: nil)
        require_owner_gate(:added, :owner_only)
        link = maker_of(event.eventable_id, before: event) unless event.particulars.key?("link")
        bring_back(event, link:, prov:, source:)
      end

      def bring_back(event, link:, prov:, source:)
        state = event.particulars.fetch("source")
        record = listing(:added, **state.slice("kind", "key", "window", "read_tools").symbolize_keys, id: event.eventable_id, short: false)
        record.enabled = state.fetch("enabled", true) == true
        enlist(record, link:, prov:, source:)
      end

      # The event that last took a source of this kind and key off Fontes.
      def last_removal(kind, key)
        Event.where(action: "source_removed").where("json_extract(particulars, '$.source.kind') = ? AND json_extract(particulars, '$.source.key') = ?", kind, key)
          .order(:id).last
      end

      # A source to put on Fontes, every check made before anything is written, named for the event it will record. The
      # owner types a short name (`short`); a watched document's key is its Drive id, and a source that was on Fontes
      # comes back under the key it had.
      def listing(verb, kind:, key:, window: nil, read_tools: [], id: nil, short: true)
        kind, key = kind.to_s.squish, key.to_s.squish
        raise refusal(verb, :kind_invalid, field: :kind, value: kind.first(40), kinds: kinds.join(", ")) unless kinds.include?(kind)
        raise refusal(verb, :key_invalid, field: :key, value: key.first(80)) if short && !KEY.match?(key)
        raise refusal(verb, :key_taken, field: :key, key:) if exists?(kind:, key:)

        tools = clean_tools(read_tools).presence || default_tools(kind)
        record = new(id:, kind:, key:, read_tools: tools)
        record.window = record.read_on_change? ? nil : (window.to_s.squish.presence || DEFAULT_WINDOW)
        record.tap { it.refuse_invalid(verb) }
      end

      # The owner's listing, saved with its event, which names the record whose link made it when one did.
      def enlist(record, prov:, source:, link: nil)
        transaction do
          record.save!
          record.track_event :added, prov:, source:, particulars: { source: record.state, link: }.compact
          record
        end
      end
  end

  def read_on_change?
    kind.in?(READ_ON_CHANGE) || registered&.attributes&.dig(:on_change) == true
  end

  # The extension that reads its kind: the Core's mapping, or the one that registered the kind (N-02).
  def extension
    EXTENSIONS[kind] || registered&.then { it.extension }
  end

  # Whether the extension that reads its kind is on: an extension that is off reads nothing (spec/11 §5.2).
  def extension_on?
    Brain::Extensions.on?(extension)
  end

  # Where the next read starts (Brain 2's `watch since`, watch.py:162-185; ADR-0019 item 1), or nil for a source read on
  # change. The first read looks back over the window; a later one starts two hours before the last good read, so a
  # failed or a missed run widens the next on its own; and none reaches past 14 days, nor starts after now.
  def since(now = Time.current)
    unless read_on_change?
      start = last_pulled_at ? last_pulled_at - OVERLAP : now - window_length
      start.clamp(now - LONGEST_WINDOW, now)
    end
  end

  # Why the read starts where it does: the first read, since the last one, or the 14-day cap.
  def since_reason(now = Time.current)
    if read_on_change? then :on_change
    elsif last_pulled_at.nil? then :first
    elsif last_pulled_at - OVERLAP < now - LONGEST_WINDOW then :capped
    else :since_last
    end
  end

  # The agent's report of a read (`brain_sources.report`; Brain 2's `snapshot --empty`, `--fail` and the pull it records
  # with each snapshot): only a listed source that is on, of an extension that is on, is read, so only such a source
  # takes one. A good read moves the last read and clears the failures; a failed one counts, keeping its message as one
  # plain line with no credential, and moves nothing else.
  def report(outcome:, error: nil, prov: nil, source: nil)
    outcome = outcome.to_s
    verb = outcome == "falhou" ? :failed : :read
    raise ArgumentError, "a read's outcome is one of #{OUTCOMES.join(", ")}" unless OUTCOMES.include?(outcome)

    transaction do
      # Read again inside the write: two runs reporting at once each count their failure. SQLite has no row lock, so
      # `lock!` only reloads; what serialises the two is the write lock Rails 8.1 takes when the transaction begins
      # (`BEGIN IMMEDIATE`: the SQLite adapter's begin_db_transaction, activerecord
      # lib/active_record/connection_adapters/sqlite3/database_statements.rb:33), so the second waits for the first's
      # commit and reads its count. A change to that adapter must keep it, or this counts one failure for two.
      lock!
      refuse_to(verb, :disabled, field: :source_key, key:) unless enabled
      refuse_to(verb, :extension_off, field: :source_key, key:, extension:) unless extension_on?

      if verb == :failed
        message = clean_error(error)
        refuse_to(verb, :error_blank, field: :error, key:) if message.empty?

        track_event :failed, prov:, source:, particulars: { kind:, key:, failures: consecutive_failures + 1, error: message }
        update!(consecutive_failures: consecutive_failures + 1, last_error: message)
      else
        track_event :read, prov:, source:, particulars: { kind:, key:, outcome:, after_failures: consecutive_failures }
        update!(last_pulled_at: Time.current, consecutive_failures: 0, last_error: nil)
      end
    end

    self
  end

  # The registration of a kind an extension declared, or nil for one of the Core's.
  def registered
    Brain::Extensions.registry.entries(:source_kind).find { it.key == kind }
  end

  # Two failed reads in a row, the escalation Saúde shows (spec/07 §7).
  def failing?
    consecutive_failures >= Configurations::Overview::FAILING_READS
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

  # Whether it is on Fontes only because a link watches its document.
  def made_by_link?
    self.class.maker_of(id).present?
  end

  # A link stopped watching it (DocLink): the source a link made goes with the last one, and one the owner or a door
  # listed stays. Recorded as its own change, with its own undo, never as a part of the undo that may have brought it.
  def release(link:, prov: nil, source: nil)
    if made_by_link? && !DocLink.exists?(watched_source: self)
      Current.set(undoing: nil) { track_event :removed, prov:, source:, particulars: { source: state, link: } }
      destroy!
    end
  end

  # The owner takes the source off Fontes, so it is never read again: a link that watched it watches nothing from then on.
  # Its undo lists it again.
  def remove(prov: nil, source: nil)
    require_owner_gate(:removed, :owner_only)

    transaction do
      DocLink.where(watched_source: self).order(:id).each { it.stop_watching(prov:, source:) }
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
    # How far back the window looks (a week when it reads none).
    def window_length
      match = WINDOW.match(window.to_s) || WINDOW.match(DEFAULT_WINDOW)
      match[:count].to_i * WINDOW_UNITS[match[:unit]]
    end

    # The agent's text, untrusted: one plain line, no escapes or controls, no credential in an address, capped.
    def clean_error(error)
      AgentText.new(error.to_s, tags: {}).line.gsub(USERINFO, '\1').gsub(SLACK_TOKEN, SECRET_SHOWN)
        .gsub(BEARER) { "#{$1}#{$2}#{SECRET_SHOWN}" }.gsub(NAMED_SECRET) { "#{$1}#{$2}#{SECRET_SHOWN}" }.truncate(ERROR_LIMIT)
    end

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
