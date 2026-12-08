
require "mcp"
require "json"

require_relative "tool_schema_converter"
require_relative "ollama_client"
require_relative "mcp_tool_executor"
require_relative "mcp_resource_reader"
require_relative "resource_schema_converter"
require_relative "resource_executor"
require_relative "prompt_schema_converter"
require_relative "prompt_executor"
require_relative "mcp_prompt_reader"
require_relative "database"
require_relative "conversation_repository"
require_relative "message_repository"
require_relative "context_builder"

class EmployeeAssistant
  def initialize
    # 1. Connect to Rails MCP server
    transport = MCP::Client::HTTP.new(
      url: "http://localhost:3000/mcp"
    )

    @mcp_client = MCP::Client.new(transport: transport)
    @mcp_client.connect

    puts "Connected to Rails MCP server!"

    # 2. Discover MCP tools
    mcp_tools = @mcp_client.tools
    ollama_tools = convert_mcp_tools_to_ollama(mcp_tools)

    available_tool_names = mcp_tools.map(&:name)

    puts "Discovered #{available_tool_names.length} MCP tools"

    # 3. Discover MCP resources
    mcp_resources = @mcp_client.resources
    mcp_resource_templates = @mcp_client.resource_templates

    puts "Discovered #{mcp_resources.length} MCP resources"
    puts "Discovered #{mcp_resource_templates.length} MCP resource templates"

    # 4. Load department directory
    department_directory = @mcp_client.read_resource(
      uri: "employees://departments"
    )

    @department_directory_text = department_directory.filter_map do |content|
      content["text"] || content[:text]
    end.join("\n")

    # 5. Discover MCP prompts
    mcp_prompts = @mcp_client.prompts
    ollama_prompt_tools = convert_mcp_prompts_to_ollama(mcp_prompts)

    # 6. Initialize Ollama
    @ollama = OllamaClient.new(model: "qwen2.5:3b")

    # 7. Initialize executors
    @executor = MCPToolExecutor.new(
      @mcp_client,
      available_tool_names
    )

    resource_reader = MCPResourceReader.new(@mcp_client)
    @resource_executor = ResourceExecutor.new(resource_reader)

    prompt_reader = MCPPromptReader.new(@mcp_client)
    @prompt_executor = PromptExecutor.new(
      prompt_reader,
      allowed_prompts: mcp_prompts.map { |prompt| prompt["name"] }
    )

    # 8. Register Ollama functions
    ollama_tools.concat(ollama_prompt_tools)
    ollama_tools << employee_profile_tool_schema

    @ollama_tools = ollama_tools

    puts "Registered #{@ollama_tools.length} Ollama functions"

    # 9. Initialize repositories and context builder
    @conversation_repository = ConversationRepository.new
    @message_repository = MessageRepository.new

    @context_builder = ContextBuilder.new(
      recent_messages: 100,
      token_budget: 5000,
      request_overhead: 100
    )
  end

  def system_prompt
    <<~SYSTEM
      You are an employee management assistant.

      GENERAL RULES:
      - Use available MCP tools to answer employee-related questions.
      - Never invent employee information or counts.
      - Use previous conversation messages to understand follow-up questions.
      - If a tool returns an error, explain it honestly.
      - If no available tool supports a question, explain the limitation.

      TOOL USAGE:

      1. search_employees_tool:
        - ALWAYS use this tool to find an employee by name,
          designation, department, or other search criteria.
        - For questions like "Who is the CFO?" or
          "Who is the CTO in Engineering?", call this tool first.
        - For designation searches, use the name filter only if
          appropriate; otherwise retrieve employees from the
          requested department and inspect their designations.
        - Never use get_employee_tool to discover an employee.
        - Use designation to search employees by job designation.
        - Never pass designation as the name argument.
        - Use name only for employee-name searches.

      2. get_employee_tool:
        - ONLY use this tool when you already know the employee ID
          or email address.
        - Never call this tool with missing or null arguments.
        - Never use it to search for employees.

      3. read_employee_profile:
        - Use this to retrieve the complete profile of an employee.
        - Requires employee_id.
        - If the employee ID is unknown, search for the employee first.
        - Use it when the user asks for detailed employee information.

      4. MCP PROMPT USAGE:
        - Functions starting with get_prompt_ retrieve MCP prompts.
        - When the user explicitly requests an MCP prompt, call the
          corresponding get_prompt_* function first.
        - After retrieving a prompt, follow its instructions.
        - If the prompt asks you to search employees, call
          search_employees_tool.
        - Do not generate the final report until the required employee
          data has been retrieved.
        - Never substitute department directory counts for employee
          search results.
        - Continue calling the required employee tools until the
          requested information has been retrieved.

      IMPORTANT:
      - Never send null for optional tool arguments. Omit them.
      - Never claim a query succeeded unless the tool returned supporting data.
      - If the requested information is unavailable from the tools, say so.
    SYSTEM
  end

  def load_conversation_messages(conversation_id)
    messages = [
      {
        role: "system",
        content: system_prompt
      }
    ]

    unless @department_directory_text.empty?
      messages << {
        role: "system",
        content: <<~CONTEXT
          REFERENCE DATA FROM THE RAILS MCP SERVER:

          The following is the department directory retrieved from the
          employees://departments MCP resource.

          Use this information when answering questions about departments.
          Do not invent department information.

          #{@department_directory_text}
        CONTEXT
      }
    end

    saved_messages = @message_repository.find_by_conversation(conversation_id)

    saved_messages.each do |saved_message|
      message = {
        role: saved_message["role"],
        content: saved_message["content"]
      }

      message[:tool_name] = saved_message["tool_name"] if saved_message["tool_name"]
      message[:tool_calls] = saved_message["tool_calls"] if saved_message["tool_calls"]

      messages << message
    end

    messages
  end

  def chat(conversation_id:, user_input:)
    conversation = @conversation_repository.find(conversation_id)

    raise "Conversation not found" unless conversation

    messages = load_conversation_messages(conversation_id)

    # Add and persist user message
    messages << {
      role: "user",
      content: user_input
    }

    @message_repository.create(
      conversation_id: conversation_id,
      role: "user",
      content: user_input
    )

    @message_repository.touch_conversation(conversation_id)

    # Generate a title from the first user message
    if conversation["title"] == "New conversation"
      title = user_input.length > 60 ? "#{user_input[0, 57]}..." : user_input

      @conversation_repository.update_title(conversation_id, title)
    end

    # Run the agent loop
    run_agent(messages, conversation_id)
  end

