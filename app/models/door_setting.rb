# A door's switch and its destinations on Configurações › Portas (spec/06 §2). Every door is off until the owner
# turns it on: turning it on is his consent, an owner act (ADR-0003), and each run through it is still approved on its
# exact payload. An extension declares its door in its manifest and the Core runs it (N-07); while the extension is
# off its door is closed and the consent stays, so turning the extension back on brings the door back (O-07).
class DoorSetting < ApplicationRecord
  include Eventable

  # The Core's own doors (spec/06). An extension declares its door in its manifest (N-07), as Foco does.
  DOORS = %w[ backup ].freeze

  # Doors that are no more. A row saved by one stays as it was and opens nothing: it is listed nowhere, nothing turns it on
  # again, and its history is still read by its name. `exports`, the Core's, gated nothing: a file in a folder of this computer needs no yes,
  # and one to the Drive goes by the Docs door (spec/06 §4). No send went by `calendar` and `drive`, of the google extension: Foco, Pastas de
  # oportunidade and Docs have doors of their own. A name that comes back declares something else than before, or the old yes would open it.
  RETIRED = %w[ exports calendar drive ].freeze

  # The doors whose being open is itself a protection of the owner's: with the weekly backup closed he loses his copies. For
  # every other one, closing is the safe side, which anyone may take (ADR-0003, D-11).
  PROTECTIONS = %w[ backup ].freeze

  # In the fingerprint's place, a consent the owner walked away from: no declaration has it.
  LEFT_BEHIND = "left behind"

  # The Google service a tool of the connector is of, by the name the vendor gives it.
  SERVICES = { "Google_Calendar__" => "google_calendar", "Google_Drive__" => "google_drive", "Google_Docs__" => "google_docs" }.freeze

  acts :enabled, as: :owner_act, withdraws: true, undo: ->(_event, prov: nil, source: nil, **) { turn_off(prov:, source:) }
  acts :disabled, as: :fact, undo: ->(_event, prov: nil, source: nil, **) { turn_back_on(prov:, source:) }

  # The folder on his Drive a door works in, which he names in person; and his yes to a folder in it (Doors::Folder::Sending).
  acts :root_changed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { set_root(event.particulars["before"], prov:, source:) }
  # What undoes any of these is an act of its own on the extension's page, so none is said to have no undo (`elsewhere:`).
  acts :folder_asked, :folder_trash_asked, as: :door, beside: true, irreversible: "Drive only changes with another yes: the folder's own Desfazer, on the extension's page",
    elsewhere: ->(events) { events.to_h { [ it.id, :told ] } }

  # His yes to the closing of a record's folder (Doors::Folder::Closing): a look at what is inside, the trash, and the [Done] put before the names or taken off.
  acts :folder_list_asked, :folder_close_asked, :folder_done_asked, :folder_reopen_asked, as: :door, beside: true,
    irreversible: "Drive only changes with another yes, on the extension's page; what is in its trash only he restores",
    elsewhere: ->(events) { events.to_h { [ it.id, :told ] } }
  # What he asked of its name after the title changed, or of the one of before (Doors::Folder::Renaming).
  acts :folder_rename_asked, :folder_rename_back_asked, as: :door, beside: true, irreversible: "Drive only changes at another press of his: the name's own Desfazer, on the extension's page",
    elsewhere: ->(events) { events.to_h { [ it.id, :told ] } }
  # A closing he put aside (Agora não), which waits for him nowhere until something changes, and brought back.
  acts :closing_put_aside, as: :owner_act, beside: true, undo: ->(event, prov: nil, source: nil, **) { bring_closing_back(event.particulars["code"], prov:, source:) }
  acts :closing_brought_back, as: :owner_act, beside: true, undo: ->(event, prov: nil, source: nil, **) { put_closing_aside(*event.particulars.values_at("code", "closing"), prov:, source:) }

  # His yes to a record's one-pager in its folder (Doors::OnePager::Sending).
  acts :page_asked, :page_sync_asked, :page_rows_asked, :page_suggestion_asked, :page_trash_asked, as: :door, beside: true, irreversible: "Drive only changes with another yes: the one-pager's own Desfazer, on the extension's page",
    elsewhere: ->(events) { events.to_h { [ it.id, :told ] } }

  # A line of its Resumo that is his, and that he leaves as it is (Deixar como está), so that Brain asks no more about it; and asked about again (Voltar a perguntar).
  # The undo of the first gives back the answer that stood before it, if there was one.
  acts :line_left, as: :owner_act, beside: true, undo: ->(event, prov: nil, source: nil, **) { take_answer_back(event, prov:, source:) }
  acts :line_brought_back, as: :owner_act, beside: true, undo: ->(event, prov: nil, source: nil, **) { leave_line(*event.particulars.values_at("code", "line"), event.particulars, prov:, source:) }

  # His yes to the copy of a record's document in its folder's Fontes (Doors::Copy::Sending).
  acts :copy_asked, :copy_trash_asked, as: :door, beside: true, irreversible: "Drive only changes with another yes: the copy's own Desfazer, on the extension's page",
    elsewhere: ->(events) { events.to_h { [ it.id, :told ] } }

  # His standing yes to the folders a round makes (Doors::Folder::StandingYes), and each one that a round made under it.
  acts :folders_let, as: :door, beside: true, irreversible: "Parar, on the extension's page, or the Desfazer of the approval itself, takes it back",
    elsewhere: ->(events) { events.to_h { [ it.id, :told ] } }
  acts :folders_ended, as: :fact, beside: true, irreversible: "a yes that ended stays ended: he gives another, on the extension's page"
  acts :folder_made, as: :fact, beside: true, alone: true, irreversible: "Drive only changes with another yes: the folder's own Desfazer, on the extension's page",
    elsewhere: ->(events) { Doors::Folder::WayBack.of(events) }

  # A door is checked against the doors loaded now when its setting is first saved. A saved one stays valid when its
  # extension is no longer loaded, so turning it off, and undoing that, still work.
  validates :door, inclusion: { in: ->(_) { doors } }, on: :create
  validates :door, uniqueness: true
  validate :destinations_are_a_list

  class << self
    # The Core's doors and those the loaded extensions declare.
    def doors
      DOORS | declared.keys
    end

    # Each door a loaded extension declares, with the extension: `{ "batch_board" => "batches" }`.
    def declared
      Brain::Extensions.registry.manifests.flat_map { |manifest| manifest.doors.keys.map { [ it, manifest.name ] } }.to_h
    end

    # Each listed door's setting, saved or the default one (off, no destinations), then those of the doors the
    # extensions that are on declare.
    def listed
      of(DOORS | declared.select { |_door, extension| Brain::Extensions.on?(extension) }.keys)
    end

    # The page of the extension that declares the door, where what it did is undone, or its record's; nil for one of the Core's.
    def page(door, code = nil)
      Brain::Extensions.registry.entries(:page).find { it.extension == declared[door] }&.then { ExtensionPage.new(it, code) }
    end

    # Where an event of a door is undone (Event.undone_elsewhere): there.
    def undone_at(event, of: nil) = page(event.particulars["door"], of)&.path

    # Whether this name is of a door that is no more. One that an extension declares now is that extension's, and a consent given to the old one
    # is not to it (`declaration`).
    def retired?(door) = door.in?(RETIRED) && !declared.key?(door)

    # A door that is no more is turned neither on nor off, so neither has a way back (Event::Undoable).
    def undo_held_up(events, **) = events.select { it.action.in?(%w[ door_setting_enabled door_setting_disabled ]) && retired?(it.particulars["door"]) }

    def refuse_undo_of(event, **)
      event.refuse_undo_with(:door, why: retired_words(event.particulars["door"])) if undo_held_up([ event ]).any?
    end

    # What it was, and by which door that goes now.
    def retired_words(door) = I18n.t(door, scope: "configurations.doors.refusals.retired")

    # The settings of these doors, in their order, saved or the default one.
    def of(doors)
      saved = where(door: doors).index_by(&:door)
      doors.map { saved[it] || new(door: it) }
    end
  end

  # The extension that declares the door, or nil for one of the Core's.
  def extension
    self.class.declared[door]
  end

  # The tools the door's agent may use, as its declaration registered them (P4-12, spec/06 §2): nil for one of the
  # Core's — a door run of theirs hands the runner its own tools (P6-01) — and none for one that runs on this machine.
  def tools
    entry&.attributes&.fetch(:tools)
  end

  # What the agent reaches by those tools, each once: a Google service, or `other`. None for a door that runs on this machine.
  def services = Array(tools).map { |tool| SERVICES.find { |name, _| tool.to_s.include?(name) }&.last || "other" }.uniq

  # Where its sends go, and by whom, in words: no host, since Brain opens no connection to it (ADR-0007).
  def route
    return if services.empty?

    agent = Doors::AgentRun.agent
    I18n.t(agent ? "by" : "by_none", scope: "configurations.doors.show.route", agent: agent&.name,
      services: services.map { I18n.t(it, scope: "configurations.doors.show.services") }.to_sentence)
  end

  # The declaration the consent carries the fingerprint of (reading 18): what the registry registers for the door —
  # the extension that declares it, so another one with the same door and tools never inherits the consent, where it
  # runs, the tools, the actions' approval modes — digested as an approval digests a payload, its shape
  # canonical: hash keys sorted (Approval.digest), and the tools as the set they are, sorted, for the allow-list the
  # restriction hands the agent has no order the owner consented to — a reorder is no change, a tool added or taken
  # out is. The runner runs by this registration, so the hashed shape and the enforced shape cannot drift. What the door does with
  # nobody present (`unattended:`, P-11), or at one press of his (`interactive_only:`, J-08), is in it only where one is declared, so the consent to every other door stands.
  #
  # Of the Core's, the backup alone declares (Backup.declaration): it runs with nobody asked, so the consent is to the folder
  # its copies go to.
  def declaration
    return Backup.declaration if door == Backup::KIND

    entry&.attributes&.slice(:via, :tools, :approval)&.merge(extension: entry.extension, tools: Array(tools).sort,
      **{ unattended: unattended.sort.presence, interactive_only: interactive_only.sort.presence }.compact)
  end

  # The actions of the door Auto-sync runs by itself, as the manifest declares them (P-11), and whether one is.
  def unattended = entry&.attributes&.fetch(:unattended, []).to_a
  def unattended?(action) = unattended.include?(action.to_s)

  # Those that go at one press of his, or by his words, with no gate of their own (J-08), and whether one is.
  def interactive_only = entry&.attributes&.fetch(:interactive_only, []).to_a
  def interactive_only?(action) = interactive_only.include?(action.to_s)

  # Whether one yes of his that stays covers this action, as the manifest declares it where a ruling lets it (J-05).
  def standing?(action) = entry&.attributes&.fetch(:approval).to_h[action.to_s] == Brain::Extensions::Manifest::ON_ENABLE

  def fingerprint
    Approval.digest(declaration) if declaration
  end

  # Whether the consent in force matches the declaration now (P6-01c): a null fingerprint is no consent (P4-12), and
  # one that no longer matches is void — the declaration changed since the owner said yes. A door nobody
  # declares any more has nothing to match, and is closed (open?).
  def consented?
    return true unless declares?

    declaration_fingerprint.present? && declaration_fingerprint == fingerprint
  end

  # A consent the declaration left behind: the door is switched on, its extension on, and the stored fingerprint no
  # longer matches (a change asks for consent again), or never existed (no consent at all).
  def consent_void?
    enabled && declares? && (extension.nil? || Brain::Extensions.on?(extension)) && !consented?
  end

  def consent_changed?
    consent_void? && declaration_fingerprint.present?
  end

  # The door's name: the Core's from Portas, an extension's from its own locale. A row whose door nobody here declares any more says so.
  def title
    if extension
      I18n.t("#{extension}.doors.#{door}.name", default: door)
    else
      I18n.t(door, scope: "configurations.doors.show.names", default: :gone)
    end
  end

  # What the door does, from the same place, and what of it does not work yet: until Brain hands the connector to an agent with nobody present
  # (Doors::AgentRun.connectors_alone?), nobody may promise him what a round would do.
  def purpose
    if extension
      [ "does", ("not_yet" unless Doors::AgentRun.connectors_alone?) ].compact.map { I18n.t("#{extension}.doors.#{door}.#{it}", default: "") }.join(" ").strip
    else
      I18n.t(door, scope: "configurations.doors.show.does")
    end
  end

  # Whether a run may pass: the owner's consent on the declaration in force (a changed declaration voids it), and the
  # door's extension on. A door neither the Core's nor a loaded extension's is closed.
  def open?
    enabled && consented? && (extension ? Brain::Extensions.on?(extension) : DOORS.include?(door))
  end

  # The owner's consent, written here alone (reading 19): a door not yet on takes the fingerprint of the declaration
  # as it stands now; one on, whose consent the declaration left behind (a change, or the null fingerprint of a
  # consent given before the column), is consented to again, and the act is recorded again. A switch already where it
  # is asked to be records nothing, as Preference#set_theme does.
  def turn_on(prov: nil, source: nil)
    refuse_retired
    transaction do
      unless enabled && consented?
        update!(enabled: true, declaration_fingerprint: fingerprint)
        track_event :enabled, prov:, source:, particulars: { door: }
      end
    end
  end

  # The undo of a turning off (reading 22): the switch comes back with the consent as it was, never a new one. An undo
  # passes no gate and shows nothing of the declaration, so a consent the declaration left behind meanwhile comes back
  # void, and Portas asks for it again. An owner act all the same: it can open the door.
  def turn_back_on(prov: nil, source: nil)
    refuse_retired
    transaction do
      unless enabled
        update!(enabled: true)
        track_event :enabled, prov:, source:, particulars: { door: }
      end
    end
  end

  # The owner, in person, moved the backup's folder. The rule (ADR-0025 item 11): the consent is for one folder. It follows him
  # to another only when Brain sees no synced service there; any move into a synced folder asks again, an undo's and a move
  # back into one he had said yes to included. Part of that act, whose event has both folders; the switch is as it was, so its
  # date is too.
  def follow_folder(from:, to:)
    return if from[:folder] == to[:folder]

    if to[:uploads]
      update_columns(declaration_fingerprint: LEFT_BEHIND) if declaration_fingerprint == Approval.digest(to)
    elsif declaration_fingerprint == Approval.digest(from)
      update_columns(declaration_fingerprint: Approval.digest(to))
    end
  end

  def protects?
    door.in?(PROTECTIONS)
  end

  # Anyone closes a door, but one that protects, which only the owner does, in person or relayed.
  def turn_off(prov: nil, source: nil)
    if enabled && protects? && Current.agent_voice?
      Autonomy::Policy.refuse_over_owner(I18n.t("configurations.door_switches.destroy.protects", action: "door_setting_disabled", door: title))
    end

    transaction do
      if enabled
        update!(enabled: false)
        track_event :disabled, prov:, source:, particulars: { door: }
      end
    end
  end

  # The id of the folder on his Drive the door works in, whether it was given as an address or came as text from Brain 2; nil for none,
  # or for what names no folder.
  def root = DocLink::Ref.drive_id(destinations.first.to_s)&.then { it if it.match?(Doors::Attempt::DOC_ID) }

  # The owner's, in person: no agent names a folder of his (spec/06 §4). What was made in the one before stays there. An undo puts back
  # what was there, none included.
  def set_root(folder, prov: nil, source: nil)
    raise Brain::Error::ForbiddenPresence, I18n.t("doors.folder.root.in_person") unless Current.voice == "owner"

    id = DocLink::Ref.drive_id(folder.to_s.strip) if folder
    raise Brain::Error::Validation.new(I18n.t("doors.folder.root.unread"), field: "folder") if folder && !id.to_s.match?(Doors::Attempt::DOC_ID)

    transaction do
      if (before = root) != id
        update!(destinations: [ id ].compact)
        track_event :root_changed, prov:, source:, particulars: { door:, before:, after: id }
      end
    end
  end

  # His yes to a record's folder in the root, made or put in the trash, as the send starts (Doors::Folder::Sending).
  def record_folder_asked(code, trash:, prov: nil, source: nil)
    if trash
      track_event :folder_trash_asked, prov:, source:, particulars: { door:, code: }
    else
      track_event :folder_asked, prov:, source:, particulars: { door:, code: }
    end
  end

  # The same, to its closing.
  def record_closing_asked(code, act:, prov: nil, source: nil)
    case act
    when Doors::Folder::LIST then track_event :folder_list_asked, prov:, source:, particulars: { door:, code: }
    when Doors::Folder::CLOSE then track_event :folder_close_asked, prov:, source:, particulars: { door:, code: }
    when Doors::Folder::DONE then track_event :folder_done_asked, prov:, source:, particulars: { door:, code: }
    else track_event :folder_reopen_asked, prov:, source:, particulars: { door:, code: }
    end
  end

  # The same, to its new name, or to the one of before.
  def record_rename_asked(code, back:, prov: nil, source: nil)
    if back
      track_event :folder_rename_back_asked, prov:, source:, particulars: { door:, code: }
    else
      track_event :folder_rename_asked, prov:, source:, particulars: { door:, code: }
    end
  end

  # `closing` is the digest of what waited for him: another one is not put aside.
  def put_closing_aside(code, closing, prov: nil, source: nil)
    track_event :closing_put_aside, prov:, source:, particulars: { door:, code:, closing: }
  end

  def bring_closing_back(code, prov: nil, source: nil)
    aside = closings_aside[code]
    track_event :closing_brought_back, prov:, source:, particulars: { door:, code:, closing: aside.particulars["closing"] } if aside
  end

  # The event that put each record's closing aside, by its code: of those he did not bring back.
  def closings_aside
    events.where(action: %w[ door_setting_closing_put_aside door_setting_closing_brought_back ]).order(:id).index_by { it.particulars["code"] }
      .select { |_, event| event.action == "door_setting_closing_put_aside" }
  end

  # What an answer on a line of the Resumo has: the `question` it answers, the digest of what the page asked about it (Doors::OnePager::Standing#question), the one it was asked while his
  # (`kept`), for a line that came back to what Brain left, and its `label`.
  ANSWER = %w[ question kept label ].freeze

  # `line` is the key of the line. Left once, and brought back once, however many tabs say it: what the request read before the transaction is no answer.
  def leave_line(code, line, answer, prov: nil, source: nil)
    transaction do
      before, answer = self.class.uncached { lines_left }[[ code, line ]], answer.slice(*ANSWER).compact
      track_event :line_left, prov:, source:, particulars: { door:, code:, line:, **answer, before: }.compact unless before.to_h["question"] == answer["question"]
    end
  end

  def bring_line_back(code, line, prov: nil, source: nil)
    transaction do
      answer = self.class.uncached { lines_left }[[ code, line ]]
      track_event :line_brought_back, prov:, source:, particulars: { door:, code:, line:, **answer } if answer
    end
  end

  # The undo of `line_left`: what he had answered before it stands again.
  def take_answer_back(event, prov: nil, source: nil)
    code, line, before = event.particulars.values_at("code", "line", "before")
    before ? leave_line(code, line, before, prov:, source:) : bring_line_back(code, line, prov:, source:)
  end

  # What he left as it is: his answer on each, by the record's code and the line. Only his last word on a line counts.
  def lines_left
    events.where(action: %w[ door_setting_line_left door_setting_line_brought_back ]).order(:id).index_by { it.particulars.values_at("code", "line") }
      .select { |_, event| event.action == "door_setting_line_left" }.transform_values { it.particulars.slice(*ANSWER) }
  end

  # The same, to its one-pager, made in the record's folder, its Resumo kept in step, new rows put there, a suggestion left in it, or put in the trash (Doors::OnePager::Sending).
  def record_page_asked(code, act:, prov: nil, source: nil)
    case act
    when Doors::OnePager::TRASH then track_event :page_trash_asked, prov:, source:, particulars: { door:, code: }
    when Doors::OnePager::SUGGEST then track_event :page_suggestion_asked, prov:, source:, particulars: { door:, code: }
    when Doors::OnePager::SYNC then track_event :page_sync_asked, prov:, source:, particulars: { door:, code: }
    when Doors::OnePager::UPGRADE then track_event :page_rows_asked, prov:, source:, particulars: { door:, code: }
    else track_event :page_asked, prov:, source:, particulars: { door:, code: }
    end
  end

  # The same, to the copy of one of its documents in the folder's Fontes, made or put in the trash (Doors::Copy::Sending).
  def record_copy_asked(code, original, trash:, prov: nil, source: nil)
    if trash
      track_event :copy_trash_asked, prov:, source:, particulars: { door:, code:, original: }
    else
      track_event :copy_asked, prov:, source:, particulars: { door:, code:, original: }
    end
  end

  # Whether the door has such an action: what is said of its sends is then not that each waits for him.
  def one_yes? = entry&.attributes&.fetch(:approval).to_h.value?(Brain::Extensions::Manifest::ON_ENABLE)
  # The words for how its sends are approved, where a sentence has one for each case: `one_press` tells also of what goes at his press with no approval (J-08).
  def approved
    if one_yes? then interactive_only.any? ? "one_press" : "one_yes"
    else "each"
    end
  end

  # Whether something leaves by it with nobody asked, under that yes.
  def lets_rounds? = Doors::Folder::StandingYes.of(self).in_force?

  # His one yes that stays, to these terms (Doors::Folder::StandingYes): his own, in person, as the root is.
  def let_folders(payload, prov: nil, source: nil)
    raise Brain::Error::ForbiddenPresence, I18n.t("doors.folder.standing.in_person") unless Current.voice == "owner"

    transaction do
      raise Brain::Error::Validation.new(I18n.t("doors.folder.standing.given"), field: "door") if Doors::Folder::StandingYes.of(self).in_force?

      # The act's own event comes first: his yes in the gate is to it (Gateable).
      track_event :folders_let, prov:, source:, particulars: { door: }
      Approval.grant(self, payload:, command: Doors::Folder::StandingYes.command_of(self), prov:, source:)
    end
  end

  # That yes no longer stands, for what it was to is not the same (Doors::Folder::StandingYes.record_ends).
  def record_folders_ended
    track_event :folders_ended, prov: "sistema", particulars: { door: }
  end

  # A folder a round made, once a look saw it there.
  def record_folder_made(code, source:)
    track_event :folder_made, prov: "sistema", source:, particulars: { door:, code: }
  end

  # As a restore is to leave it, with the consent he gave in the Brain that left: the system's own step
  # (Backup::Restore::Closing), nobody else's. It never opens one.
  def keep(on:, consent:, source:)
    raise Brain::Error::ForbiddenPresence, I18n.t("autonomy.refusals.nobody", action: "door_setting_disabled") unless Current.voice == "system"

    transaction do
      turn_off(source:) unless on
      update_columns(declaration_fingerprint: consent)
    end
  end

  private
    def refuse_retired
      raise Brain::Error::NotFound, self.class.retired_words(door) if self.class.retired?(door)
    end

    def declares? = extension.present? || door == Backup::KIND

    # The door's registration (P4-12): the manifest's alone, read from the registry.
    def entry
      Brain::Extensions.registry.entries(:door).find { it.key == door }
    end

    def destinations_are_a_list
      errors.add(:destinations, :invalid) unless destinations.is_a?(Array) && destinations.all? { it.is_a?(String) && it.present? }
    end
end
