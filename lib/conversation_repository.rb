
require_relative "database"

class ConversationRepository
  def create(title: nil)
    result = Database.execute(
      <<~SQL,
        INSERT INTO conversations (title)
        VALUES ($1)
        RETURNING id, title, created_at, updated_at
      SQL
      [title]
    )

    result.first
  end

  def find(id)
    result = Database.execute(
      "SELECT * FROM conversations WHERE id = $1",
      [id]
    )

    result.first
  end

  def all
    Database.execute(
      "SELECT * FROM conversations ORDER BY updated_at DESC"
    ).to_a
  end

  def delete(id)
    Database.execute(
      "DELETE FROM conversations WHERE id = $1",
      [id]
    )

    true
  end
  
  def update_title(id, title)
    result = Database.execute(
      <<~SQL,
        UPDATE conversations
        SET title = $1,
            updated_at = CURRENT_TIMESTAMP
        WHERE id = $2
        RETURNING *
      SQL
      [title, id]
    )

    result.first
  end
end