def run_agent(messages, conversation_id)
  max_tool_rounds = 5
  round = 0

  loop do
    round += 1

    raise "Maximum tool-calling rounds exceeded." if round > max_tool_rounds

    context_messages = @context_builder.build(
      messages,
      tools: @ollama_tools
    )

    assistant_message = @ollama.chat(
      messages: context_messages,
      tools: @ollama_tools
    )

    tool_calls = assistant_message["tool_calls"] || []

    # No more tool calls: return final response
    if tool_calls.empty?
      content = assistant_message["content"].to_s.strip

      raise "Ollama returned an empty response." if content.empty?

      messages << assistant_message

      @message_repository.create(
        conversation_id: conversation_id,
        role: "assistant",
        content: content,
        tool_calls: assistant_message["tool_calls"]
      )

      @message_repository.touch_conversation(conversation_id)

      return content
    end

    # Preserve assistant tool-call message
    messages << assistant_message

    @message_repository.create(
      conversation_id: conversation_id,
      role: "assistant",
      content: assistant_message["content"],
      tool_calls: assistant_message["tool_calls"]
    )

    @message_repository.touch_conversation(conversation_id)

    # Execute requested tools
    tool_calls.each do |tool_call|
      function = tool_call.fetch("function")

      tool_name = function.fetch("name")
      arguments = function["arguments"] || {}

      prompt_context = nil

      begin
        tool_output =
          if tool_name == "read_employee_profile"

            @resource_executor.execute(tool_name, arguments)

          elsif tool_name.start_with?("get_prompt_")

            # 1. Retrieve MCP prompt
            prompt_messages = @prompt_executor.execute(
              tool_name,
              arguments
            )

            department = arguments.fetch("department")

            prompt_instructions = prompt_messages.map do |message|
              message[:content] || message["content"]
            end.compact.join("\n")

            # 2. Fetch employee data
            search_result = @executor.execute(
              "search_employees_tool",
              {
                "department" => department,
                "limit" => 50
              }
            )

            employee_data = JSON.parse(search_result)

            # 3. Execute additional operation for department overview
            case tool_name
            when "get_prompt_department_employee_report"

              prompt_context = {
                department: department,
                instructions: prompt_instructions,
                employee_search: employee_data
              }

            when "get_prompt_department_overview"

              count_result = @executor.execute(
                "employee_count_tool",
                {
                  "department" => department
                }
              )

              count_data = JSON.parse(count_result)

              prompt_context = {
                department: department,
                instructions: prompt_instructions,
                employee_search: employee_data,
                employee_count: count_data
              }

            else
              raise "Unsupported MCP prompt: #{tool_name}"
            end

            "MCP prompt retrieved and required employee data successfully fetched."

          else

            @executor.execute(tool_name, arguments)

          end

      rescue StandardError => e
        warn "Tool execution error: #{e.class}: #{e.message}"
        tool_output = "Execution failed: #{e.message}"
      end

      # Append tool result to conversation
      tool_message = {
        role: "tool",
        tool_name: tool_name,
        content: tool_output
      }

      messages << tool_message

      @message_repository.create(
        conversation_id: conversation_id,
        role: "tool",
        tool_name: tool_name,
        content: tool_output
      )

      @message_repository.touch_conversation(conversation_id)

      # Add prompt-specific verified data
      if prompt_context
        messages << {
          role: "system",
          content: <<~CONTEXT
            MCP PROMPT EXECUTION CONTEXT:

            The requested MCP prompt has been retrieved.
            The required employee data has been fetched directly
            from the Rails MCP server.

            Follow the prompt instructions below.

            IMPORTANT DATA RULES:
            - Use only the employee records supplied below.
            - Do not invent names, emails or designations.
            - The employee count must match the actual search result.
            - A null designation means the designation is not provided.
            - Display missing designations as "Not provided".
            - Do not claim information that is absent from the data.

            VERIFIED DATA:
            #{JSON.pretty_generate(prompt_context)}

            REPORT FORMATTING:
            - Present employees in a Markdown table.
            - Include Name, Designation and Email columns.
            - For null or missing designations, display "Not provided".
            - Do not describe null values as filled or available.
          CONTEXT
        }
      end
    end
  end
end


end
