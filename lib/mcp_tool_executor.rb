
require "json"

class MCPToolExecutor
  def initialize(mcp_client, available_tools)
    @mcp_client = mcp_client
    @available_tools = available_tools
  end

  def execute(tool_name, arguments)
    unless @available_tools.include?(tool_name)
      raise "Unknown MCP tool: #{tool_name}"
    end

    # Remove nil arguments before sending the MCP request.
    # Optional parameters should be omitted, not sent as null.
    arguments = arguments.reject do |_key, value|
      value.nil?
    end

    puts "\nExecuting: #{tool_name}"
    puts "Arguments: #{arguments}"

    response = @mcp_client.call_tool(
      name: tool_name,
      arguments: arguments
    )

    extract_result(response)
  end

  private

  def extract_result(response)
    result = response["result"] || response[:result] || response

    is_error = result["isError"] || result[:isError]

    content = result["content"] || result[:content] || []

    text = content
      .select { |item| (item["type"] || item[:type]) == "text" }
      .map { |item| item["text"] || item[:text] }
      .compact
      .join("\n")

    if is_error
      return "Tool execution error: #{text}"
    end

    begin
      JSON.pretty_generate(JSON.parse(text))
    rescue JSON::ParserError
      text
    end
  end
end
