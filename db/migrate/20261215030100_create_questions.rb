class CreateQuestions < ActiveRecord::Migration[8.1]
  def change
    create_table :questions do |t|
      t.string :code, null: false
      t.text :text, null: false
      t.string :kind, null: false, default: "outro"
      t.json :options, null: false, default: []
      t.json :context, null: false, default: []
      t.string :run
      t.string :status, null: false, default: "aberta"
      t.text :answer
      t.boolean :free, null: false, default: false
      t.text :how
      t.text :drop_reason
      t.string :dedupe_key, null: false
      t.date :asked_on, null: false
      t.date :answered_on
      t.string :prov
      t.string :source
      t.timestamps

      t.index :code, unique: true
      t.index :status
      # One open question per text and context (D-09): asking again returns it. The model finds it first; the database
      # refuses a second one whatever gets past the model.
      t.index :dedupe_key, unique: true, where: "status = 'aberta'", name: "index_questions_open_on_dedupe_key"
    end
  end
end
