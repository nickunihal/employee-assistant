
def convert_mcp_tools_to_ollama(mcp_tools)
  mcp_tools.map do |tool|
    {
      type: "function",
      function: {
        name: tool.name,
        description: tool.description,
        parameters: tool.input_schema
      }
    }
  end
end
