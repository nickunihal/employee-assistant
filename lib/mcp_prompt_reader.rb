class MCPPromptReader
  def initialize(mcp_client)
    @mcp_client = mcp_client
  end

  def get_prompt(name:, arguments: {})
    response = @mcp_client.send(
      :request,
      method: "prompts/get",
      params: {
        name: name,
        arguments: arguments
      }
    )

    response.fetch("result")
  end
end