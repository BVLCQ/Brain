class CreateAccessTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :access_tokens do |t|
      t.references :harness, foreign_key: true
      t.string :token_digest, null: false
      t.json :scopes, null: false, default: []
      t.datetime :last_used_at
      t.datetime :expires_at
      t.datetime :revoked_at
      t.timestamps

      t.index :token_digest, unique: true
    end
  end
end
