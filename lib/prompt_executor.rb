class PromptExecutor
  def initialize(prompt_reader, allowed_prompts:)
    @prompt_reader = prompt_reader
    @allowed_prompts = allowed_prompts
  end

  def execute(function_name, arguments)
    prompt_name = function_name.delete_prefix("get_prompt_")

    unless @allowed_prompts.include?(prompt_name)
      raise "Unknown or unauthorized prompt: #{prompt_name}"
    end

    result = @prompt_reader.get_prompt(
      name: prompt_name,
      arguments: arguments
    )

    result.fetch("messages", []).filter_map do |message|
      content = message["content"]

      {
        role: message["role"],
        content: content["text"]
      } if content && content["text"]
    end
  end
end