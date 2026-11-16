
require "json"

class TokenEstimator
  # Initial approximation. This is not Qwen's exact tokenizer.
  CHARACTERS_PER_TOKEN = 3.0

  MESSAGE_OVERHEAD = 4

  def estimate(messages)
    messages.sum do |message|
      estimate_message(message)
    end
  end

  def estimate_tools(tools)
    return 0 if tools.nil? || tools.empty?

    estimate_text(JSON.generate(tools))
  end

  private

  def estimate_message(message)
    content = message[:content] || message["content"] || ""

    tokens = estimate_text(content.to_s)
    tokens += estimate_text(role_of(message).to_s)
    tokens += MESSAGE_OVERHEAD

    tool_calls = message[:tool_calls] || message["tool_calls"]

    if tool_calls
      tokens += estimate_text(JSON.generate(tool_calls))
    end

    tool_name = message[:tool_name] || message["tool_name"]

    if tool_name
      tokens += estimate_text(tool_name.to_s)
    end

    tokens
  end

  def estimate_text(text)
    (text.length / CHARACTERS_PER_TOKEN).ceil
  end

  def role_of(message)
    message[:role] || message["role"]
  end
end
