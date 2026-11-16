def convert_mcp_prompts_to_ollama(mcp_prompts)
  mcp_prompts.map do |prompt|
    properties = {}
    required = []

    prompt.fetch("arguments", []).each do |argument|
      properties[argument["name"]] = {
        type: "string",
        description: argument["description"]
      }

      required << argument["name"] if argument["required"]
    end

    {
      type: "function",
      function: {
        name: "get_prompt_#{prompt["name"]}",
        description: prompt["description"],
        parameters: {
          type: "object",
          properties: properties,
          required: required
        }
      }
    }
  end
end