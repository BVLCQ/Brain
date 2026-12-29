# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_29_154200) do
  create_table "access_tokens", force: :cascade do |t|
    t.integer "harness_id"
    t.string "token_digest", null: false
    t.json "scopes", default: [], null: false
    t.datetime "last_used_at"
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "name", default: "", null: false
    t.string "presence", default: "agent", null: false
    t.index ["harness_id"], name: "index_access_tokens_on_harness_id"
    t.index ["token_digest"], name: "index_access_tokens_on_token_digest", unique: true
    t.check_constraint "presence IN ('agent', 'unattended')", name: "access_tokens_presence"
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "approvals", force: :cascade do |t|
    t.string "approvable_type", null: false
    t.integer "approvable_id", null: false
    t.string "presence", null: false
    t.string "via", null: false
    t.text "quote"
    t.string "payload_digest"
    t.datetime "withdrawn_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "command"
    t.string "nonce"
    t.index ["approvable_type", "approvable_id"], name: "index_approvals_on_approvable"
    t.index ["nonce"], name: "index_approvals_on_nonce", unique: true
  end

  create_table "areas", force: :cascade do |t|
    t.string "slug", null: false
    t.string "name", null: false
    t.json "aliases", default: [], null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_areas_on_slug", unique: true
  end

  create_table "artifact_people", force: :cascade do |t|
    t.integer "artifact_id", null: false
    t.integer "person_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["artifact_id", "person_id"], name: "index_artifact_people_on_artifact_id_and_person_id", unique: true
    t.index ["person_id"], name: "index_artifact_people_on_person_id"
  end

  create_table "artifacts", force: :cascade do |t|
    t.integer "original_id", null: false
    t.string "kind", null: false
    t.string "title", null: false
    t.text "summary"
    t.date "occurred_on"
    t.json "project_codes", default: [], null: false
    t.string "deliverable_code"
    t.string "prov"
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["deliverable_code"], name: "index_artifacts_on_deliverable_code"
    t.index ["original_id"], name: "index_artifacts_on_original_id", unique: true
  end

  create_table "closures", force: :cascade do |t|
    t.integer "task_id", null: false
    t.text "how", null: false
    t.text "outcome"
    t.date "closed_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["closed_on"], name: "index_closures_on_closed_on"
    t.index ["task_id"], name: "index_closures_on_task_id", unique: true
  end

  create_table "connections_probes", force: :cascade do |t|
    t.string "connection", null: false
    t.string "status", null: false
    t.json "tools", default: [], null: false
    t.string "message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["connection", "created_at"], name: "index_connections_probes_on_connection_and_created_at"
  end

  create_table "conversation_turns", force: :cascade do |t|
    t.integer "conversation_id", null: false
    t.integer "position", null: false
    t.text "question", null: false
    t.json "answer", default: {}, null: false
    t.string "presence", null: false
    t.string "actor_kind", null: false
    t.string "actor_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["conversation_id", "position"], name: "index_conversation_turns_on_conversation_id_and_position", unique: true
    t.check_constraint "position >= 1", name: "conversation_turns_position_positive"
    t.check_constraint "presence IN ('owner', 'agent', 'unattended', 'system')", name: "conversation_turns_presence"
  end

  create_table "conversations", force: :cascade do |t|
    t.string "title", null: false
    t.string "previous_title"
    t.string "presence", null: false
    t.string "actor_kind", null: false
    t.string "actor_name"
    t.datetime "last_asked_at", null: false
    t.datetime "discarded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["discarded_at"], name: "index_conversations_on_discarded_at"
    t.index ["last_asked_at"], name: "index_conversations_on_last_asked_at"
    t.check_constraint "presence IN ('owner', 'agent', 'unattended', 'system')", name: "conversations_presence"
  end

  create_table "credentials", force: :cascade do |t|
    t.string "key", null: false
    t.text "value", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_credentials_on_key", unique: true
  end

  create_table "deciders", force: :cascade do |t|
    t.integer "decision_id", null: false
    t.integer "person_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["decision_id", "person_id"], name: "index_deciders_on_decision_id_and_person_id", unique: true
    t.index ["person_id"], name: "index_deciders_on_person_id"
  end

  create_table "decisions", force: :cascade do |t|
    t.string "code", null: false
    t.string "title", null: false
    t.date "decided_on", null: false
    t.text "context"
    t.text "rationale"
    t.integer "superseded_by_id"
    t.date "superseded_on"
    t.text "supersede_reason"
    t.string "prov"
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "project_id"
    t.index ["code"], name: "index_decisions_on_code", unique: true
    t.index ["decided_on"], name: "index_decisions_on_decided_on"
    t.index ["project_id"], name: "index_decisions_on_project_id"
    t.index ["superseded_by_id"], name: "index_decisions_on_superseded_by_id"
    t.check_constraint "superseded_by_id <> id", name: "decisions_not_superseded_by_self"
  end

  create_table "deliverables", force: :cascade do |t|
    t.string "code", null: false
    t.integer "project_id", null: false
    t.string "title", null: false
    t.date "due_on"
    t.integer "weight", default: 1, null: false
    t.string "state", default: "nao-iniciado", null: false
    t.date "done_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_deliverables_on_code", unique: true
    t.index ["due_on"], name: "index_deliverables_on_due_on"
    t.index ["project_id"], name: "index_deliverables_on_project_id"
    t.check_constraint "weight >= 1", name: "deliverables_weight_positive"
  end

  create_table "devices", force: :cascade do |t|
    t.string "status", default: "pareando", null: false
    t.string "name"
    t.string "kind"
    t.string "code_digest"
    t.datetime "code_ends_at"
    t.integer "code_tries", default: 0, null: false
    t.string "session_digest"
    t.datetime "session_ends_at"
    t.datetime "last_used_at"
    t.datetime "taken_away_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["session_digest"], name: "index_devices_on_session_digest", unique: true, where: "session_digest IS NOT NULL"
    t.index ["status"], name: "index_devices_on_the_pairing_one", unique: true, where: "status = 'pareando'"
    t.check_constraint "(status = 'pareando') = (code_digest IS NOT NULL) AND (code_digest IS NULL) = (code_ends_at IS NULL)", name: "devices_code_while_pairing"
    t.check_constraint "(status = 'retirado') = (taken_away_at IS NOT NULL)", name: "devices_taken_away"
    t.check_constraint "status <> 'autorizado' OR (session_digest IS NOT NULL AND session_ends_at IS NOT NULL)", name: "devices_session_ends"
    t.check_constraint "status = 'pareando' OR (name IS NOT NULL AND kind IS NOT NULL)", name: "devices_named"
    t.check_constraint "status IN ('pareando', 'autorizado', 'retirado')", name: "devices_status"
  end

  create_table "doc_links", force: :cascade do |t|
    t.string "target_code", null: false
    t.string "kind", null: false
    t.string "ref", null: false
    t.string "title"
    t.boolean "watch", default: false, null: false
    t.integer "watched_source_id"
    t.date "linked_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["target_code", "ref"], name: "index_doc_links_on_target_code_and_ref", unique: true
    t.index ["watched_source_id"], name: "index_doc_links_on_watched_source_id"
  end

  create_table "door_settings", force: :cascade do |t|
    t.string "door", null: false
    t.boolean "enabled", default: false, null: false
    t.json "destinations", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "declaration_fingerprint"
    t.index ["door"], name: "index_door_settings_on_door", unique: true
  end

  create_table "doors_attempts", force: :cascade do |t|
    t.string "door", null: false
    t.string "kind", null: false
    t.string "payload_digest", null: false
    t.integer "approval_id"
    t.integer "harness_id", null: false
    t.json "tools", default: [], null: false
    t.string "presence", null: false
    t.string "actor_kind"
    t.string "actor_name"
    t.string "session"
    t.json "report", default: {}, null: false
    t.json "denials", default: [], null: false
    t.json "read_back", default: {}, null: false
    t.string "status", null: false
    t.string "message"
    t.integer "retry_of_id"
    t.datetime "created_at", null: false
    t.integer "egress_entry_id"
    t.index ["approval_id"], name: "index_doors_attempts_on_approval_id"
    t.index ["door", "created_at"], name: "index_doors_attempts_on_door_and_created_at"
    t.index ["egress_entry_id"], name: "index_doors_attempts_on_egress_entry_id"
    t.index ["harness_id"], name: "index_doors_attempts_on_harness_id"
    t.index ["retry_of_id"], name: "index_doors_attempts_on_retry_of_id", unique: true
  end

  create_table "duplicate_pairs", force: :cascade do |t|
    t.integer "task_id", null: false
    t.integer "other_id", null: false
    t.text "reason", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["other_id"], name: "index_duplicate_pairs_on_other_id"
    t.index ["task_id", "other_id"], name: "index_duplicate_pairs_on_task_id_and_other_id", unique: true
    t.check_constraint "task_id <> other_id", name: "duplicate_pairs_not_self"
  end

  create_table "egress_entries", force: :cascade do |t|
    t.string "purpose", null: false
    t.string "host"
    t.string "classification", null: false
    t.boolean "allowed", null: false
    t.integer "bytes_out", default: 0, null: false
    t.string "payload_class", null: false
    t.datetime "created_at", null: false
    t.string "door"
    t.string "kind"
    t.string "payload_digest"
    t.string "presence"
    t.json "tools", default: [], null: false
    t.integer "harness_id"
    t.integer "approval_id"
    t.index ["approval_id"], name: "index_egress_entries_on_approval_id"
    t.index ["created_at"], name: "index_egress_entries_on_created_at"
    t.index ["door"], name: "index_egress_entries_on_door"
    t.index ["harness_id"], name: "index_egress_entries_on_harness_id"
    t.index ["purpose"], name: "index_egress_entries_on_purpose"
  end

  create_table "events", force: :cascade do |t|
    t.string "action", null: false
    t.string "eventable_type"
    t.integer "eventable_id"
    t.string "code"
    t.string "actor_kind", null: false
    t.string "actor_name"
    t.string "presence", null: false
    t.string "prov"
    t.string "source"
    t.text "quote"
    t.date "occurred_on", null: false
    t.json "particulars", default: {}, null: false
    t.integer "undoes_event_id"
    t.datetime "created_at", null: false
    t.integer "device_id"
    t.index ["action"], name: "index_events_on_action"
    t.index ["code"], name: "index_events_on_code"
    t.index ["created_at"], name: "index_events_on_created_at"
    t.index ["device_id"], name: "index_events_on_device_id"
    t.index ["eventable_type", "eventable_id"], name: "index_events_on_eventable"
    t.index ["undoes_event_id"], name: "index_events_on_undoes_event_id"
  end

  create_table "evidences", force: :cascade do |t|
    t.string "kind", null: false
    t.integer "original_id"
    t.text "quote"
    t.json "details", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["kind"], name: "index_evidences_on_kind"
    t.index ["original_id"], name: "index_evidences_on_original_id"
  end

  create_table "exports", force: :cascade do |t|
    t.string "code", null: false
    t.string "kind", null: false
    t.string "subject_code"
    t.json "formats", null: false
    t.json "destinations", null: false
    t.string "payload_digest", null: false
    t.string "status", null: false
    t.json "links"
    t.integer "previous_id"
    t.integer "approval_id"
    t.integer "attempt_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["approval_id"], name: "index_exports_on_approval_id"
    t.index ["attempt_id"], name: "index_exports_on_attempt_id"
    t.index ["code"], name: "index_exports_on_code", unique: true
    t.index ["previous_id"], name: "index_exports_on_previous_id"
    t.index ["subject_code"], name: "index_exports_on_subject_code"
  end

  create_table "extension_records", force: :cascade do |t|
    t.string "extension", null: false
    t.string "record_type", null: false
    t.string "code", null: false
    t.integer "schema_version", null: false
    t.json "document", null: false
    t.string "state"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_extension_records_on_code", unique: true
    t.index ["extension", "record_type"], name: "index_extension_records_on_extension_and_record_type"
    t.index ["extension", "state"], name: "index_extension_records_on_extension_and_state"
    t.check_constraint "json_valid(document)", name: "extension_records_document_json"
  end

  create_table "extensions", force: :cascade do |t|
    t.string "name", null: false
    t.string "kind", default: "official", null: false
    t.string "source"
    t.string "version", null: false
    t.string "pinned_commit"
    t.string "content_digest"
    t.boolean "enabled", default: false, null: false
    t.json "saved_state", default: {}, null: false
    t.text "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_extensions_on_name", unique: true
  end

  create_table "focus_plans", force: :cascade do |t|
    t.string "code", null: false
    t.string "status", default: "proposto", null: false
    t.date "starts_on", null: false
    t.date "ends_on", null: false
    t.string "zone", null: false
    t.json "blocks", default: [], null: false
    t.json "left_out", default: [], null: false
    t.json "basis", default: {}, null: false
    t.string "digest", null: false
    t.integer "previous_id"
    t.string "prov"
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_focus_plans_on_code", unique: true
    t.index ["previous_id"], name: "index_focus_plans_on_previous_id"
    t.index ["status"], name: "index_focus_plans_on_the_proposed_one", unique: true, where: "status = 'proposto'"
  end

  create_table "goals", force: :cascade do |t|
    t.string "code", null: false
    t.string "title", null: false
    t.string "status", default: "ativo", null: false
    t.date "horizon_on"
    t.text "why"
    t.string "export_folder"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_goals_on_code", unique: true
  end

  create_table "harnesses", force: :cascade do |t|
    t.string "slug", null: false
    t.string "name", null: false
    t.string "agent_kind", null: false
    t.boolean "mcp_registered", default: false, null: false
    t.boolean "cli_installed", default: false, null: false
    t.boolean "hook_installed", default: false, null: false
    t.datetime "last_seen_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "config_dir", default: "", null: false
    t.boolean "skill_installed", default: false, null: false
    t.index ["slug"], name: "index_harnesses_on_slug", unique: true
  end

  create_table "id_sequences", force: :cascade do |t|
    t.string "prefix", null: false
    t.integer "last_number", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["prefix"], name: "index_id_sequences_on_prefix", unique: true
  end

  create_table "involvements", force: :cascade do |t|
    t.integer "task_id", null: false
    t.integer "person_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["person_id"], name: "index_involvements_on_person_id"
    t.index ["task_id", "person_id"], name: "index_involvements_on_task_id_and_person_id", unique: true
  end

  create_table "memory_documents", force: :cascade do |t|
    t.string "bank", null: false
    t.string "document_id", null: false
    t.string "signature", null: false
    t.string "state", default: "queued", null: false
    t.string "operation_id"
    t.integer "attempts", default: 0, null: false
    t.datetime "retry_at"
    t.text "last_error"
    t.datetime "stored_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bank", "document_id"], name: "index_memory_documents_on_bank_and_document_id", unique: true
    t.index ["state", "retry_at"], name: "index_memory_documents_on_state_and_retry_at"
  end

  create_table "memory_setups", force: :cascade do |t|
    t.string "mode", default: "embed", null: false
    t.json "providers", default: {}, null: false
    t.json "models", default: {}, null: false
    t.json "consents", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "base_urls", default: {}, null: false
    t.json "slot_models", default: {}, null: false
    t.boolean "mental_models", default: false, null: false
  end

  create_table "memory_usages", force: :cascade do |t|
    t.date "day", null: false
    t.string "source", null: false
    t.string "kind", null: false
    t.string "operation"
    t.string "model", null: false
    t.integer "calls", default: 1, null: false
    t.integer "input_tokens", default: 0, null: false
    t.integer "output_tokens", default: 0, null: false
    t.string "recorded", null: false
    t.string "fold_key"
    t.decimal "price_input", precision: 12, scale: 6
    t.decimal "price_output", precision: 12, scale: 6
    t.decimal "price_request", precision: 12, scale: 6
    t.string "price_source"
    t.date "price_measured_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["day"], name: "index_memory_usages_on_day"
    t.index ["fold_key"], name: "index_memory_usages_on_fold_key", unique: true, where: "fold_key IS NOT NULL"
  end

  create_table "narratives", force: :cascade do |t|
    t.string "kind", null: false
    t.date "written_on", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind", "written_on"], name: "index_narratives_on_kind_and_written_on"
  end

  create_table "opportunities_opportunities", force: :cascade do |t|
    t.string "code", null: false
    t.string "title", null: false
    t.string "area_slug", null: false
    t.string "process_code"
    t.string "kind", default: "melhoria-de-processo", null: false
    t.text "problem"
    t.text "suggestion"
    t.text "gain"
    t.float "hours_saved"
    t.string "status", default: "ideia", null: false
    t.integer "impact"
    t.integer "confidence"
    t.integer "ease"
    t.boolean "ice_suggested", default: false, null: false
    t.text "ice_reason"
    t.string "goal_code"
    t.string "project_code"
    t.string "deliverable_code"
    t.string "promoted_level"
    t.json "people", default: [], null: false
    t.json "evidence", default: [], null: false
    t.integer "evidence_count", default: 0, null: false
    t.string "prov"
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["area_slug"], name: "index_opportunities_opportunities_on_area_slug"
    t.index ["code"], name: "index_opportunities_opportunities_on_code", unique: true
    t.index ["goal_code"], name: "index_opportunities_opportunities_on_goal_code"
    t.index ["process_code"], name: "index_opportunities_opportunities_on_process_code"
    t.index ["status"], name: "index_opportunities_opportunities_on_status"
  end

  create_table "originals", force: :cascade do |t|
    t.string "code", null: false
    t.string "kind", null: false
    t.string "status", default: "inbox", null: false
    t.text "discard_reason"
    t.datetime "captured_at", null: false
    t.string "sha256", null: false
    t.string "key"
    t.string "content_hash"
    t.boolean "reference", default: false, null: false
    t.text "extracted_text"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "origin", default: "enviado", null: false
    t.index ["code"], name: "index_originals_on_code", unique: true
    t.index ["key", "id"], name: "index_originals_on_key_and_id"
    t.index ["sha256"], name: "index_originals_on_sha256", unique: true
    t.index ["status", "captured_at"], name: "index_originals_on_status_and_captured_at"
    t.check_constraint "status <> 'descartado' OR discard_reason IS NOT NULL", name: "originals_discard_reason"
  end

  create_table "people", force: :cascade do |t|
    t.string "slug", null: false
    t.string "name", null: false
    t.string "role"
    t.string "relation"
    t.string "email"
    t.boolean "owner", default: false, null: false
    t.integer "merged_into_id"
    t.date "last_interaction_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["merged_into_id"], name: "index_people_on_merged_into_id"
    t.index ["owner"], name: "index_people_on_owner", unique: true, where: "owner"
    t.index ["slug"], name: "index_people_on_slug", unique: true
  end

  create_table "person_aliases", force: :cascade do |t|
    t.integer "person_id", null: false
    t.string "name", null: false
    t.string "folded_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["folded_name"], name: "index_person_aliases_on_folded_name"
    t.index ["person_id", "folded_name"], name: "index_person_aliases_on_person_id_and_folded_name", unique: true
    t.index ["person_id"], name: "index_person_aliases_on_person_id"
  end

  create_table "plan_changes", force: :cascade do |t|
    t.string "node_code", null: false
    t.string "kind", null: false
    t.text "diff", null: false
    t.text "reason", null: false
    t.text "evidence"
    t.string "approval_presence", null: false
    t.text "approval_quote"
    t.string "approval_actor"
    t.date "changed_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["node_code", "changed_on"], name: "index_plan_changes_on_node_code_and_changed_on"
  end

  create_table "preferences", force: :cascade do |t|
    t.string "theme", default: "auto", null: false
    t.json "export_defaults", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "developer_mode", default: false, null: false
    t.json "number_keys", default: {}, null: false
    t.json "auto_sync", default: {}, null: false
  end

  create_table "processes_processes", force: :cascade do |t|
    t.string "code", null: false
    t.string "title", null: false
    t.string "area_slug", null: false
    t.string "owner_slug"
    t.json "executor_slugs", default: [], null: false
    t.string "recurrence"
    t.float "per_month"
    t.integer "duration_minutes"
    t.json "tools", default: [], null: false
    t.text "io"
    t.json "pains", default: [], null: false
    t.integer "maturity"
    t.json "notes", default: [], null: false
    t.string "status", default: "ativo", null: false
    t.text "retired_reason"
    t.string "prov"
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["area_slug"], name: "index_processes_processes_on_area_slug"
    t.index ["code"], name: "index_processes_processes_on_code", unique: true
    t.index ["owner_slug"], name: "index_processes_processes_on_owner_slug"
  end

  create_table "profiles", force: :cascade do |t|
    t.string "name", null: false
    t.string "role"
    t.string "email"
    t.text "about"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "proposal"
  end

  create_table "progress_declarations", force: :cascade do |t|
    t.string "node_type", null: false
    t.integer "node_id", null: false
    t.integer "pct", null: false
    t.text "note"
    t.date "declared_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["node_type", "node_id"], name: "index_progress_declarations_on_node"
    t.check_constraint "pct BETWEEN 0 AND 100", name: "progress_declarations_pct_range"
  end

  create_table "projects", force: :cascade do |t|
    t.string "code", null: false
    t.integer "goal_id", null: false
    t.string "title", null: false
    t.string "status", default: "ativo", null: false
    t.integer "owner_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_projects_on_code", unique: true
    t.index ["goal_id"], name: "index_projects_on_goal_id"
    t.index ["owner_id"], name: "index_projects_on_owner_id"
  end

  create_table "proposals", force: :cascade do |t|
    t.string "code", null: false
    t.string "kind", null: false
    t.text "summary", null: false
    t.integer "target_id"
    t.integer "into_id"
    t.string "target_code"
    t.text "evidence"
    t.string "status", default: "aberta", null: false
    t.text "reason"
    t.string "issue_title"
    t.text "issue_body"
    t.date "proposed_on", null: false
    t.date "closed_on"
    t.string "prov"
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_proposals_on_code", unique: true
    t.index ["into_id"], name: "index_proposals_on_into_id"
    t.index ["status"], name: "index_proposals_on_status"
    t.index ["target_id"], name: "index_proposals_on_target_id"
    t.check_constraint "target_id <> into_id", name: "proposals_target_not_into"
  end

  create_table "question_messages", force: :cascade do |t|
    t.integer "question_id", null: false
    t.string "author", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["question_id"], name: "index_question_messages_on_question_id"
  end

  create_table "questions", force: :cascade do |t|
    t.string "code", null: false
    t.text "text", null: false
    t.string "kind", default: "outro", null: false
    t.json "options", default: [], null: false
    t.json "context", default: [], null: false
    t.string "run"
    t.string "status", default: "aberta", null: false
    t.text "answer"
    t.boolean "free", default: false, null: false
    t.text "how"
    t.text "drop_reason"
    t.string "dedupe_key", null: false
    t.date "asked_on", null: false
    t.date "answered_on"
    t.string "prov"
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_questions_on_code", unique: true
    t.index ["dedupe_key"], name: "index_questions_open_on_dedupe_key", unique: true, where: "status = 'aberta'"
    t.index ["status"], name: "index_questions_on_status"
  end

  create_table "repositories", force: :cascade do |t|
    t.string "path", null: false
    t.string "last_commit_seen"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["path"], name: "index_repositories_on_path", unique: true
  end

  create_table "run_steps", force: :cascade do |t|
    t.integer "run_id", null: false
    t.integer "position", null: false
    t.string "key", null: false
    t.string "label", null: false
    t.string "state", default: "a-fazer", null: false
    t.text "message"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["run_id", "key"], name: "index_run_steps_on_run_id_and_key", unique: true
    t.index ["run_id", "position"], name: "index_run_steps_on_run_id_and_position", unique: true
  end

  create_table "runs", force: :cascade do |t|
    t.string "kind", null: false
    t.string "status", default: "na-fila", null: false
    t.json "arguments", default: {}, null: false
    t.integer "attempts", default: 1, null: false
    t.string "presence", null: false
    t.string "actor_kind", null: false
    t.string "actor_name"
    t.text "quote"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kind", "created_at"], name: "index_runs_on_kind_and_created_at"
    t.index ["status"], name: "index_runs_on_status"
  end

  create_table "search_records", force: :cascade do |t|
    t.string "searchable_type", null: false
    t.string "searchable_id", null: false
    t.index ["searchable_type", "searchable_id"], name: "index_search_records_on_searchable_type_and_searchable_id", unique: true
  end

  create_table "shifts", force: :cascade do |t|
    t.integer "weekday", null: false
    t.string "start_time", null: false
    t.string "end_time", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["weekday", "start_time"], name: "index_shifts_on_weekday_and_start_time"
  end

  create_table "sources", force: :cascade do |t|
    t.string "kind", null: false
    t.string "key", null: false
    t.string "window"
    t.boolean "enabled", default: true, null: false
    t.json "read_tools", default: [], null: false
    t.datetime "last_pulled_at"
    t.integer "consecutive_failures", default: 0, null: false
    t.text "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "target"
    t.index ["kind", "key"], name: "index_sources_on_kind_and_key", unique: true
  end

  create_table "task_blocks", force: :cascade do |t|
    t.integer "blocker_id", null: false
    t.integer "blocked_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["blocked_id", "blocker_id"], name: "index_task_blocks_on_blocked_id_and_blocker_id", unique: true
    t.index ["blocker_id"], name: "index_task_blocks_on_blocker_id"
    t.check_constraint "blocker_id <> blocked_id", name: "task_blocks_not_self"
  end

  create_table "task_notes", force: :cascade do |t|
    t.integer "task_id", null: false
    t.text "body", null: false
    t.string "author", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["task_id"], name: "index_task_notes_on_task_id"
  end

  create_table "tasks", force: :cascade do |t|
    t.string "code", null: false
    t.string "title", null: false
    t.string "list", default: "mine", null: false
    t.integer "owner_id", null: false
    t.string "status", default: "aberta", null: false
    t.string "priority", default: "normal", null: false
    t.date "due_on"
    t.boolean "due_suggested", default: false, null: false
    t.text "due_reason"
    t.integer "effort_minutes"
    t.boolean "parked", default: false, null: false
    t.text "drop_reason"
    t.string "link"
    t.string "origin"
    t.string "prov"
    t.string "source"
    t.date "opened_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "duplicate_of_id"
    t.integer "project_id"
    t.integer "deliverable_id"
    t.index ["code"], name: "index_tasks_on_code", unique: true
    t.index ["deliverable_id"], name: "index_tasks_on_deliverable_id"
    t.index ["due_on"], name: "index_tasks_on_due_on"
    t.index ["duplicate_of_id"], name: "index_tasks_on_duplicate_of_id"
    t.index ["owner_id"], name: "index_tasks_on_owner_id"
    t.index ["project_id"], name: "index_tasks_on_project_id"
    t.index ["status", "list"], name: "index_tasks_on_status_and_list"
  end

  create_table "wins", force: :cascade do |t|
    t.string "code", null: false
    t.string "title", null: false
    t.date "delivered_on", null: false
    t.string "ref_type"
    t.integer "ref_id"
    t.text "result"
    t.text "evidence"
    t.text "impact"
    t.string "prov"
    t.string "source"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_wins_on_code", unique: true
    t.index ["delivered_on"], name: "index_wins_on_delivered_on"
    t.index ["ref_type", "ref_id"], name: "index_wins_on_ref"
  end

  add_foreign_key "access_tokens", "harnesses"
  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "artifact_people", "artifacts"
  add_foreign_key "artifact_people", "people"
  add_foreign_key "artifacts", "originals"
  add_foreign_key "closures", "tasks"
  add_foreign_key "conversation_turns", "conversations", on_delete: :cascade
  add_foreign_key "deciders", "decisions"
  add_foreign_key "deciders", "people"
  add_foreign_key "decisions", "decisions", column: "superseded_by_id"
  add_foreign_key "decisions", "projects"
  add_foreign_key "deliverables", "projects"
  add_foreign_key "doc_links", "sources", column: "watched_source_id"
  add_foreign_key "doors_attempts", "approvals"
  add_foreign_key "doors_attempts", "doors_attempts", column: "retry_of_id"
  add_foreign_key "doors_attempts", "egress_entries"
  add_foreign_key "doors_attempts", "harnesses"
  add_foreign_key "duplicate_pairs", "tasks"
  add_foreign_key "duplicate_pairs", "tasks", column: "other_id"
  add_foreign_key "egress_entries", "approvals"
  add_foreign_key "egress_entries", "harnesses"
  add_foreign_key "events", "devices"
  add_foreign_key "events", "events", column: "undoes_event_id"
  add_foreign_key "evidences", "originals"
  add_foreign_key "exports", "approvals"
  add_foreign_key "exports", "doors_attempts", column: "attempt_id"
  add_foreign_key "exports", "exports", column: "previous_id"
  add_foreign_key "focus_plans", "focus_plans", column: "previous_id"
  add_foreign_key "involvements", "people"
  add_foreign_key "involvements", "tasks"
  add_foreign_key "opportunities_opportunities", "areas", column: "area_slug", primary_key: "slug"
  add_foreign_key "people", "people", column: "merged_into_id"
  add_foreign_key "person_aliases", "people"
  add_foreign_key "processes_processes", "areas", column: "area_slug", primary_key: "slug"
  add_foreign_key "processes_processes", "people", column: "owner_slug", primary_key: "slug"
  add_foreign_key "projects", "goals"
  add_foreign_key "projects", "people", column: "owner_id"
  add_foreign_key "proposals", "tasks", column: "into_id"
  add_foreign_key "proposals", "tasks", column: "target_id"
  add_foreign_key "question_messages", "questions"
  add_foreign_key "run_steps", "runs"
  add_foreign_key "task_blocks", "tasks", column: "blocked_id"
  add_foreign_key "task_blocks", "tasks", column: "blocker_id"
  add_foreign_key "task_notes", "tasks"
  add_foreign_key "tasks", "deliverables"
  add_foreign_key "tasks", "people", column: "owner_id"
  add_foreign_key "tasks", "projects"
  add_foreign_key "tasks", "tasks", column: "duplicate_of_id"

  # Virtual tables defined in this database.
  # Note that virtual tables may not work with other database engines. Be careful if changing database.
  create_virtual_table "search_records_fts", "fts5", ["code", "title", "content", "tokenize='unicode61 remove_diacritics 2'"]

  # Triggers defined in this database (SQLite only).
  execute <<~'SQL' # events_refuse_delete
    CREATE TRIGGER events_refuse_delete BEFORE DELETE ON events
    BEGIN SELECT RAISE(ABORT, 'events are immutable'); END
  SQL
  execute <<~'SQL' # events_refuse_update
    CREATE TRIGGER events_refuse_update BEFORE UPDATE ON events
    BEGIN SELECT RAISE(ABORT, 'events are immutable'); END
  SQL

  # Brain 2's index views (P4-04a), defined in their migration.
  execute <<~'SQL' # actions
    CREATE VIEW actions AS
    SELECT tasks.code AS id,
           tasks.title,
           owner.slug AS owner,
           tasks.list,
           tasks.status,
           tasks.due_on AS due,
           tasks.due_suggested,
           tasks.priority,
           tasks.parked,
           project.code AS project,
           deliverable.code AS deliverable,
           tasks.opened_on AS opened,
           CASE
             WHEN tasks.status = 'fechada' THEN
               (SELECT closures.closed_on FROM closures WHERE closures.task_id = tasks.id)
             WHEN tasks.status = 'descartada' THEN
               (SELECT MAX(events.occurred_on) FROM events
                 WHERE events.eventable_type = 'Task' AND events.eventable_id = tasks.id
                   AND events.action IN ('task_dropped', 'v2_action_dropped'))
           END AS closed,
           COALESCE(
             (SELECT MAX(events.occurred_on) FROM events
               WHERE events.eventable_type = 'Task' AND events.eventable_id = tasks.id),
             tasks.opened_on) AS last_activity,
           tasks.source,
           tasks.prov,
           tasks.status NOT IN ('fechada', 'descartada') AS is_open,
           (tasks.status NOT IN ('fechada', 'descartada') AND tasks.parked = 0
             AND tasks.due_on IS NOT NULL AND tasks.due_on < date('now')) AS is_overdue,
           EXISTS (SELECT 1 FROM task_blocks
                    JOIN tasks blocker ON blocker.id = task_blocks.blocker_id
                    WHERE task_blocks.blocked_id = tasks.id
                      AND blocker.status NOT IN ('fechada', 'descartada')) AS is_blocked
    FROM tasks
    JOIN people owner ON owner.id = tasks.owner_id
    LEFT JOIN projects project ON project.id = tasks.project_id
    LEFT JOIN deliverables deliverable ON deliverable.id = tasks.deliverable_id
  SQL
  execute <<~'SQL' # aliases
    CREATE VIEW aliases AS
    SELECT person_aliases.folded_name AS alias_fold, people.slug AS person_id
    FROM person_aliases
    JOIN people ON people.id = person_aliases.person_id
  SQL
  execute <<~'SQL' # deliveries
    CREATE VIEW deliveries AS
    SELECT wins.code AS id,
           wins.title,
           wins.delivered_on AS date,
           COALESCE(ref_task.code, ref_project.code, ref_deliverable.code) AS ref,
           wins.result,
           wins.impact,
           wins.source,
           wins.prov
    FROM wins
    LEFT JOIN tasks ref_task ON wins.ref_type = 'Task' AND ref_task.id = wins.ref_id
    LEFT JOIN projects ref_project ON wins.ref_type = 'Project' AND ref_project.id = wins.ref_id
    LEFT JOIN deliverables ref_deliverable ON wins.ref_type = 'Deliverable' AND ref_deliverable.id = wins.ref_id
  SQL
  execute <<~'SQL' # edges
    CREATE VIEW edges AS
    SELECT decisions.code AS src, 'decided_by' AS rel, people.slug AS dst
      FROM deciders
      JOIN decisions ON decisions.id = deciders.decision_id
      JOIN people ON people.id = deciders.person_id
    UNION ALL
    SELECT tasks.code, 'owner', people.slug
      FROM tasks JOIN people ON people.id = tasks.owner_id
    UNION ALL
    SELECT tasks.code, 'person', people.slug
      FROM involvements
      JOIN tasks ON tasks.id = involvements.task_id
      JOIN people ON people.id = involvements.person_id
    UNION ALL
    SELECT tasks.code, 'project', project.code
      FROM tasks
      JOIN projects project ON project.id = tasks.project_id
    UNION ALL
    SELECT decisions.code, 'project', projects.code
      FROM decisions JOIN projects ON projects.id = decisions.project_id
    UNION ALL
    SELECT blocked.code, 'blocked_by', blocker.code
      FROM task_blocks
      JOIN tasks blocked ON blocked.id = task_blocks.blocked_id
      JOIN tasks blocker ON blocker.id = task_blocks.blocker_id
    UNION ALL
    SELECT blocker.code, 'unblocks', blocked.code
      FROM task_blocks
      JOIN tasks blocked ON blocked.id = task_blocks.blocked_id
      JOIN tasks blocker ON blocker.id = task_blocks.blocker_id
    UNION ALL
    SELECT wins.code, 'action', tasks.code
      FROM wins JOIN tasks ON tasks.id = wins.ref_id AND wins.ref_type = 'Task'
    UNION ALL
    SELECT wins.code, 'action', projects.code
      FROM wins JOIN projects ON projects.id = wins.ref_id AND wins.ref_type = 'Project'
    UNION ALL
    SELECT wins.code, 'action', deliverables.code
      FROM wins JOIN deliverables ON deliverables.id = wins.ref_id AND wins.ref_type = 'Deliverable'
    UNION ALL
    SELECT successor.code, 'supersedes', superseded.code
      FROM decisions successor JOIN decisions superseded ON superseded.superseded_by_id = successor.id
    UNION ALL
    SELECT originals.code, 'artifact_person', people.slug
      FROM artifact_people
      JOIN artifacts ON artifacts.id = artifact_people.artifact_id
      JOIN originals ON originals.id = artifacts.original_id
      JOIN people ON people.id = artifact_people.person_id
    UNION ALL
    SELECT originals.code, 'artifact_project', json_each.value
      FROM artifacts
      JOIN originals ON originals.id = artifacts.original_id,
      json_each(artifacts.project_codes)
    UNION ALL
    SELECT opportunities_opportunities.code, 'opp_process', opportunities_opportunities.process_code
      FROM opportunities_opportunities WHERE opportunities_opportunities.process_code IS NOT NULL
    UNION ALL
    SELECT opportunities_opportunities.code, 'opp_area', opportunities_opportunities.area_slug
      FROM opportunities_opportunities
  SQL
  execute <<~'SQL' # opportunities
    CREATE VIEW opportunities AS
    SELECT code AS id,
           title,
           area_slug AS area,
           status,
           impact * confidence * ease AS ice,
           ice_suggested,
           json_object('problem', problem, 'suggestion', suggestion, 'gain', gain) AS data
    FROM opportunities_opportunities
  SQL
  execute <<~'SQL' # planning
    CREATE VIEW planning AS
    SELECT deliverables.code AS id,
           'deliverable' AS kind,
           projects.code AS parent,
           deliverables.title,
           deliverables.state AS status,
           deliverables.due_on AS due,
           deliverables.done_on AS done,
           deliverables.weight,
           CASE WHEN deliverables.state = 'feito' THEN 1.0 ELSE 0.0 END AS progress
    FROM deliverables
    JOIN projects ON projects.id = deliverables.project_id
    UNION ALL
    SELECT projects.code,
           'project',
           goals.code,
           projects.title,
           projects.status,
           NULL,
           NULL,
           NULL,
           (SELECT CASE WHEN SUM(counted.weight) > 0
                  THEN SUM(CASE WHEN counted.state = 'feito' THEN counted.weight ELSE 0 END) * 1.0 / SUM(counted.weight) END
             FROM deliverables counted
             WHERE counted.project_id = projects.id AND counted.state <> 'cancelado')
    FROM projects
    JOIN goals ON goals.id = projects.goal_id
    UNION ALL
    SELECT goals.code,
           'goal',
           NULL,
           goals.title,
           goals.status,
           NULL,
           NULL,
           NULL,
           (SELECT CASE WHEN SUM(counted.weight) > 0
                  THEN SUM(CASE WHEN counted.state = 'feito' THEN counted.weight ELSE 0 END) * 1.0 / SUM(counted.weight) END
             FROM deliverables counted
             JOIN projects counted_project ON counted_project.id = counted.project_id
             WHERE counted_project.goal_id = goals.id AND counted.state <> 'cancelado')
    FROM goals
  SQL
  execute <<~'SQL' # processes
    CREATE VIEW processes AS
    SELECT id,
           title,
           area,
           CASE WHEN runs IS NOT NULL AND duration_minutes IS NOT NULL
                THEN ROUND(runs * duration_minutes / 60.0 * MAX(1, json_array_length(executor_slugs)), 2) END AS hours_month,
           json_object('io', io) AS data
    FROM (
      SELECT code AS id, title, area_slug AS area, executor_slugs, duration_minutes, io,
             CASE processes_processes.recurrence WHEN 'diaria' THEN 21.0 WHEN 'semanal' THEN 4.33
                  WHEN 'quinzenal' THEN 2.17 WHEN 'mensal' THEN 1.0 WHEN 'trimestral' THEN 1.0 / 3.0
                  ELSE processes_processes.per_month END AS runs
      FROM processes_processes
    )
  SQL
end
