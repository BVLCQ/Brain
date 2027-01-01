# The matrix of #72: every view with a control that acts × every text of the database that an agent, an extension or a file
# may have written. OnePressPagesTest writes a hostile text in every such column, each naming its own, opens every page, and
# wants each one inside a mark or a box, unless every press beside it can be undone or opens the gate's dialog, which the
# command's own declaration says. A new column, page, press or view is in it by itself; what is left out is said here.
module OnePress
  # What a view writes when it has a control that acts.
  ACTS = /button_to|package_press|form_with|type: :submit|turbo_method|<form\b/

  # Views the pages of the matrix do not open.
  ELSEWHERE = {
    "command_probes/index" => "development only", "styleguides/sections/_dialogo" => "development only", "styleguides/sections/_job" => "development only",
    "configurations/developer_modes/_native" => "a folder of the owner's own: DeveloperModeTest puts its error through it",
    "configurations/health/_native_actions" => "beside a finding whose error HealthPagesTest reads",
    "configurations/imports/_copy" => "only while an import kept its copy: it has Brain's words and the address of Brain's own folder (ImportGoalsPagesTest)",
    "documents/_drop_report" => "every press of it is a Desfazer",
    "phones/show" => "the phone's pairing page, at the phone's port alone: Brain's words and the number (PhonePairingTest)",
    **%w[ _devices _open _pairing _steps _switch _turn_on ].to_h { [ "configurations/phones/#{it}", "with a phone's way alone, whose words PhonesPageTest finds marked when the extension is somebody else's" ] },
    "layouts/_demo_band" => "only in the demo, where nothing is his; it has Brain's words alone (SetupDemoTest)",
    "gates/_dialog" => "each line of every gate is a Gate::Line (GateLinesTest); GatesTest puts hostile texts through it",
    "configurations/memory/_mental_models" => "only in full mode: it has Brain's words and numbers alone (MemoryFullModeTest)",
    **%w[ _elsewhere _where_back _where_form ].to_h { [ "configurations/memory/#{it}", "with another memory server, or its form open: Brain's words, and the host he typed (MemoryOtherServerPageTest)" ] },
    "configurations/memory_rebuilds/show" => "the rebuild's preview, read into the dialog's Turbo Frame; MemoryScreenTest opens it, and GatesTest posts the gate"
  }.freeze

  # Columns that hold a word of Brain's (a code, a state, a kind, a key, a digest), never a text.
  WORDS = /\A(presence|via|actor_kind|action|classification|code|codes|slug|status|state|kind|prov|list|priority|author|digest|sha256|key|nonce|theme|scopes|level|command|recurrence|version|
    checksum|content_hash|window|door|content_type|metadata|service_name|prefix|run|session|path|purpose|config_dir|last_commit_seen|connection|recorded|modes?|
    (start|end)_time|saved_state|pinned_commit|promoted_level|folded_name|title_key|
    .*_(code|codes|slug|slugs|kind|type|digest|key|presence|fingerprint|id))\z/x
  # Tables with no text that a page shows as somebody's.
  TABLES = /\A(schema_|ar_|sqlite_|search_|solid_|memory_|egress_|active_storage_(attachments|variant)|preferences|credentials|approvals|id_sequences|shifts|repositories)/

  # Texts that are nobody else's.
  BRAINS = {
    "harnesses.name" => "from Brain's own list of agents", "run_steps.label" => "from the locale of the job's kind",
    "extensions.name" => "a word its manifest is checked for", "extension_records.extension" => "the same", "extensions.source" => "Brain's word for where it came from",
    "originals.origin" => "one of four words of Brain's", "door_settings.destinations" => "read from the manifest, or the id of the folder he named", "doors_attempts.tools" => "names from the manifest", "doors_attempts.message" => "Brain's words of why a run failed"
  }.freeze

  # Texts of a row that he wrote himself, when its presence is his.
  HIS = %w[ conversations.title conversations.previous_title conversation_turns.question ].freeze
  # The words of Brain's inside a JSON column, beside those a column may hold.
  JSON_WORDS = /\A(leg|on|label|state|status|superseded_by|mode|event|id|items|moved_from|field|before_restore)\z/

  # Presses that are no command of the catalog, or whose command is not undone, and still take nothing from the text beside them.
  HARMLESS = {
    "documents/reveals#create" => "shows a file in its folder, and changes nothing", "configurations/backup_reveals#create" => "the same",
    "configurations/health_checks#create" => "looks again, and changes nothing", "configurations/update_checks#create" => "the same",
    "configurations/support_bundles#create" => "makes a file for him to read, and changes nothing",
    "configurations/extensions/activations#create" => "Desfazer, or the switch itself, takes it back", "configurations/extensions/deactivations#create" => "the same",
    "setup/answers#create" => "keeps his own words: Desfazer takes them back", "setup/skips#create" => "opens a task of his: Desfazer takes it back",
    "setup/trees#create" => "opens its gate, which shows every line of what he typed there",
    "event_undos#create" => "it is Desfazer", "events/undos#create" => "it is Desfazer", "tasks/_board" => "the form a dragged card sends: Desfazer takes it back"
  }.freeze

  # Pages of many things, where what a press decides about is its own row or card. On every other page all of it is.
  BOARDS = %w[ home reviews tasks activities activities/done_alone people decisions wins timelines documents goals planning extension_pages configurations/ ].freeze
end
