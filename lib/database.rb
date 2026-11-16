
require "pg"

class Database
  def self.connection
    @connection ||= PG.connect(
      host: ENV.fetch("DB_HOST", "localhost"),
      port: ENV.fetch("DB_PORT", 5432),
      dbname: ENV.fetch("DB_NAME", "employee_assistant"),
      user: ENV.fetch("DB_USER", "employee_assistant_user"),
      password: ENV.fetch("DB_PASSWORD")
    )
  end

  def self.execute(sql, params = [])
    connection.exec_params(sql, params)
  end

  def self.close
    @connection&.close
    @connection = nil
  end
end
