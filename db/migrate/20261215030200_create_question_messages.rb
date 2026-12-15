class CreateQuestionMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :question_messages do |t|
      t.references :question, null: false, foreign_key: true
      t.string :author, null: false
      t.text :body, null: false
      t.timestamps
    end
  end
end
