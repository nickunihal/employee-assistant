
require_relative "token_estimator"

class ContextBuilder
  DEFAULT_RECENT_MESSAGES = 10
  DEFAULT_TOKEN_BUDGET = 5000

  def initialize(
    recent_messages: DEFAULT_RECENT_MESSAGES,
    token_budget: DEFAULT_TOKEN_BUDGET,
    request_overhead: 0,
    token_estimator: TokenEstimator.new
  )
    @recent_messages = recent_messages
    @token_budget = token_budget
    @request_overhead = request_overhead
    @token_estimator = token_estimator
  end

  def build(messages, tools: [])
    system_messages, conversation_messages = messages.partition do |message|
      role_of(message) == "system"
    end

    system_tokens = @token_estimator.estimate(system_messages)
    tool_tokens = @token_estimator.estimate_tools(tools)

    fixed_tokens = system_tokens + tool_tokens + @request_overhead

    remaining_budget = @token_budget - fixed_tokens

    selected = select_recent_messages(
      conversation_messages,
      remaining_budget
    )

    system_messages + selected
  end

  def estimate_breakdown(messages, tools: [])
    system_messages, conversation_messages = messages.partition do |message|
      role_of(message) == "system"
    end

    system_tokens = @token_estimator.estimate(system_messages)
    tool_tokens = @token_estimator.estimate_tools(tools)
    conversation_tokens = @token_estimator.estimate(conversation_messages)

    {
      system_tokens: system_tokens,
      tool_tokens: tool_tokens,
      conversation_tokens: conversation_tokens,
      request_overhead: @request_overhead,
      estimated_total: system_tokens +
                       tool_tokens +
                       conversation_tokens +
                       @request_overhead,
      token_budget: @token_budget
    }
  end

  private

  def select_recent_messages(messages, token_budget)
    groups = group_messages(messages)

    selected = []
    used_tokens = 0
    selected_count = 0

    groups.reverse_each do |group|
      break if selected_count >= @recent_messages

      group_tokens = @token_estimator.estimate(group)

      # Always preserve the newest complete interaction.
      # This can temporarily exceed the budget.
      if selected.empty?
        selected = group
        used_tokens = group_tokens
        selected_count = group.length
        next
      end

      break if used_tokens + group_tokens > token_budget

      break if selected_count + group.length > @recent_messages

      selected = group + selected
      used_tokens += group_tokens
      selected_count += group.length
    end

    selected
  end

  def group_messages(messages)
    groups = []
    index = 0

    while index < messages.length
      message = messages[index]
      group = [message]

      if role_of(message) == "user"
        index += 1

        if index < messages.length &&
           role_of(messages[index]) == "assistant"

          assistant_message = messages[index]
          group << assistant_message

          if has_tool_calls?(assistant_message)
            expected_tool_calls = (
              assistant_message[:tool_calls] ||
              assistant_message["tool_calls"]
            ).length

            index += 1

            tool_results = []

            while index < messages.length &&
                  role_of(messages[index]) == "tool"

              tool_results << messages[index]
              index += 1
            end

            # Exclude the entire interaction if tool results
            # are incomplete.
            if tool_results.length != expected_tool_calls
              index += 1
              next
            end

            group.concat(tool_results)

            # Include the assistant's final response.
            if index < messages.length &&
               role_of(messages[index]) == "assistant" &&
               !has_tool_calls?(messages[index])

              group << messages[index]
            end
          end
        end
      end

      groups << group
      index += 1
    end

    groups
  end

  def role_of(message)
    message[:role] || message["role"]
  end

  def has_tool_calls?(message)
    tool_calls = message[:tool_calls] || message["tool_calls"]
    tool_calls && !tool_calls.empty?
  end
end
