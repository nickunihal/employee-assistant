
class MCPResourceReader
  EMPLOYEE_PROFILE_URI = "employees://%d/profile"

  def initialize(mcp_client)
    @mcp_client = mcp_client
  end

  def read_employee_profile(employee_id)
    id = Integer(employee_id)

    raise ArgumentError, "Invalid employee ID" unless id.positive?

    uri = format(EMPLOYEE_PROFILE_URI, id)

    puts "\nReading MCP resource: #{uri}"

    response = @mcp_client.read_resource(uri: uri)

    response.filter_map do |content|
      content["text"] || content[:text]
    end.join("\n")
  rescue ArgumentError, TypeError
    raise ArgumentError, "Employee ID must be a positive integer"
  end
end
