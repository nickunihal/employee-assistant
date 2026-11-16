
require "json"
require_relative "database"

class MessageRepository
  def create(conversation_id:, role:, content: nil, tool_name: nil, tool_calls: nil)
    result = Database.execute(
      <<~SQL,
        INSERT INTO messages (
          conversation_id,
          role,
          content,
          tool_name,
          tool_calls
        )
        VALUES ($1, $2, $3, $4, $5)
        RETURNING *
      SQL
      [
        conversation_id,
        role,
        content,
        tool_name,
        tool_calls.nil? ? nil : JSON.generate(tool_calls)
      ]
    )

    result.first
  end

  def find_by_conversation(conversation_id)
    result = Database.execute(
      <<~SQL,
        SELECT *
        FROM messages
        WHERE conversation_id = $1
        ORDER BY id ASC
      SQL
      [conversation_id]
    )

    result.map do |row|
      row["tool_calls"] = JSON.parse(row["tool_calls"]) if row["tool_calls"]
      row
    end
  end

  def touch_conversation(conversation_id)
    Database.execute(
      <<~SQL,
        UPDATE conversations
        SET updated_at = CURRENT_TIMESTAMP
        WHERE id = $1
      SQL
      [conversation_id]
    )
  end
end
