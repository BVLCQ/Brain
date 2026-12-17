# The /ask sessions (O-02, P-08, spec/05 §4): a conversation with Brain, kept on the machine, and its turns in order, each
# a question and the answer Brain gave, part by part with its leg and source. `presence`, `actor_kind` and `actor_name`
# mark who opened the conversation (the owner, or an agent, whose mark the owner's list shows, P-15) and who asked each
# turn. `discarded_at` holds a deleted conversation while its Desfazer lasts; then its rows are deleted for good, turns
# with it (P-14). `previous_title` is what a rename replaced, so its Desfazer can put it back: the title is often the first
# question, so it is kept only here, never in an event. No question or answer text goes anywhere else.
class CreateConversations < ActiveRecord::Migration[8.1]
  def change
    create_table :conversations do |t|
      t.string :title, null: false
      t.string :previous_title
      t.string :presence, null: false
      t.string :actor_kind, null: false
      t.string :actor_name
      t.datetime :last_asked_at, null: false
      t.datetime :discarded_at
      t.timestamps

      t.index :last_asked_at
      t.index :discarded_at
      t.check_constraint "presence IN ('owner', 'agent', 'unattended', 'system')", name: "conversations_presence"
    end

    create_table :conversation_turns do |t|
      t.references :conversation, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :position, null: false
      t.text :question, null: false
      t.json :answer, null: false, default: {}
      t.string :presence, null: false
      t.string :actor_kind, null: false
      t.string :actor_name
      t.timestamps

      t.index [ :conversation_id, :position ], unique: true
      t.check_constraint "position >= 1", name: "conversation_turns_position_positive"
      t.check_constraint "presence IN ('owner', 'agent', 'unattended', 'system')", name: "conversation_turns_presence"
    end
  end
end
